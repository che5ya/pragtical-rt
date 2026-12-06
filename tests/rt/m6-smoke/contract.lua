-- SPDX-License-Identifier: MIT
local test = require "core.test"
local http = require "core.http"
local json = require "core.json"
local cloud = require "core.cursor_cloud"
local jobs = require "core.cursor_jobs"
local key = "synthetic-cursor-key"
local repo = "https://github.com/example/fixture"
local job_id = "fixture-job-id"
local agent_id, run_id = "bc_fixture", "run_top"

local function initial_job()
  return { id = job_id, repository = repo, ref = "feature/base", pending = "create",
    request_id = job_id }
end

local function with_http(handler, run)
  local previous = http.request
  http.request = handler
  local ok, err = pcall(run, assert(cloud.new(key)))
  http.request = previous
  assert(ok, err)
end

local function respond(options, status, payload, headers)
  if payload then options.on_chunk(json.encode(payload)) end
  options.on_done(true, nil, nil, { status = status, headers = headers or {} })
end

test.test("Cursor Cloud requires a GitHub URL and safe ref, IDs, prompt and header", function()
  test.equal(cloud.repository(repo .. ".git/"), repo)
  test.is_nil(cloud.repository("https://github.com.evil.example/example/fixture"))
  test.is_nil(cloud.repository(repo .. "?ref=main"))
  test.is_nil(cloud.repository("https://github.com@elsewhere.example/example/fixture"))
  test.is_nil(cloud.repository("https://github.com/example/.."))
  test.ok(cloud.valid_ref("feature/fix.a"))
  test.not_ok(cloud.valid_ref("refs/../main"))
  test.not_ok(cloud.valid_ref("refs/main.lock"))
  test.not_ok(cloud.valid_ref("refs/.main"))
  test.not_ok(cloud.valid_id("../run_top"))
  test.not_ok(cloud.valid_prompt(" \t"))
  test.not_ok(cloud.valid_prompt("one\0two"))
  test.is_nil(cloud.new(key .. "\r\nX-Injected: 1"))
end)

test.test("Cursor Cloud identity uses v1 HTTPS Bearer without redirects", function()
  with_http(function(method, url, options)
    test.equal(method, "GET")
    test.equal(url, "https://api.cursor.com/v1/me")
    test.equal(options.headers.Authorization, "Bearer " .. key)
    test.equal(options.follow_redirects, false)
    test.is_nil(options.body)
    respond(options, 200, { apiKeyName = "fixture" })
  end, function(client)
    client:identity(function(value) test.equal(value.apiKeyName, "fixture") end)
  end)
end)

