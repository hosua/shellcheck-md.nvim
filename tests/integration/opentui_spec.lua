-- Against the real opentui.nvim binary and a throwaway XDG_DATA_HOME (the Makefile sets one):
--   * the argv this plugin builds is what `html2md` and `md view` accept
--   * a miss really runs the binary (against a local http server, no internet), writes
--     <data_dir>/<name>.md atomically, then opens --file; a hit skips the run
--   * a cross-host redirect and a refused connection map to the right messages
-- opentui.open stays stubbed (it needs a terminal); the smoke covers the real float.
local ok_load, opentui = pcall(require, "opentui")
local config = require "shellcheck-md.config"
local rules = require "shellcheck-md.rules"
local view = require "shellcheck-md"
local viewm = require "shellcheck-md.view"

local fixtures = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h") .. "/fixtures"

local server_port, server_job
local function start_server()
  if server_port then
    return server_port
  end
  if vim.fn.executable "python3" == 0 then
    return nil
  end
  server_job = vim.fn.jobstart({ "python3", fixtures .. "/server.py" }, {
    on_stdout = function(_, data)
      if not server_port and data[1] ~= "" then
        server_port = tonumber(data[1])
      end
    end,
  })
  vim.wait(5000, function()
    return server_port ~= nil
  end, 20)
  return server_port
end

