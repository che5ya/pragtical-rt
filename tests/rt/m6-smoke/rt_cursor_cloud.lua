-- mod-version: 3.16 -- priority: 110
-- SPDX-License-Identifier: MIT
require "plugins.assistant"
local core = require "core"
local command = require "core.command"
local common = require "core.common"
local MarkdownView = require "core.markdownview"
local cloud = require "core.cursor_cloud"
local jobs = require "core.cursor_jobs"
local oauth = require "core.chatgpt_oauth"
local InputDialog = require "widget.inputdialog"
local MessageBox = require "widget.messagebox"
local dpapi = require "dpapi"
local crypto = require "auth_crypto"

local client, store, job, result, busy, unsaved
local retry_time, refresh_time, failures = 0, 0, 0
local validation = os.getenv("PRAGTICAL_RT_M6_VALIDATION")

local function report(message)
  if validation ~= "1" and validation ~= "2" then return end
  local file = io.open(EXEDIR .. PATHSEP .. "m6-validation.txt", "ab")
  if file then
    file:write(message .. "\r\n")
    file:close()
  end
end

local function note(message)
  core.log("Cursor Cloud: %s", message)
end

local function warn(message)
  core.warn("Cursor Cloud: %s", message)
end

local function ready(needs_job)
  if busy then warn("A request is in progress"); return end
  if not client then warn("Enter a Cursor Cloud API key first"); return end
  if system.get_time() < retry_time then warn("Wait for the Cursor Cloud retry window"); return end
  if needs_job and not job then warn("Start a job or select a saved job first"); return end
  return true
end

local function open_store()
  if store then return true end
  local err
  store, err = jobs.open(dpapi, USERDIR)
  if not store then warn(err); return end
  job = store:selected()
  return true
end

local function save()
  local ok, err = store:save(job)
  unsaved = not ok
  if not ok then
    warn(err)
    report("JOB SAVE FAILED")
  end
  return ok
end