test.test("Cursor Cloud create uses one selected repository and an idempotent v1 request", function()
  with_http(function(method, url, options)
    test.equal(method, "POST")
    test.equal(url, "https://api.cursor.com/v1/agents")
    test.equal(options.headers["Idempotency-Key"], job_id)
    local body = json.decode(options.body)
    test.equal(body.env.type, "cloud")
    test.equal(body.prompt.text, "한글")
    test.equal(#body.repos, 1)
    test.equal(body.repos[1].url, repo)
    test.equal(body.repos[1].startingRef, "feature/base")
    test.equal(body.metadata.pragtical_rt_job_id, job_id)
    test.equal(body.workOnCurrentBranch, false)
    test.equal(body.autoCreatePR, false)
    test.is_nil(body.envVars)
    respond(options, 200, { agent = { id = agent_id },
      run = { agentId = agent_id, id = run_id, status = "CREATING" } })
  end, function(client)
    client:create(initial_job(), "한글", function(value)
      test.equal(assert(cloud.check_run(value.run, value.agent.id)).id, run_id)
    end)
  end)
end)

test.test("Cursor Cloud routes reads, follow-up and cancel by validated IDs", function()
  local calls = 0
  local expected = {
    { "GET", "/v1/agents?limit=50&cursor=abc%2B%2F%3D%26" },
    { "GET", "/v1/agents/" .. agent_id },
    { "GET", "/v1/agents/" .. agent_id .. "/runs/" .. run_id },
    { "POST", "/v1/agents/" .. agent_id .. "/runs" },
    { "POST", "/v1/agents/" .. agent_id .. "/runs/" .. run_id .. "/cancel" },
  }
  with_http(function(method, url, options)
    calls = calls + 1
    test.equal(method, expected[calls][1])
    test.equal(url, "https://api.cursor.com" .. expected[calls][2])
    if calls == 4 then
      test.equal(options.headers["Idempotency-Key"], "new-request")
      test.equal(json.decode(options.body).prompt.text, "Continue")
    end
    respond(options, 200, { id = run_id })
  end, function(client)
    local function check(response) test.equal(response.id, run_id) end
    client:list("abc+/=&", check)
    client:agent(agent_id, check)
    client:run(agent_id, run_id, check)
    local job = { agent_id = agent_id, run_id = run_id, status = "FINISHED", request_id = "new-request" }
    client:follow_up(job, "Continue", check)
    job.status = "RUNNING"
    client:cancel(job, check)
    client:run(agent_id, "../invalid", function(value) test.is_nil(value) end)
  end)
  test.equal(calls, #expected)
end)

test.test("Cursor Cloud reports rate limits and does not retry ambiguous writes", function()
  local calls = 0
  with_http(function(_, _, options)
    calls = calls + 1
    if calls == 1 then
      respond(options, 429, { message = key }, { ["retry-after"] = "60" })
    elseif calls == 2 then
      options.on_done(false, key)
    else
      options.on_chunk("not json")
      options.on_done(true, nil, nil, { status = 200 })
    end
  end, function(client)
    client:create(initial_job(), "Go", function(value, failure)
      test.is_nil(value)
      test.equal(failure.retry_after, 60)
      test.equal(failure.uncertain, false)
      test.equal(failure.message, "Cursor Cloud HTTP 429")
    end)
    for _ = 1, 2 do
      client:create(initial_job(), "Go", function(value, failure)
        test.is_nil(value)
        test.ok(failure.uncertain)
        test.not_ok(failure.message:find(key, 1, true))
      end)
    end
  end)
  test.equal(calls, 3)
end)

test.test("Cursor Cloud recovery and result links stay on the authorized repository", function()
  local job = initial_job()
  local agent = { id = agent_id, metadata = { pragtical_rt_job_id = job.id },
    repos = { { url = repo, startingRef = job.ref } } }
  test.ok(cloud.matches_agent(agent, job))
  agent.repos[1].startingRef = "main"
  test.not_ok(cloud.matches_agent(agent, job))
  test.is_nil(cloud.check_run({ id = run_id, status = "RUNNING" }))
  test.is_nil(cloud.check_run({ id = run_id, agentId = "another", status = "FINISHED" }, agent_id))
  local run = { id = run_id, agentId = agent_id, status = "FINISHED",
    git = { branches = {
      { repoUrl = repo, branch = "cursor/fixture", prUrl = repo .. "/pull/14" },
      { repoUrl = repo, branch = "../bad", prUrl = "https://evil.example/pull/14" },
      { repoUrl = "https://github.com/different/fixture", branch = "main" },
    } } }
  test.equal(assert(cloud.check_run(run, agent_id, run_id)), run)
  local links = cloud.result_links(run, repo)
  test.equal(#links, 2)
  test.equal(links[1].url, repo .. "/tree/cursor/fixture")
  test.equal(links[2].url, repo .. "/pull/14")
end)

test.test("Cursor Cloud store restores approved IDs and excludes prompts and keys", function()
  local unlocks, writes = 0, 0
  local pretend_crypto = {
    lock = function() return { close = function() unlocks = unlocks + 1 end } end,
    protect = function(json_text) return json_text:reverse() end,
    unprotect = function(blob) return blob:reverse() end,
    write = function(path, blob)
      assert(writes ~= 2, "fixture write must be blocked")
      local file = assert(io.open(path, "wb"))
      assert(file:write(blob))
      assert(file:close())
      writes = writes + 1
      return true
    end,
  }
  local dir = USERDIR .. PATHSEP .. "m6-contract-" .. system.get_process_id()
  local path = dir .. PATHSEP .. "cursor-cloud-jobs.dpapi"
  assert(system.mkdir(dir))
  local ok, err = pcall(function()
    local store = assert(jobs.open(pretend_crypto, dir))
    local job = initial_job()
    job.prompt, job.key = "fixture-prompt", key
    assert(store:save(job))
    job.agent_id, job.run_id, job.status = agent_id, run_id, "RUNNING"
    job.pending, job.request_id = nil, nil
    assert(store:save(job))
    store:close()
    local file = assert(io.open(path, "rb"))
    local saved = assert(file:read("*a")):reverse()
    assert(file:close())
    test.not_ok(saved:find(key, 1, true))
    test.not_ok(saved:find("fixture-prompt", 1, true))
    local resumed = assert(jobs.open(pretend_crypto, dir))
    test.equal(resumed:selected().run_id, run_id)
    test.equal(#resumed:list(), 1)
    local bad = resumed:selected()
    bad.run_id = "../../path"
    test.is_nil(resumed:save(bad))
    resumed:close()
  end)
  os.remove(path)
  system.rmdir(dir)
  assert(ok, err)
  test.equal(unlocks, 2)
  test.equal(writes, 2)
end)
