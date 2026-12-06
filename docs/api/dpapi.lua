---@meta

---Windows Data Protection API for binary data scoped to the current user.
---Load this module on Windows. Operations use the supplied purpose as DPAPI
---optional entropy. Use a stable, provider-specific string across restarts.
---The purpose is a namespace and does not need to be secret.
---
---@class dpapi
local dpapi = {}

---Protect binary data without showing Windows UI.
---@param data string
---@param purpose string Nonempty purpose for the blob.
---@return string? blob Protected binary data suitable for persistence.
---@return string? error Windows error on failure.
function dpapi.protect(data, purpose) end

---Unprotect a blob created with the same purpose and Windows user.
---@param blob string
---@param purpose string Nonempty purpose used to protect the blob.
---@return string? data Plaintext remains in a Lua string. Avoid logging or persisting it.
---@return string? error Windows error on failure.
function dpapi.unprotect(blob, purpose) end

---Take an exclusive account-store lock. Its Windows handle closes on GC.
---@param path string Path in the application's data directory.
---@return table? lock Call lock:close() to release the lock.
---@return string? error
function dpapi.lock(path) end

---Write an already protected blob via a temporary file in the destination directory.
---@param path string
---@param blob string
---@return boolean? written
---@return string? error
function dpapi.write(path, blob) end

return dpapi
