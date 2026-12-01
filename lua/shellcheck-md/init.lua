--- shellcheck-md: gx for documentation. ShellCheck codes (SC2086, or the bare
--- number shellcheck reports) open the wiki page rendered inside Neovim through
--- opentui.nvim; other URLs open in the browser; anything unmatched falls
--- back to the gx that was there before.
---
--- setup() is optional: every entry point resolves the config on first use,
--- so the plugin works with `opts = {}` or with no setup call at all.
---
---   local default_gx = vim.fn.maparg("gx", "n", false, true).callback
---   vim.keymap.set("n", "gx", require("shellcheck-md").gx(default_gx))
local M = {}

local rules = require "shellcheck-md.rules"

M.diagnostic_rules = rules.diagnostic_rules
M.word_rules = rules.word_rules
M.sources = rules.sources
M.add_diagnostic_rule = rules.add_diagnostic_rule
M.add_word_rule = rules.add_word_rule
M.add_source = rules.add_source
M.diagnostic_url = rules.diagnostic_url
M.word_url = rules.word_url

--- Neovim's own gx, used when nothing else claims the cursor.
local function builtin_gx()
  for _, url in ipairs(require("vim.ui")._get_urls()) do
    vim.ui.open(url)
  end
end

--- @param opts table|nil user overrides, merged over config.defaults
function M.setup(opts)
  local cfg = require("shellcheck-md.config").resolve(opts)
  if cfg.map_gx then
    local previous = vim.fn.maparg("gx", "n", false, true).callback or builtin_gx
    vim.keymap.set("n", "gx", M.gx(previous), { desc = "Open docs for diagnostic/rule match, else URI under cursor" })
  end
end

--- Build the gx handler. `fallback` is the gx mapping that was there before
--- (Neovim's default).
--- @param fallback fun()
--- @return fun()
function M.gx(fallback)
  return require("shellcheck-md.gx").handler(fallback or builtin_gx)
end

--- Show the page for a ShellCheck code (`SC2086`, `sc2086` or `2086`).
--- `opts.refresh` fetches the page again instead of using the cache.
--- @param code string|number
--- @param opts? { refresh: boolean|nil }
function M.open(code, opts)
  local norm = rules.normalize_code(code)
  if not norm then
    vim.notify(
      ("shellcheck-md: %q is not a ShellCheck code (expected SC1234 or 1234)"):format(tostring(code)),
      vim.log.levels.ERROR
    )
    return
  end
  local url = rules.url_for_code(norm)
  if not url then
    vim.notify("shellcheck-md: no rule turns " .. norm .. " into a URL", vim.log.levels.ERROR)
    return
  end
  require("shellcheck-md.view").show(url, norm, opts)
end

return M