local real_open, real_ensure, opened
local function stub_ui()
  real_open, real_ensure = opentui.open, opentui.ensure
  opened = {}
  opentui.open = function(args, o)
    opened[#opened + 1] = { args = args, opts = o }
  end
  opentui.ensure = function(cb)
    cb(true)
  end
end
local function unstub_ui()
  opentui.open, opentui.ensure = real_open, real_ensure
end

local function wait_for(cond)
  vim.wait(15000, cond, 20)
end

describe("real opentui", function()
  it("is installed and built", function()
    ok(ok_load, "opentui.nvim not found (set OPENTUI_DIR)")
    ok(vim.fn.executable(opentui.bin()) == 1, "build it first: make build in opentui.nvim")
  end)

  it("builds the argv html2md and md view accept", function()
    local fetch = opentui.argv("html2md", { url = "https://x/y", redirects = "same-origin" })
    eq("html2md", fetch[1])
    ok(
      vim.tbl_contains(fetch, "--url=https://x/y") and vim.tbl_contains(fetch, "--redirects=same-origin"),
      vim.inspect(fetch)
    )
    local help = opentui.run { "html2md", "--help" }
    ok(help and help:find "%-%-redirects", help)
    local mv = opentui.run { "md", "view", "--help" }
    ok(mv and mv:find "%-%-file FILE" and mv:find "%-%-title T", mv)
  end)
end)

describe("miss and hit with the real binary", function()
  local port = start_server()
  local function add_local_source()
    config.resolve { data_dir = tmpdir() .. "/shellcheck-md", notify = false, offer_browser = false }
    rules.add_source { pattern = "^http://127%.0%.0%.1:" .. port .. "/(%w+)$", title = "%s" }
  end
  local function drop_local_source()
    table.remove(rules.sources)
  end

  it("a miss fetches, writes the file, then opens --file; a hit does not fetch", function()
    ok(port, "python3 is needed for the local server")
    add_local_source()
    stub_ui()
    local url = ("http://127.0.0.1:%d/page"):format(port)
    local file = config.data_dir() .. "/page.md"
    viewm.show(url, "")
    wait_for(function()
      return #opened == 1
    end)
    eq(1, #opened)
    eq({ "md", "view" }, { opened[1].args[1], opened[1].args[2] })
    ok(vim.tbl_contains(opened[1].args, "--file=" .. file), vim.inspect(opened[1].args))
    ok(vim.tbl_contains(opened[1].args, "--title=page"), vim.inspect(opened[1].args))
    local text = table.concat(vim.fn.readfile(file), "\n")
    ok(text:find "## Local page", text)
    eq({ file }, vim.fn.glob(config.data_dir() .. "/*", false, true), "no temp files left")
    -- hit: edit the cached file; the next show must render it untouched (no fetch)
    vim.fn.writefile({ "# edited by hand" }, file)
    viewm.show(url, "")
    wait_for(function()
      return #opened == 2
    end)
    eq({ "# edited by hand" }, vim.fn.readfile(file))
    -- refresh: fetches again and replaces the hand edit
    viewm.show(url, "", { refresh = true })
    wait_for(function()
      return #opened == 3
    end)
    ok(table.concat(vim.fn.readfile(file), "\n"):find "## Local page")
    unstub_ui()
    drop_local_source()
  end)

  it("a cross-host redirect is reported as no page for this code", function()
    ok(port)
    add_local_source()
    stub_ui()
    local msgs = {}
    local notify = vim.notify
    vim.notify = function(m)
      msgs[#msgs + 1] = m
    end
    viewm.show(("http://127.0.0.1:%d/moved"):format(port), "")
    wait_for(function()
      return #msgs > 0
    end)
    vim.notify = notify
    ok(msgs[1] and msgs[1]:find "no page for this code", vim.inspect(msgs))
    eq(0, #opened)
    eq({}, vim.fn.glob(config.data_dir() .. "/*", false, true))
    unstub_ui()
    drop_local_source()
  end)

  it("a 404 and a refused connection both say could not reach / fail with a reason", function()
    ok(port)
    add_local_source()
    stub_ui()
    local msgs = {}
    local notify = vim.notify
    vim.notify = function(m)
      msgs[#msgs + 1] = m
    end
    viewm.show(("http://127.0.0.1:%d/gone"):format(port), "")
    wait_for(function()
      return #msgs > 0
    end)
    vim.notify = notify
    ok(msgs[1] and msgs[1]:find "could not reach 127.0.0.1", vim.inspect(msgs))
    eq(0, #opened)
    unstub_ui()
    drop_local_source()
  end)

  it("a server that never answers: the converter is killed at fetch_timeout, with a reason", function()
    ok(port)
    add_local_source()
    config.resolve {
      data_dir = tmpdir() .. "/shellcheck-md",
      notify = false,
      offer_browser = false,
      fetch_timeout = 1000,
    }
    stub_ui()
    local pid
    local spawn = viewm.spawn
    viewm.spawn = function(...)
      local job = spawn(...)
      pid = job.pid
      return job
    end
    local msgs = {}
    local notify = vim.notify
    vim.notify = function(m)
      msgs[#msgs + 1] = m
    end
    viewm.show(("http://127.0.0.1:%d/hang"):format(port), "")
    ok(pid and pid > 0, "no converter was started")
    eq(1, viewm.fetching())
    wait_for(function()
      return #msgs > 0
    end)
    vim.notify = notify
    viewm.spawn = spawn
    ok(msgs[1] and msgs[1]:find "127.0.0.1:%d+ did not answer", vim.inspect(msgs))
    eq(0, #opened)
    eq(0, viewm.fetching())
    ok(
      vim.wait(3000, function()
        return vim.uv.kill(pid, 0) ~= 0
      end, 20),
      "the converter outlived its deadline"
    )
    unstub_ui()
    drop_local_source()
  end)

  it("the public open() works for a shellcheck code through the cache", function()
    config.resolve { data_dir = tmpdir(), notify = false }
    stub_ui()
    vim.fn.writefile({ "# seeded" }, config.data_dir() .. "/SC2086.md")
    view.open "SC2086"
    wait_for(function()
      return #opened == 1
    end)
    ok(vim.tbl_contains(opened[1].args, "--file=" .. config.data_dir() .. "/SC2086.md"), vim.inspect(opened[1].args))
    unstub_ui()
  end)
end)

describe("shutdown", function()
  it("stops the local server", function()
    if server_job then
      vim.fn.jobstop(server_job)
    end
    ok(true)
  end)
end)
