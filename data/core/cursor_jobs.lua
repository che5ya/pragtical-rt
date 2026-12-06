-- SPDX-License-Identifier: MIT
local cloud = require "core.cursor_cloud"
local json = require "core.json"

local jobs = {}
local Store = {}
Store.__index = Store
local purpose = "Pragtical RT Cursor Cloud jobs v1"
local limit = 1024 * 1024
local pending_actions = { create = true, follow = true, cancel = true }

-- Copy only the coordinates needed to resume. Prompts, keys, and results stay in memory.
local function record(job)
  if type(job) ~= "table" or not cloud.valid_id(job.id)
    or not cloud.repository(job.repository) or not cloud.valid_ref(job.ref)
    or (job.pending and not pending_actions[job.pending])
    or (job.pending and not cloud.valid_id(job.request_id))
    or (job.rejected ~= nil and job.rejected ~= true) then return nil end
  if job.agent_id or job.run_id or job.status then
    if not cloud.valid_id(job.agent_id) or not cloud.valid_id(job.run_id)
      or not (cloud.is_active(job.status) or cloud.is_terminal(job.status))
      or job.pending == "create" or job.rejected then return nil end
  elseif job.pending ~= "create" and not job.rejected then
    return nil
  end
  return {
    id = job.id,
    repository = cloud.repository(job.repository),
    ref = job.ref,
    agent_id = job.agent_id,
    run_id = job.run_id,
    status = job.status,
    rejected = job.rejected,
    pending = job.pending,
    request_id = job.pending and job.request_id or nil,
  }
end

local function load(dpapi, path)
  local info = system.get_file_info(path)
  if not info then return { jobs = {} } end
  if info.type ~= "file" or info.size > limit then return nil end
  local file = io.open(path, "rb")
  if not file then return nil end
  local blob = file:read(limit + 1)
  file:close()
  if not blob or #blob > limit then return nil end
  local plain = dpapi.unprotect(blob, purpose)
  if not plain or #plain > limit then return nil end
  local ok, db = pcall(json.decode, plain)
  if not ok or type(db) ~= "table" or type(db.jobs) ~= "table" then return nil end
  local result = { jobs = {}, selected = db.selected }
  for id, job in pairs(db.jobs) do
    local item = record(job)
    if not item or id ~= item.id then return nil end
    result.jobs[id] = item
  end
  if result.selected and not result.jobs[result.selected] then return nil end
  return result
end

function jobs.open(dpapi, directory)
  local path = directory .. PATHSEP .. "cursor-cloud-jobs.dpapi"
  local lock = dpapi.lock(path .. ".lock")
  if not lock then return nil, "Close the other Cursor Cloud editor using this profile" end
  local db = load(dpapi, path)
  if not db then
    lock:close()
    return nil, "Could not read the protected Cursor Cloud job file"
  end
  return setmetatable({ dpapi = dpapi, path = path, lock = lock, db = db }, Store)
end

function Store:close()
  self.lock:close()
end

function Store:save(job)
  local item = record(job)
  if not item then return nil, "Invalid Cursor Cloud job record" end
  local saved, selected = self.db.jobs[item.id], self.db.selected
  self.db.jobs[item.id], self.db.selected = item, item.id
  local data = json.encode(self.db)
  local blob = #data <= limit and self.dpapi.protect(data, purpose)
  if blob and #blob <= limit and self.dpapi.write(self.path, blob) then return true end
  self.db.jobs[item.id], self.db.selected = saved, selected
  return nil, "Could not save the protected Cursor Cloud job file"
end

function Store:list()
  local items = {}
  for _, job in pairs(self.db.jobs) do items[#items + 1] = record(job) end
  return items
end

function Store:selected()
  local job = self.db.jobs[self.db.selected]
  return job and record(job)
end

return jobs
