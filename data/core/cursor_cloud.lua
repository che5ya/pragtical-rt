-- SPDX-License-Identifier: MIT
-- Cursor Cloud Agents v1. The calling UI owns consent and job persistence.
local http = require "core.http"
local json = require "core.json"

local cloud = {}
local Client = {}
Client.__index = Client
local origin = "https://api.cursor.com"
local max_response = 2 * 1024 * 1024

local active = { CREATING = true, RUNNING = true }
local terminal = { FINISHED = true, ERROR = true, CANCELLED = true, EXPIRED = true }

function cloud.is_terminal(status)
  return terminal[status] == true
end

function cloud.is_active(status)
  return active[status] == true
end

function cloud.repository(value)
  if type(value) ~= "string" or #value > 240 then return nil end
  local owner, name = value:match("^https://github%.com/([%w%-]+)/([%w_.%-]+)/?$")
  if not owner or #owner > 39 or #name > 100 or name == "." or name == ".." then return nil end
  name = name:gsub("%.git$", "")
  if name == "" or name == "." or name == ".." then return nil end
  return "https://github.com/" .. owner .. "/" .. name
end

function cloud.valid_ref(value)
  if type(value) ~= "string" or #value > 255 or not value:match("^[%w_./%-]+$")
    or value:sub(1, 1) == "-" or value:sub(-1) == "." or value:sub(-1) == "/"
    or value:sub(1, 1) == "/" or value:find("..", 1, true) or value:find("//", 1, true)
  then return false end
  for component in value:gmatch("[^/]+") do
    if component:sub(1, 1) == "." or component:sub(-5) == ".lock" then return false end
  end
  return true
end

function cloud.valid_id(value)
  return type(value) == "string" and #value <= 160 and value:match("^[%w][%w_%-]*$") ~= nil
end

function cloud.valid_prompt(value)
  return type(value) == "string" and #value <= 16000 and value:match("%S")
    and not value:find("\0", 1, true)
end

function cloud.new(key)
  if type(key) ~= "string" or #key > 1024 or not key:match("^[%w_.%-]+$") then
    return nil, "Enter a valid Cursor Cloud API key"
  end
  return setmetatable({ key = key }, Client)
end

local function retry_after(info)
  for key, value in pairs(info and info.headers or {}) do
    if key:lower() == "retry-after" and tostring(value):match("^%d+$") then
      return tonumber(value)
    end
  end
end

