-- Against the real opentui.nvim and its built binary: the argv this plugin builds is
-- what `md view` accepts, and an unreachable-network page fails the way view.lua expects.
-- Needs opentui.nvim on the runtimepath and `make build` done there; says so otherwise.
local ok_load, opentui = pcall(require, "opentui")
local config = require "shellcheck-md.config"
local view = require "shellcheck-md.view"

describe("real opentui", function()
  it("is installed and built", function()
    ok(ok_load, "opentui.nvim not found (set OPENTUI_DIR)")
    ok(vim.fn.executable(opentui.bin()) == 1, "build it first: make build in opentui.nvim")
  end)

  it("builds an argv md view accepts (--help parses the same flags)", function()
    local dir = tmpdir()
    config.resolve { cache = dir }
    local args = opentui.argv("md view", {
      url = "https://www.shellcheck.net/wiki/SC2086",
      title = "SC2086",
      cache = config.cache_dir(),
    })
    eq("md", args[1])
    eq("view", args[2])
    ok(vim.tbl_contains(args, "--url=https://www.shellcheck.net/wiki/SC2086"), vim.inspect(args))
    ok(vim.tbl_contains(args, "--cache=" .. dir), vim.inspect(args))
    local out = opentui.run { "md", "view", "--help" }
    ok(out and out:find "%-%-cache DIR" and out:find "%-%-title T", out)
  end)
end)

describe("curl check", function()
  it("reports an unreachable host as no network", function()
    config.resolve { cache = tmpdir(), check_timeout = 3 }
    local done, got_ok, got_why
    view.check("https://shellcheck-md.invalid/wiki/SC2086", function(o, why)
      done, got_ok, got_why = true, o, why
    end)
    vim.wait(8000, function()
      return done
    end, 50)
    ok(done, "check never called back")
    eq(false, got_ok)
    ok(got_why:find "no network", got_why)
  end)
end)
