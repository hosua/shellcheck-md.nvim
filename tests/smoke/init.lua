-- Real nvim for the tmux smoke: this plugin, opentui.nvim, popup.nvim, plenary; no user config.
local root = vim.env.SCMD_ROOT
vim.opt.runtimepath:prepend(root)
local found = dofile(root .. "/tests/deps.lua").setup(root)
assert(found["opentui.nvim"], "opentui.nvim not found")
vim.o.termguicolors = true
vim.cmd "runtime plugin/shellcheck-md.lua"
vim.cmd "runtime plugin/opentui.lua"
require("opentui").setup { auto_build = false }
require("shellcheck-md").setup { cache = vim.env.SCMD_CACHE }
local fallback_hit = false
vim.keymap.set(
  "n",
  "gx",
  require("shellcheck-md").gx(function()
    vim.g.scmd_fallback = true
  end)
)