local function request(client, method, path, payload, idempotency, callback)
  local headers = { Authorization = "Bearer " .. client.key, Accept = "application/json" }
  if payload then headers["Content-Type"] = "application/json" end
  if idempotency then headers["Idempotency-Key"] = idempotency end
  local chunks, length = {}, 0
  http.request(method, origin .. path, {
    headers = headers,
    body = payload and json.encode(payload) or nil,
    decode_json = false,
    follow_redirects = false,
    timeout = 20,
    is_cancelled = function() return length > max_response end,
    on_chunk = function(chunk)
      length = length + #chunk
      if length <= max_response then chunks[#chunks + 1] = chunk end
    end,
    on_done = function(ok, _, _, info)
      local status = info and info.status
      local failure = {
        status = status,
        retry_after = retry_after(info),
        uncertain = method ~= "GET" and (not status
          or status < 400 or status >= 500 or status == 408 or status == 409),
      }
      if not ok or not status or status < 200 or status >= 300 or length > max_response then
        failure.message = status and ("Cursor Cloud HTTP " .. status) or "Cursor Cloud connection failed"
        if length > max_response then failure.message = "Cursor Cloud response is too large" end
        callback(nil, failure)
        return
      end
      local decoded, result = pcall(json.decode, table.concat(chunks))
      if not decoded or type(result) ~= "table" then
        failure.message = "Invalid Cursor Cloud response"
        callback(nil, failure)
        return
      end
      callback(result)
    end,
  })
end

local function invalid(callback, message)
  callback(nil, { message = message })
end

function Client:identity(callback)
  request(self, "GET", "/v1/me", nil, nil, callback)
end

function Client:create(job, prompt, callback)
  local repo = cloud.repository(job.repository)
  if not repo or not cloud.valid_ref(job.ref) or not cloud.valid_prompt(prompt)
    or not cloud.valid_id(job.id) then
    return invalid(callback, "A GitHub repository, starting ref and prompt are required")
  end
  request(self, "POST", "/v1/agents", {
    prompt = { text = prompt },
    env = { type = "cloud" },
    repos = { { url = repo, startingRef = job.ref } },
    name = "Pragtical RT",
    mode = "agent",
    workOnCurrentBranch = false,
    autoCreatePR = false,
    metadata = { pragtical_rt_job_id = job.id },
  }, job.id, callback)
end

function Client:list(cursor, callback)
  local path = "/v1/agents?limit=50"
  if cursor then
    if type(cursor) ~= "string" or #cursor > 2048 then return invalid(callback, "Invalid Cursor Cloud page cursor") end
    path = path .. "&cursor=" .. cursor:gsub("([^%w_.~%-])", function(byte)
      return ("%%%02X"):format(byte:byte())
    end)
  end
  request(self, "GET", path, nil, nil, callback)
end

function Client:agent(agent_id, callback)
  if not cloud.valid_id(agent_id) then return invalid(callback, "Invalid Cursor Cloud agent ID") end
  request(self, "GET", "/v1/agents/" .. agent_id, nil, nil, callback)
end

function Client:run(agent_id, run_id, callback)
  if not cloud.valid_id(agent_id) or not cloud.valid_id(run_id) then return invalid(callback, "Invalid Cursor Cloud run ID") end
  request(self, "GET", "/v1/agents/" .. agent_id .. "/runs/" .. run_id, nil, nil, callback)
end

function Client:follow_up(job, prompt, callback)
  if not cloud.valid_id(job.agent_id) or not cloud.valid_id(job.request_id) or not cloud.valid_prompt(prompt)
    or not terminal[job.status] then
    return invalid(callback, "A completed Cursor Cloud run is required for a follow-up")
  end
  request(self, "POST", "/v1/agents/" .. job.agent_id .. "/runs", {
    prompt = { text = prompt },
    mode = "agent",
  }, job.request_id, callback)
end

function Client:cancel(job, callback)
  if not cloud.valid_id(job.agent_id) or not cloud.valid_id(job.run_id)
    or not cloud.valid_id(job.request_id) or not active[job.status] then
    return invalid(callback, "An active Cursor Cloud run is required for cancellation")
  end
  request(self, "POST", "/v1/agents/" .. job.agent_id .. "/runs/" .. job.run_id .. "/cancel",
    nil, job.request_id, callback)
end

function cloud.check_run(run, agent_id, run_id)
  if type(run) ~= "table" or not cloud.valid_id(run.id) or not cloud.valid_id(agent_id)
    or run.agentId ~= agent_id
    or (run_id and run.id ~= run_id) or not (active[run.status] or terminal[run.status]) then
    return nil, "Cursor Cloud returned a mismatched run or an unknown status"
  end
  return run
end

function cloud.result_links(run, repository)
  local urls = {}
  local branches = type(run.git) == "table" and run.git.branches
  if type(branches) ~= "table" then return urls end
  for _, branch in ipairs(branches) do
    local repo = type(branch) == "table" and cloud.repository(branch.repoUrl)
    if repo and repo:lower() == repository:lower() then
      if cloud.valid_ref(branch.branch) then
        urls[#urls + 1] = { label = "Branch " .. branch.branch, url = repo .. "/tree/" .. branch.branch }
      end
      local pr_repo, number
      if type(branch.prUrl) == "string" then
        pr_repo, number = branch.prUrl:match("^(https://github%.com/[%w%-]+/[%w_.%-]+)/pull/(%d+)$")
      end
      if pr_repo and pr_repo:lower() == repo:lower() then
        urls[#urls + 1] = { label = "Pull request #" .. number, url = repo .. "/pull/" .. number }
      end
    end
  end
  return urls
end

function cloud.matches_agent(agent, job)
  if type(agent) ~= "table" or not cloud.valid_id(agent.id)
    or (job.agent_id and agent.id ~= job.agent_id)
    or type(agent.metadata) ~= "table" or agent.metadata.pragtical_rt_job_id ~= job.id
    or type(agent.repos) ~= "table" or #agent.repos ~= 1 then return false end
  local entry = agent.repos[1]
  local repo = type(entry) == "table" and cloud.repository(entry.url)
  return repo and repo:lower() == job.repository:lower()
    and (entry.startingRef == nil or entry.startingRef == job.ref)
end

return cloud
