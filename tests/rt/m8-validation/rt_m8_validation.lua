-- mod-version: 3.16 -- priority: 120
-- SPDX-License-Identifier: MIT
local mode = os.getenv("PRAGTICAL_RT_M8_MODE")
if mode ~= "startup" and mode ~= "quick" and mode ~= "full" then return end

local core = require "core"
local common = require "core.common"
local config = require "core.config"
local http = require "core.http"
local projectsearch = require "plugins.projectsearch"
local evidence = EXEDIR .. PATHSEP .. "evidence" .. PATHSEP
local project = EXEDIR .. PATHSEP .. "m8-project"
local fixture = project .. PATHSEP .. "files"
local token = "M8_SEARCH_FIXTURE"
local latency = {}
local rendered = 0
local editor_step = core.step
local refresh_fallback = config.fps <= 0
if refresh_fallback then
  config.fps, core.fps, config.auto_fps = 60, 60, false
end

local function record(line)
  local file = assert(io.open(evidence .. "m8-editor-results.txt", "ab"))
  assert(file:write(line .. "\r\n"))
  assert(file:close())
end

local function mark(name)
  assert(assert(io.open(evidence .. "m8-" .. name, "wb")):close())
end

local function read(path)
  local file = assert(io.open(path, "rb"))
  local value = assert(file:read("*a"))
  assert(file:close())
  return value
end

local function await(predicate, seconds, message)
  local deadline = system.get_time() + seconds
  while not predicate() do
    assert(system.get_time() < deadline, message)
    coroutine.yield(0.01)
  end
end

local function present()
  local prior = rendered
  await(function()
    if rendered > prior then return true end
    core.redraw = true
  end, 30, "Editor did not render a frame")
end

local function project_search(label)
  local search = assert(projectsearch.search_plain(token, fixture))
  await(function() return not search.searching end, 90, "Project search timed out")
  local length = search.end_time - search.start_time
  record(("M8 search %s files=%d matches=%d seconds=%.3f"):format(
    label, search.total_files_processed, search.results_list.total_results, length))
  assert(search.total_files_processed == 1000, "Unexpected number of searched files")
  assert(search.results_list.total_results == 10, "Unexpected search result count")
  core.root_view:close_view(search)
end

local function edit_batch(cycle, at_first_edit)
  for index = 1, 30 do
    local path = fixture .. PATHSEP .. ("%04d.txt"):format(index)
    local first = ("Fixture %04d\n"):format(index)
    local second = index <= 10 and token or "M8 sample text"
    local original = read(path)
    local initial = first .. second .. "\n"
    local previous = original:match("^" .. initial .. "검증 %d+\n$") ~= nil
    assert(original == initial or previous, "Fixture changed outside validation")
    local doc = core.open_doc(path)
    assert(not doc:is_dirty() and table.concat(doc.lines) == original, "Fixture has unsaved changes")
    local view = core.root_view:open_doc(doc)
    doc:set_selection(1, 1, math.huge, math.huge)

    local value = initial .. ("검증 %d\n"):format(cycle)
    local started = system.get_time()
    view:on_text_input(value:sub(1, -2))
    present()
    if #latency < 600 then latency[#latency + 1] = (system.get_time() - started) * 1000 end
    if index == 1 and at_first_edit then at_first_edit() end
    assert(table.concat(doc.lines) == value, "Editor text did not match the fixture")
    assert(read(path) == original, "Fixture changed during the edit")
    doc:save()
    assert(read(path) == value, "Saved bytes did not match the approved fixture")
    core.root_view:close_view(view)
    present()
    local reopened = core.open_doc(path)
    local reopened_view = core.root_view:open_doc(reopened)
    assert(table.concat(reopened.lines) == value, "Reopened fixture did not match the saved document")
    core.root_view:close_view(reopened_view)
  end
end

