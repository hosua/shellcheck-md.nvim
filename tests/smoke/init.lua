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
-- SCMD_BIN points opentui at another binary (a missing one, to see the browser fallback);
-- SCMD_OPENED records what vim.ui.open was asked for instead of launching a browser.
require("opentui").setup { auto_build = false, bin = (vim.env.SCMD_BIN or "") ~= "" and vim.env.SCMD_BIN or nil }
if (vim.env.SCMD_OPENED or "") ~= "" then
  vim.ui.open = function(url)
    vim.fn.writefile({ url }, vim.env.SCMD_OPENED, "a")
    return { wait = function() end }, nil
  end
end
require("shellcheck-md").setup {}
local fallback_hit = false
vim.keymap.set(
  "n",
  "gx",
  require("shellcheck-md").gx(function()
    vim.g.scmd_fallback = true
  end)
)
