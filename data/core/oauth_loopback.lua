-- SPDX-License-Identifier: MIT
local net = require "net"

local loopback = {}
local Session = {}
Session.__index = Session

local max_request = 16384
local client_deadline = 2

function loopback.listen(path, timeout)
  local address = net.resolve_address("127.0.0.1")
  if not address or address:wait_until_resolved(250) ~= "success" or address:get_ip() ~= "127.0.0.1" then
    return nil, "IPv4 loopback is unavailable"
  end

  local preferred = 1455
  for attempt = 0, 16 do
    local port = attempt == 0 and preferred or (49151 + attempt)
    local server = net.create_server(address, port)
    if server then
      return setmetatable({
        server = server,
        port = port,
        path = path,
        deadline = system.get_time() + timeout,
      }, Session)
    end
  end
  return nil, "No local callback port is available"
end

local function query_from_request(request, path, port)
  local line, headers = request:match("^(.-)\r\n(.*)\r\n\r\n$")
  if not line then return nil end
  local target = line:match("^GET ([^%s]+) HTTP/1%.[01]$")
  local target_path, query
  if target then target_path, query = target:match("^([^?]+)%?(.*)$") end
  if target_path ~= path or not query or query == "" then return nil end

  local authority
  for header in (headers .. "\r\n"):gmatch("(.-)\r\n") do
    local key, value = header:match("^([%w%-]+):%s*(.-)%s*$")
    if not key then return nil end
    key = key:lower()
    if key == "host" then
      if authority then return nil end
      authority = value
    elseif key == "transfer-encoding" or (key == "content-length" and value ~= "0") then
      return nil
    end
  end
  if authority ~= "127.0.0.1:" .. port then return nil end
  return query
end

local function response(status, message)
  return "HTTP/1.1 " .. status .. "\r\nContent-Type: text/plain; charset=utf-8\r\n"
    .. "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\n"
    .. "Connection: close\r\nContent-Length: " .. #message .. "\r\n\r\n" .. message
end

function Session:close()
  if self.client then self.client:close() end
  if self.server then self.server:close() end
  self.client, self.server, self.request, self.reply = nil, nil, nil, nil
end

local function close_client(self)
  self.client:close()
  self.client, self.request, self.reply = nil, nil, nil
end

---Poll from the editor's cooperative event loop. The handler returns the
---value, a fixed diagnostic, and whether this authorization attempt ended.
function Session:poll(handle_query)
  if not self.server and not self.client then return nil, "Local callback listener is closed" end
  local now = system.get_time()
  if now >= self.deadline then
    self:close()
    return nil, "ChatGPT sign-in timed out"
  end
  if not self.client then
    local client, err = self.server:accept()
    if err then self:close(); return nil, "Local callback listener failed" end
    if not client then return end
    self.client, self.request, self.client_deadline = client, "", now + client_deadline
  end

  if now >= self.client_deadline then
    close_client(self)
  elseif self.reply then
    local written = self.reply == "" and 0 or self.client:write(self.reply)
    if not written then
      close_client(self)
    else
      self.reply = self.reply:sub(written + 1)
      if self.reply == "" and (self.client:get_pending_writes() or 0) == 0 then close_client(self) end
    end
  else
    local chunk = self.client:read(max_request + 1 - #self.request)
    if not chunk then
      close_client(self)
    else
      self.request = self.request .. chunk
      local complete = self.request:find("\r\n\r\n", 1, true)
      if complete or #self.request > max_request then
        local query = complete and complete + 3 == #self.request and #self.request <= max_request
          and query_from_request(self.request, self.path, self.port)
        if query then self.result, self.problem, self.finished = handle_query(query) end
        self.request = nil
        self.reply = self.finished
          and response("200 OK", "Open Pragtical RT to continue signing in. You can close this tab.")
          or response("400 Bad Request", "This request does not match an active Pragtical RT sign-in.")
      end
    end
  end

  if not self.client and self.finished then
    self:close()
    return self.result, self.problem
  end
end

return loopback
