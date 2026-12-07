-- SPDX-License-Identifier: MIT
local core = require "core"
local common = require "core.common"
local config = require "core.config"
local json = require "core.json"
local process = require "process"
local test = require "core.test"

local plugin = "rt_install_fixture"
local license_url = "https://raw.githubusercontent.com/pragtical/pragtical/v3.16.0/LICENSE"

local function write(path, data)
  local file = assert(io.open(path, "wb"))
  assert(file:write(data))
  assert(file:close())
end

local function read(path)
  local file = assert(io.open(path, "rb"))
  local result = assert(file:read("*a"))
  file:close()
  return result
end

local function run(context, ...)
  local args = {
    context.binary, "--quiet", "--assume-yes", "--no-install-optional",
    "--mod-version=" .. MOD_VERSION_STRING, "--binary=" .. EXEFILE,
    "--datadir=" .. DATADIR, "--userdir=" .. context.root .. "/user",
    "--cachedir=" .. context.root .. "/cache", "--configdir=" .. context.root .. "/config",
    "--tmpdir=" .. context.root .. "/tmp", "--bottledir=" .. context.root .. "/bottles",
    "--ssl-certs=" .. DATADIR .. "/cacert.pem", ...
  }
  local proc = assert(process.start(args, {
    cwd = context.root, stdout = process.REDIRECT_PIPE, stderr = process.REDIRECT_STDOUT
  }))
  context.proc = proc
  local output, deadline = {}, system.get_time() + 30
  while true do
    local data = proc:read_stdout(8192)
    if data and #data > 0 then output[#output + 1] = data end
    if not proc:running() and data == nil then break end
    test.ok(system.get_time() < deadline, "PPM command timed out")
    coroutine.yield(0.01)
  end
  context.proc = nil
  test.equal(proc:returncode(), 0, table.concat(args, " ") .. "\n" .. table.concat(output))
  return table.concat(output)
end

local function fixture(root, version)
  local path = "plugins/" .. plugin .. ".lua"
  local contents = "-- mod-version: " .. MOD_VERSION_STRING .. "\nreturn " .. version .. "\n"
  write(root .. "/" .. path, contents)
  write(root .. "/manifest.json", json.encode({ addons = {
    { id = plugin, path = path, version = tostring(version) .. ".0", mod_version = MOD_VERSION_STRING }
  } }))
  return contents
end

test.describe("Installed PPM", function()
  test.before_each(function(context)
    local manager = config.plugins.plugin_manager
    local extension = PLATFORM == "Windows" and ".exe" or ""
    local bundled = DATADIR .. "/plugins/plugin_manager/ppm." .. ARCH .. extension
    context.binary = os.getenv("PRAGTICAL_RT_PPM") or (manager and manager.ppm_binary_path) or bundled
    test.ok(system.get_file_info(context.binary), "PPM executable missing at " .. context.binary)
    context.root = core.temp_filename("-ppm-install")
    assert(common.mkdirp(context.root .. PATHSEP .. "user"))
  end)

  test.after_each(function(context)
    if context.proc and context.proc:running() then
      context.proc:kill()
      context.proc:wait(3000, 0.02)
    end
    if context.root then common.rm(context.root, true) end
  end)

  test.test("Lists, installs, upgrades and removes a local Lua plugin", function(context)
    local repo = context.root .. PATHSEP .. "repo"
    assert(common.mkdirp(repo .. PATHSEP .. "plugins"))
    local first = fixture(repo, 1)
    local installed = context.root .. "/user/plugins/" .. plugin .. ".lua"
    run(context, "init", "none")
    run(context, "repo", "add", repo)
    test.contains(run(context, "--json", "list", plugin), plugin)
    run(context, "install", plugin)
    test.equal(read(installed), first)
    local second = fixture(repo, 2)
    run(context, "upgrade", plugin)
    test.equal(read(installed), second)
    run(context, "uninstall", plugin)
    test.not_ok(system.get_file_info(installed))
  end)

  test.test("Downloads a public file with the packaged TLS CA bundle", function(context)
    local output = context.root .. "/license.txt"
    run(context, "init", "none")
    run(context, "download", license_url, output)
    test.contains(read(output), "Copyright (c) 2023 Pragtical Team")
  end)
end)
