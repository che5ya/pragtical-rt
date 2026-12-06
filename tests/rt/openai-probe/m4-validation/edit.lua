-- SPDX-License-Identifier: MIT
-- Only the disposable files shipped with the M4 validation package are writable.
local common = require "core.common"
local core = require "core"
local tool_context = require "plugins.assistant.tool_context"

local edit = {
  name = "edit_rt_smoke_pair",
  fixtures = {
    { name = "m4-a.txt", header = "Fixture A" },
    { name = "m4-b.txt", header = "Fixture B" },
  }
}

function edit.contents(fixture, state)
  return fixture.header .. "\nstate: " .. state .. "\n"
end

function edit.valid(args)
  return type(args) == "table" and args.state == "reviewed"
    and next(args) == "state" and next(args, "state") == nil
end

function edit.diff()
  local lines = {}
  for _, fixture in ipairs(edit.fixtures) do
    lines[#lines + 1] = "--- a/" .. fixture.name
    lines[#lines + 1] = "+++ b/" .. fixture.name
    lines[#lines + 1] = "@@ -1,2 +1,2 @@"
    lines[#lines + 1] = " " .. fixture.header
    lines[#lines + 1] = "-state: pending"
    lines[#lines + 1] = "+state: reviewed"
  end
  return table.concat(lines, "\n")
end

local function plain_directory(path)
  if not common.is_absolute_path(path) or (PLATFORM == "Windows" and not path:match("^%a:\\")) then
    return false
  end
  while path do
    local info = system.get_file_info(path)
    if not info or info.type ~= "dir" or info.symlink then return false end
    local parent = common.dirname(path)
    if parent == path then break end
    if PLATFORM == "Windows" and parent and parent:match("^%a:$") then
      parent = parent .. PATHSEP
    end
    path = parent
  end
  return true
end

local function read_matching(path, expected)
  local info = system.get_file_info(path)
  if not info or info.type ~= "file" or info.size ~= #expected then return false end
  local file = io.open(path, "rb")
  if not file then return false end
  local text = file:read(#expected + 1)
  file:close()
  return text == expected
end

function edit.matches(root, state)
  if not plain_directory(root) then return false end
  for _, fixture in ipairs(edit.fixtures) do
    if not read_matching(root .. PATHSEP .. fixture.name, edit.contents(fixture, state)) then return false end
  end
  return true
end

local function inspect(entries, root)
  if not plain_directory(root) then return false, "unsafe fixture directory" end
  for _, entry in ipairs(entries) do
    for _, doc in ipairs(core.docs or {}) do
      if doc.abs_filename == entry.path and doc:is_dirty() then return false, "fixture has unsaved edits" end
    end
    if not read_matching(entry.path, entry.before) then return false, "fixture changed since preview" end
    local writable = io.open(entry.path, "r+b")
    if not writable then return false, "fixture is read-only or locked" end
    writable:close()
  end
  return true
end

local function stage_file(path, contents)
  local file = io.open(path, "wb")
  if not file then return false end
  local written = file:write(contents)
  local closed = file:close()
  return written and closed
end

local function rollback(entries)
  local restored = true
  for i = #entries, 1, -1 do
    local entry = entries[i]
    if entry.saved then
      local absent = not system.get_file_info(entry.path)
      if entry.published and read_matching(entry.path, entry.after) then
        absent = os.remove(entry.path)
      end
      if not absent or not os.rename(entry.backup, entry.path) then restored = false end
    end
  end
  return restored
end

function edit.apply(root, is_cancelled)
  if is_cancelled() then return false, "cancelled before writing" end
  if not plain_directory(root) then return false, "unsafe fixture directory" end
  local transaction = root .. PATHSEP .. "m4-transaction"
  if not system.mkdir(transaction) then return false, "fixture transaction is busy or not writable" end
  local entries = {}
  for _, fixture in ipairs(edit.fixtures) do
    local staged = transaction .. PATHSEP .. fixture.name
    entries[#entries + 1] = {
      path = root .. PATHSEP .. fixture.name,
      backup = staged .. ".bak",
      staged = staged .. ".new",
      before = edit.contents(fixture, "pending"),
      after = edit.contents(fixture, "reviewed"),
    }
  end

  local function publish()
    local ok, err = inspect(entries, root)
    if not ok then return false, err end
    for _, entry in ipairs(entries) do
      if not stage_file(entry.staged, entry.after) then return false, "could not stage fixture edits" end
    end
    if is_cancelled() then return false, "cancelled before writing" end
    ok, err = inspect(entries, root)
    if not ok then return false, err end
    for _, entry in ipairs(entries) do
      if not os.rename(entry.path, entry.backup) then return false, "could not back up original fixture" end
      entry.saved = true
      if not os.rename(entry.staged, entry.path) then return false, "could not publish fixture edit" end
      entry.published = true
    end
    if not edit.matches(root, "reviewed") then return false, "fixture verification failed" end
    return true
  end

  local ok, err = publish()
  if not ok and not rollback(entries) then
    return false, "recovery required; original backups remain in m4-transaction"
  end
  for _, entry in ipairs(entries) do
    os.remove(entry.staged)
    if ok then os.remove(entry.backup) end
  end
  system.rmdir(transaction)
  return ok, err
end

function edit.tool(root, allowed)
  return {
    description = "Change state from pending to reviewed in both disposable M4 fixtures, m4-a.txt and m4-b.txt.",
    params = { { name = "state", type = "string", enum = { "reviewed" } } },
    additional_properties = false,
    callback_arguments = true,
    allow_session_approval = false,
    callback = function(args)
      local execution = tool_context.active_execution()
      if not execution or not allowed(tool_context.active_conversation()) or not edit.valid(args) then
        return false, "This edit requires approval and applies only to the bundled M4 fixture pair."
      end
      local ok, err = edit.apply(root, execution.is_cancelled)
      if not ok then return false, err end
      return true, "Both M4 fixtures now contain state: reviewed."
    end,
  }
end

return edit