local function new_id()
  local id, err = oauth.new_host_id(crypto)
  if not id then warn(err); return end
  return id:sub(#"urn:uuid:" + 1)
end

local function network_error(failure)
  failures = math.min(failures + 1, 6)
  local delay = math.max(5 * 2 ^ (failures - 1), failure.retry_after or 0)
  if failure.status == 429 or failure.retry_after then
    retry_time = math.max(retry_time, system.get_time() + delay)
  end
  refresh_time = system.get_time() + delay
  if failure.status == 400 or failure.status == 401
    or failure.status == 403 or failure.status == 404 then refresh_time = math.huge end
  warn(failure.message .. (failure.uncertain and ". Use Refresh Job to check the saved request." or ""))
  report("CURSOR REQUEST FAILED" .. (failure.status and (" HTTP " .. failure.status) or ""))
end

local function update(run)
  local changed = job.agent_id ~= run.agentId or job.run_id ~= run.id or job.status ~= run.status
    or (job.pending == "cancel" and cloud.is_terminal(run.status))
  job.agent_id, job.run_id, job.status = run.agentId, run.id, run.status
  if job.pending ~= "cancel" or cloud.is_terminal(run.status) then
    job.pending, job.request_id = nil, nil
  end
  result = run
  if changed or unsaved then save() end
  if changed or cloud.is_terminal(run.status) then report("RUN STATUS " .. run.status) end
  if #cloud.result_links(run, job.repository) > 0 then report("REVIEW LINK AVAILABLE") end
  return changed
end

local function accept_mutation(response, failure, action)
  busy = false
  if not response then
    if not failure.uncertain then
      job.pending, job.request_id = nil, nil
      if action == "create" then job.rejected = true end
      save()
    end
    network_error(failure)
    return
  end
  if action == "cancel" then
    if response.id ~= job.run_id then
      network_error({ message = "Unexpected cancel response", uncertain = true })
      return
    end
    note("Cancellation requested. Refresh Job shows when the run stops.")
    report("CANCEL REQUEST ACCEPTED")
  else
    local agent_id = job.agent_id
    if action == "create" then
      local agent = response.agent
      -- Some create responses are sparse. The paired agent and run must agree.
      agent_id = type(agent) == "table" and agent.id
    end
    local run, err = cloud.check_run(response.run, agent_id)
    if not run or (action == "follow" and run.id == job.run_id) then
      network_error({ message = err or "Cursor Cloud returned the prior run", uncertain = true })
      return
    end
    update(run)
    note("Run " .. run.status .. ". Review Result shows the remote job.")
    report(action == "create" and "CREATE ACCEPTED" or "FOLLOW-UP ACCEPTED")
  end
  failures, refresh_time = 0, system.get_time() + 5
end

local function read_run(agent_id, run_id, manual)
  client:run(agent_id, run_id, function(run, failure)
    busy = false
    if not run then return network_error(failure) end
    local checked, err = cloud.check_run(run, agent_id, run_id)
    if not checked then return network_error({ message = err }) end
    local changed = update(checked)
    failures, refresh_time = 0, system.get_time() + 5
    if manual or changed then note("Run " .. run.status .. ". Open Review Result for details.") end
    if validation == "2" then report("SAVED RUN READ AFTER RESTART") end
  end)
end

-- Recover a lost create response by matching the client-generated job ID on the service.
local function find_agent(page, cursor)
  client:list(cursor, function(response, failure)
    if not response then busy = false; return network_error(failure) end
    if type(response.items) == "table" then
      for _, agent in ipairs(response.items) do
        if cloud.matches_agent(agent, job) and cloud.valid_id(agent.latestRunId) then
          return read_run(agent.id, agent.latestRunId, true)
        end
      end
    end
    if page < 5 and type(response.nextCursor) == "string"
      and response.nextCursor ~= "" and response.nextCursor ~= cursor then
      return find_agent(page + 1, response.nextCursor)
    end
    busy = false
    warn("Pending create was not found in recent agents. Check the Cursor dashboard before starting a new job.")
  end)
end

local function refresh(manual)
  busy = true
  if job.pending == "create" then return find_agent(1) end
  if job.pending == "follow" then
    return client:agent(job.agent_id, function(agent, failure)
      busy = false
      if not agent then return network_error(failure) end
      if not cloud.matches_agent(agent, job) or not cloud.valid_id(agent.latestRunId)
        or agent.latestRunId == job.run_id then
        warn("Pending follow-up has no matching newer run. Check the Cursor dashboard.")
        return
      end
      local active_job = job
      local text = "Latest run " .. agent.latestRunId .. "\n"
        .. "Check this run in Cursor before attaching it to the saved job."
      MessageBox.info("Cursor Cloud | Recover Follow-up", text, function(_, button)
        if button == 1 and job == active_job and ready(true) then
          busy = true
          read_run(agent.id, agent.latestRunId, true)
        end
      end, MessageBox.BUTTONS_YES_NO)
    end)
  end
  read_run(job.agent_id, job.run_id, manual)
end

local function prompt(title, label, value, callback, password)
  local dialog = InputDialog(title, label, value or "")
  dialog.save:set_label("Continue")
  if password then dialog.text:set_password_mode(true) end
  function dialog:on_save(text)
    core.add_thread(function() callback(text) end)
  end
  local close = dialog.on_close
  function dialog:on_close()
    if password then self.text:set_text("") end
    close(self)
    self:destroy()
  end
  dialog:show()
end

local function consent(action, detail, submit)
  MessageBox.info("Cursor Cloud | " .. action, detail, function(_, button)
    if button == 1 then submit() else report("APPROVAL DECLINED") end
  end, MessageBox.BUTTONS_YES_NO)
end

local function enter_key()
  if busy or not open_store() then return end
  prompt("Cursor Cloud API Key", "Key is used for this editor session.", "", function(value)
    if busy or system.get_time() < retry_time then return warn("Wait before entering a new key") end
    local candidate, err = cloud.new(value:match("^%s*(.-)%s*$"))
    if not candidate then return warn(err) end
    busy = true
    candidate:identity(function(identity, failure)
      busy = false
      if not identity then return network_error(failure) end
      if type(identity.apiKeyName) ~= "string" then
        return warn("Cursor Cloud returned an unexpected API key identity")
      end
      client, failures, refresh_time = candidate, 0, 0
      report("API KEY VERIFIED")
      note(job and "Connected. Use Refresh Job to read the saved run." or "Connected. Use Start Job to begin.")
    end)
  end, true)
end

local function enter_task(title, callback)
  prompt(title, "Enter a task for the remote workspace (up to 1200 bytes).", "", function(value)
    if not cloud.valid_prompt(value) or #value > 1200 then
      return warn("Enter a task up to 1200 bytes")
    end
    callback(value)
  end)
end

local function start()
  if not ready() then return end
  local approved_client = client
  prompt("Cursor Cloud | GitHub Repository", "Enter the full GitHub repository URL.", "", function(url)
    local repo = cloud.repository(url)
    if not repo then return warn("Enter a URL such as https://github.com/owner/repo") end
    prompt("Cursor Cloud | Starting Ref", "Enter the Git branch or ref.", "main", function(ref)
      if not cloud.valid_ref(ref) then return warn("Enter a valid Git branch or ref") end
      enter_task("Cursor Cloud | Start Job", function(task)
        consent("Submit Job", repo .. "\nStarting ref: " .. ref .. "\n\n" .. task
          .. "\n\nRuns in a remote workspace and may incur Cursor usage charges. "
          .. "The agent can write a remote working branch.", function()
          if not ready() or client ~= approved_client then return end
          local id = new_id()
          if not id then return end
          local previous, previous_result = job, result
          job = { id = id, repository = repo, ref = ref, pending = "create", request_id = id }
          if not save() then job, result = previous, previous_result; return end
          result, busy = nil, true
          client:create(job, task, function(response, failure)
            accept_mutation(response, failure, "create")
          end)
        end)
      end)
    end)
  end)
end

local function mutate(action, task)
  local previous, run_id, approved_client = job, job.run_id, client
  local title = action == "follow" and "Submit Follow-up" or "Cancel Run"
  local detail = previous.repository .. "\nRun " .. previous.run_id
  if task then detail = detail .. "\n\n" .. task .. "\n\nThis run may incur Cursor usage charges." end
  consent(title, detail, function()
    if not ready(true) or job ~= previous or job.run_id ~= run_id
      or client ~= approved_client or job.pending
      or (action == "follow" and not cloud.is_terminal(job.status))
      or (action == "cancel" and not cloud.is_active(job.status)) then return end
    local id = new_id()
    if not id then return end
    job.pending, job.request_id = action, id
    if not save() then job.pending, job.request_id = nil, nil; return end
    busy = true
    local function callback(response, failure) accept_mutation(response, failure, action) end
    if task then client:follow_up(job, task, callback) else client:cancel(job, callback) end
  end)
end

local function list_choice(title, items, callback)
  core.command_view:enter(title, {
    suggest = function(text) return common.fuzzy_match(items, text) end,
    submit = function(_, item) if item then callback(item) end end,
  })
end

local function select_job()
  if busy or not open_store() then return end
  local items = {}
  for _, saved in ipairs(store:list()) do
    local status = saved.pending or saved.status or "Rejected"
    items[#items + 1] = { text = saved.repository .. " / " .. saved.ref,
      info = status .. " / " .. (saved.run_id or saved.id), job = saved }
  end
  if #items == 0 then return note("No saved jobs") end
  list_choice("Cursor Cloud Saved Jobs", items, function(item)
    if busy then return end
    local previous = job
    job = item.job
    if not save() then job = previous; return end
    result = nil
    note("Job selected. Use Refresh Job to retrieve it.")
  end)
end

local function review()
  if not job then return warn("Start a job or select a saved job first") end
  local lines = {
    "Cursor Cloud | Remote Workspace", "", job.repository, "Starting ref: " .. job.ref,
    "Agent: " .. (job.agent_id or "Pending"), "Run: " .. (job.run_id or "Pending"),
    "Status: " .. (job.status or (job.rejected and "Request rejected" or "Pending")),
  }
  if job.pending then lines[#lines + 1] = "Pending request: " .. job.pending end
  if result then
    for _, link in ipairs(cloud.result_links(result, job.repository)) do
      lines[#lines + 1] = link.label .. "\n" .. link.url
    end
    if type(result.result) == "string" then
      lines[#lines + 1] = "\nRemote result\n" .. result.result:sub(1, 65536)
    end
    if type(result.error) == "table" and type(result.error.message) == "string" then
      lines[#lines + 1] = "\nRemote error\n" .. result.error.message:sub(1, 4096)
    end
    if cloud.is_terminal(result.status) then report("TERMINAL RESULT REVIEWED") end
  else
    lines[#lines + 1] = "\nUse Refresh Job to retrieve the latest remote result."
  end
  -- Render service text as a code block so its markup can't introduce links or images.
  local plain = table.concat(lines, "\n"):gsub("\r\n?", "\n"):gsub("[%z\1-\8\11\12\14-\31\127]", "")
  local view = MarkdownView({ title = "Cursor Cloud Result", text = "    " .. plain:gsub("\n", "\n    ") })
  core.root_view:get_active_node_default():add_view(view)
end

local function open_link()
  if not job or not result then return warn("Refresh the job to retrieve review links") end
  local items = {}
  for _, link in ipairs(cloud.result_links(result, job.repository)) do
    items[#items + 1] = { text = link.label, info = link.url, url = link.url }
  end
  if #items == 0 then return note("No verified GitHub review link is available") end
  list_choice("Cursor Cloud Review Links", items, function(item)
    if system.open_url(item.url) then report("GITHUB REVIEW LINK OPENED") end
  end)
end

command.add(nil, {
  ["cursor-cloud:enter-api-key"] = enter_key,
  ["cursor-cloud:clear-api-key"] = function()
    if busy then return warn("Wait for the current request to finish") end
    client = nil
    note("Session API key cleared")
  end,
  ["cursor-cloud:start-job"] = start,
  ["cursor-cloud:select-saved-job"] = select_job,
  ["cursor-cloud:refresh-job"] = function()
    if not ready(true) then return end
    if job.rejected then return warn("The saved job was rejected before launch") end
    refresh(true)
  end,
  ["cursor-cloud:review-result"] = review,
  ["cursor-cloud:open-review-link"] = open_link,
  ["cursor-cloud:follow-up"] = function()
    if not ready(true) then return end
    if job.pending or not cloud.is_terminal(job.status) then return warn("Select a completed run") end
    local previous, run_id = job, job.run_id
    enter_task("Cursor Cloud | Follow-up", function(task)
      if previous == job and job.run_id == run_id then mutate("follow", task) end
    end)
  end,
  ["cursor-cloud:cancel-run"] = function()
    if not ready(true) then return end
    if job.pending or not cloud.is_active(job.status) then return warn("Select an active run") end
    mutate("cancel")
  end,
})

core.menu_view:register({ "tools", "assistant" }, {
  { id = "cursor-cloud", text = "Cursor Cloud Workspace", items = {
    { id = "key", text = "Enter API Key...", command = "cursor-cloud:enter-api-key" },
    { id = "start", text = "Start Job...", command = "cursor-cloud:start-job" },
    { id = "select", text = "Select Saved Job...", command = "cursor-cloud:select-saved-job" },
    { id = "refresh", text = "Refresh Job", command = "cursor-cloud:refresh-job" },
    { id = "review", text = "Review Result", command = "cursor-cloud:review-result" },
    { id = "links", text = "Open Review Link...", command = "cursor-cloud:open-review-link" },
    { id = "follow", text = "Follow Up...", command = "cursor-cloud:follow-up" },
    { id = "cancel", text = "Cancel Run...", command = "cursor-cloud:cancel-run" },
    { id = "clear", text = "Clear API Key", command = "cursor-cloud:clear-api-key" },
  } },
}, "rt-cursor-cloud")

core.add_thread(function()
  while true do
    coroutine.yield(1)
    if client and job and not busy and cloud.is_active(job.status)
      and system.get_time() >= math.max(retry_time, refresh_time) then
      refresh(false)
    end
  end
end)
