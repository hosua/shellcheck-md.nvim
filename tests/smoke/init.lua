-- Real nvim for the tmux smoke: this plugin, opentui.nvim, popup.nvim, plenary; no user config.
local root = vim.env.SCMD_ROOT
vim.opt.runtimepath:prepend(root)
local found = dofile(root .. "/tests/deps.lua").setup(root)
assert(found["opentui.nvim"], "opentui.nvim not found")
vim.o.termguicolors = true
-- This branch still starts `md view` through opentui.open, which a current core marks deprecated
-- (the ui.app page is the nvim-opentui-rewrite branch). Its one-time notice would stop the smoke at a
-- hit-enter prompt, so only that notice is dropped here.
local deprecate = vim.deprecate
vim.deprecate = function(name, ...)
  if name == "opentui.open()" then
    return
  end
  return deprecate(name, ...)
end
vim.cmd "runtime plugin/shellcheck-md.lua"
vim.cmd "runtime plugin/opentui.lua"
require("opentui").setup { auto_build = false }
require("shellcheck-md").setup {}
local fallback_hit = false
vim.keymap.set(
  "n",
  "gx",
  require("shellcheck-md").gx(function()
    vim.g.scmd_fallback = true
  end)
)
