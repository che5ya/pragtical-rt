-- SPDX-License-Identifier: MIT
-- Host integration test. Uses the real Assistant menu and widgets with a fake service.
local core = require "core"
local command = require "core.command"
local http = require "core.http"
local json = require "core.json"
local jobs = require "core.cursor_jobs"
local test = require "core.test"
local InputDialog = require "widget.inputdialog"
local MessageBox = require "widget.messagebox"

local source = debug.getinfo(1, "S").source:sub(2)
local plugin = assert(source:match("^(.*[/\\])")) .. "rt_cursor_cloud.lua"

test.test("Cursor Cloud Assistant UI approves, polls, reviews, follows up and cancels", function()
  local prev_request, prev_open = http.request, jobs.open
  local prev_input, prev_message = InputDialog.show, MessageBox.show
  local prev_dpapi, prev_crypto = package.loaded.dpapi, package.loaded.auth_crypto
  local input, message, saved, writes
  local run_status = "FINISHED"
  local calls = {}
  local repository = "https://github.com/example/fixture"
  local function perform(operation)
    assert(command.perform("cursor-cloud:" .. operation))
  end
  local function respond_to_input(text)
    local dialog = assert(input)
    input = nil
    dialog.text:set_text(text)
    dialog.save:on_click()
    local deadline = system.get_time() + 2
    repeat coroutine.yield(0.01) until input or message or system.get_time() >= deadline
  end
  local ok, err = pcall(function()
    InputDialog.show = function(dialog) input = dialog end
    MessageBox.show = function(dialog) message = dialog end
    package.loaded.dpapi = {}
    package.loaded.auth_crypto = {
      random = function(length)
        return string.rep(string.char(#calls + 1), length)
      end,
    }
    jobs.open = function()
      return {
        selected = function() return nil end,
        save = function(_, item)
          saved = {}
          for key, value in pairs(item) do saved[key] = value end
          writes = (writes or 0) + 1
          return true
        end,
      }
    end
    http.request = function(method, url, options)
      calls[#calls + 1] = method .. " " .. url
      local data
      local function run(id, status)
        return { id = id, agentId = "fixture-agent", status = status,
          result = "Fixture returned by Cursor\n![remote](https://example.com/image.png)",
          git = { branches = { { repoUrl = repository, branch = "cursor/fixture" } } } }
      end
      if url:match("/me$") then
        data = { apiKeyName = "fixture" }
      elseif url:match("/agents$") then
        assert(saved and saved.pending == "create")
        assert(options.headers["Idempotency-Key"] == saved.request_id)
        assert(json.decode(options.body).repos[1].url == repository)
        data = { agent = { id = "fixture-agent" }, run = run("initial", "CREATING") }
      elseif url:match("/runs$") then
        assert(saved and saved.pending == "follow")
        data = { run = run("follow-up", "RUNNING") }
      elseif url:match("/cancel$") then
        assert(saved and saved.pending == "cancel")
        data = { id = "follow-up" }
        run_status = "CANCELLED"
      else
        data = run(url:match("/([^/]+)$"), run_status)
      end
      options.on_chunk(json.encode(data))
      options.on_done(true, nil, nil, { status = 200 })
    end
    assert(loadfile(plugin))()
    perform("enter-api-key")
    respond_to_input("dummy-key")
    test.equal(#calls, 1)
    for choice = 2, 1, -1 do
      perform("start-job")
      respond_to_input(repository)
      respond_to_input("main")
      respond_to_input("Make a fixture change")
      local confirmation = assert(message)
      message = nil
      confirmation.buttons[choice]:on_click()
      if choice == 2 then
        test.equal(#calls, 1)
        test.is_nil(saved)
      end
    end
    test.equal(saved.status, "CREATING")
    test.equal(saved.run_id, "initial")
    perform("refresh-job")
    test.equal(saved.status, "FINISHED")
    perform("review-result")
    local view = core.active_view
    local text = view.text
    test.ok(text:find("Fixture returned by Cursor", 1, true))
    test.ok(text:find(repository .. "/tree/cursor/fixture", 1, true))
    test.equal(#view.blocks, 1)
    test.equal(view.blocks[1].type, "code")
    perform("follow-up")
    respond_to_input("Review the change")
    message.buttons[1]:on_click()
    message = nil
    test.equal(saved.run_id, "follow-up")
    perform("cancel-run")
    message.buttons[1]:on_click()
    test.equal(saved.pending, "cancel")
    perform("refresh-job")
    test.equal(saved.status, "CANCELLED")
    test.is_nil(saved.pending)
    test.equal(writes, 7)
    perform("clear-api-key")
  end)
  http.request, jobs.open = prev_request, prev_open
  InputDialog.show, MessageBox.show = prev_input, prev_message
  package.loaded.dpapi, package.loaded.auth_crypto = prev_dpapi, prev_crypto
  assert(ok, err)
end)