local function loopback_stream()
  local address = assert(net.resolve_address("127.0.0.1"))
  assert(address:wait_until_resolved(1000))
  -- The SDL_net binding reports the requested port, so retain a concrete port.
  local server
  local first_port = 49152 + system.get_process_id() % 16384
  for offset = 0, 15 do
    local port = 49152 + (first_port - 49152 + offset) % 16384
    server = net.create_server(address, port)
    if server then break end
  end
  assert(server, "Could not bind the local SSE fixture")
  local state = { received = 0 }
  local frames = { "data: first\n\n", "data: 두 번째\n\n", "data: done\n\n" }
  local uri = ("http://127.0.0.1:%d/m8"):format(server:get_port())

  core.add_thread(function()
    local socket
    local ok, err = pcall(function()
      await(function()
        local client, err = server:accept()
        assert(not err, err)
        socket = client
        return socket
      end, 30, "Loopback connection timed out")
      local request = ""
      await(function()
        request = request .. assert(socket:read(4096))
        assert(#request <= 4096, "Loopback request exceeded the fixture limit")
        return request:find("\r\n\r\n", 1, true)
      end, 30, "Loopback request timed out")
      assert(request:match("^GET /m8 HTTP/"), "Unexpected loopback request")
      local function send(bytes)
        await(function()
          if #bytes == 0 then return socket:get_pending_writes() == 0 end
          local written = assert(socket:write(bytes))
          bytes = bytes:sub(written + 1)
        end, 30, "Loopback response timed out")
      end
      local function send_frame(bytes)
        send(("%x\r\n%s\r\n"):format(#bytes, bytes))
      end
      send("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n")
      send_frame(frames[1])
      await(function() return state.edited end, 45, "Editor did not respond during the stream")
      send_frame(frames[2])
      send_frame(frames[3])
      send("0\r\n\r\n")
    end)
    if socket then socket:close() end
    server:close()
    if not ok then state.error = err end
  end)

  http.sse(uri, {
    timeout = 60,
    follow_redirects = false,
    on_event = function(event)
      state.received = state.received + 1
      if state.received == 2 and event.data ~= "두 번째" then state.error = "SSE UTF-8 mismatch" end
    end,
    on_done = function(ok, err)
      state.done = ok == true
      if not ok then state.error = state.error or err or "SSE failed" end
    end,
  })
  return state
end

local function run()
  assert(common.normalize_path(core.root_project().path) == common.normalize_path(project),
    "Launch the supplied M8 project")
  core.root_view:open_doc(core.open_doc(project .. PATHSEP .. "welcome.txt"))
  present()
  mark("ready")
  if mode == "startup" then
    mark("done")
    return
  end
  record("M8 editor fixture mode " .. mode)
  if refresh_fallback then record("M8 display refresh unavailable; using 60 FPS") end
  local full = mode == "full"
  coroutine.yield(full and 60 or 10)
  mark("active")
  project_search("first")
  project_search("repeat")

  local stream = loopback_stream()
  await(function() return stream.received > 0 or stream.error end, 45, "No SSE data")
  assert(not stream.error, stream.error)
  edit_batch(1, function()
    assert(not stream.done and stream.received == 1, "The edit was expected during the active stream")
    stream.edited = true
  end)
  await(function() return stream.done or stream.error end, 45, "SSE did not finish")
  assert(not stream.error and stream.received == 3, stream.error or "Wrong SSE event count")
  record("M8 loopback SSE and concurrent editor input PASS")
  record("M8 edit/save/reopen checks cycle=1 files=30 PASS")

  if full then
    local started = system.get_time()
    for cycle = 2, 241 do
      coroutine.yield(60)
      edit_batch(cycle)
      record(("M8 edit/save/reopen checks cycle=%d files=30 PASS"):format(cycle))
    end
    record(("M8 soak cycles=240 elapsed_sec=%.1f"):format(system.get_time() - started))
  end
  table.sort(latency)
  record(("M8 synthetic text-input-to-frame p95_ms=%.2f samples=%d"):format(
    latency[math.ceil(#latency * 0.95)], #latency))
  record("M8 editor workload PASS")
  mark("done")
end

core.add_thread(function()
  core.step = function(...)
    local did_draw = editor_step(...)
    if did_draw then rendered = rendered + 1 end
    return did_draw
  end
  local ok, err = pcall(run)
  core.step = editor_step
  if not ok then record("M8 editor workload FAIL " .. tostring(err)) end
  core.quit(false)
end)
