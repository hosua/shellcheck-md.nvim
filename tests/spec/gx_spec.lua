-- The gx handler's priority order, with view.show stubbed.
local gx = require "shellcheck-md.gx"
local view = require "shellcheck-md.view"

local ns = vim.api.nvim_create_namespace "scmd_test"

local function setup_buf(lines)
  vim.cmd "enew!"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.diagnostic.reset(ns)
end

local function run(row, col, fallback)
  local shown, fell = {}, false
  local orig = view.show
  view.show = function(url, label)
    shown[#shown + 1] = { url, label }
  end
  vim.api.nvim_win_set_cursor(0, { row, col })
  gx.handler(fallback or function()
    fell = true
  end)()
  view.show = orig
  return shown, fell
end

local function diag(col, end_col, code, sev, source)
  return {
    lnum = 0,
    col = col,
    end_col = end_col,
    code = code,
    severity = sev or 1,
    source = source or "bashls",
    message = "m",
  }
end

describe("gx handler", function()
  it("diagnostic under the cursor wins over a word rule", function()
    setup_buf { "echo $1 # SC1000" }
    vim.diagnostic.set(ns, 0, { diag(5, 7, "SC2086") })
    local shown = run(1, 6)
    eq({ { "https://www.shellcheck.net/wiki/SC2086", "SC2086" } }, shown)
  end)

  it("word rule wins over a diagnostic elsewhere on the line", function()
    setup_buf { "echo $1 # SC1000" }
    vim.diagnostic.set(ns, 0, { diag(5, 7, "SC2086") })
    local shown = run(1, 13)
    eq({ { "https://www.shellcheck.net/wiki/SC1000", "" } }, shown)
  end)

  it("a link under the cursor beats a diagnostic elsewhere on the line", function()
    setup_buf { "echo https://example.com $1" }
    vim.diagnostic.set(ns, 0, { diag(25, 27, "SC2086") })
    local shown, fell = run(1, 10)
    eq({}, shown)
    ok(fell)
  end)

  it("a diagnostic elsewhere on the line is used when nothing else is under the cursor", function()
    setup_buf { "echo $1 and more" }
    vim.diagnostic.set(ns, 0, { diag(5, 7, "SC2086") })
    local shown = run(1, 12)
    eq({ { "https://www.shellcheck.net/wiki/SC2086", "SC2086" } }, shown)
  end)

  it("the covering diagnostic is chosen, then the most severe", function()
    setup_buf { "echo $1 $2" }
    vim.diagnostic.set(ns, 0, { diag(5, 7, "SC2086", 2), diag(8, 10, "SC2046", 1) })
    eq("SC2086", run(1, 6)[1][2])
    eq("SC2046", run(1, 9)[1][2])
    eq("SC2046", run(1, 0)[1][2]) -- neither covers: most severe
  end)

  it("a zero-width diagnostic covers its column", function()
    setup_buf { "echo $1" }
    vim.diagnostic.set(ns, 0, { diag(5, 5, "SC2086") })
    eq("SC2086", run(1, 5)[1][2])
  end)

  it("falls back when nothing matches", function()
    setup_buf { "plain text" }
    local shown, fell = run(1, 2)
    eq({}, shown)
    ok(fell)
  end)

  it("bare shellcheck number from nvim-lint resolves", function()
    setup_buf { "echo $1" }
    vim.diagnostic.set(ns, 0, { diag(5, 7, 2086, 1, "shellcheck") })
    eq("https://www.shellcheck.net/wiki/SC2086", run(1, 6)[1][1])
  end)
end)
