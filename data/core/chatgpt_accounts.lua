-- SPDX-License-Identifier: MIT
local json = require "core.json"
local oauth = require "core.chatgpt_oauth"

local accounts = {}
local Store = {}
Store.__index = Store
local purpose = "Pragtical RT ChatGPT registrations v1"
local max_size = 1024 * 1024

local function load(dpapi, path)
  local info = system.get_file_info(path)
  if not info then return nil, nil end
  if info.type ~= "file" or info.size > max_size then return nil, "Invalid ChatGPT credential file" end
  local file = io.open(path, "rb")
  if not file then return nil, "Could not read ChatGPT credentials" end
  local blob = file:read(max_size + 1)
  file:close()
  if not blob or #blob > max_size then return nil, "Invalid ChatGPT credential file" end
  local plaintext, err = dpapi.unprotect(blob, purpose)
  if not plaintext then return nil, err end
  local ok, db = pcall(json.decode, plaintext)
  if not ok or type(db) ~= "table" or type(db.host_id) ~= "string" or type(db.accounts) ~= "table" then
    return nil, "Invalid ChatGPT credential record"
  end
  return db
end

function accounts.open(dpapi, crypto, directory)
  local path = directory .. PATHSEP .. "chatgpt-plan.dpapi"
  local lock, lock_error = dpapi.lock(path .. ".lock")
  if not lock then return nil, lock_error end
  local db, err = load(dpapi, path)
  if err then lock:close(); return nil, err end
  local store = setmetatable({ dpapi = dpapi, path = path, lock = lock, db = db }, Store)
  if not db then
    local host, host_error = oauth.new_host_id(crypto)
    if not host then lock:close(); return nil, host_error end
    store.db = { host_id = host, accounts = {} }
    local ok, save_error = store:save()
    if not ok then lock:close(); return nil, save_error end
  end
  return store
end

function Store:save()
  local blob, err = self.dpapi.protect(json.encode(self.db), purpose)
  if not blob then return nil, err end
  if #blob > max_size then return nil, "ChatGPT credential record is too large" end
  return self.dpapi.write(self.path, blob)
end

function Store:activate(account)
  local previous = self.db.accounts[account.client_id]
  if previous and previous.subject ~= account.subject then return nil, "ChatGPT account did not match its registration" end
  self.db.accounts[account.client_id], self.db.active = account, account.client_id
  -- Keep a rotated refresh token in memory if the disk write fails. A later
  -- save can persist the one usable token rather than replaying the old one.
  return self:save()
end

function Store:active()
  return self.db.accounts[self.db.active]
end

function Store:sign_out(client_id)
  local account = self.db.accounts[client_id]
  if account then
    account.access_token, account.refresh_token, account.id_token = nil, nil, nil
    account.plan_enabled, account.scopes, account.expires_at = false, nil, nil
  end
  if self.db.active == client_id then self.db.active = nil end
  return self:save()
end

return accounts
