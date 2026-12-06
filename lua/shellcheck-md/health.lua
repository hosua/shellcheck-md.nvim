--- :checkhealth shellcheck-md
local M = {}

function M.check()
  local h = vim.health
  h.start "shellcheck-md"
  if vim.fn.has "nvim-0.11" == 1 then
    h.ok("Neovim " .. tostring(vim.version()))
  else
    h.error "Neovim >= 0.11 is required"
  end
  -- Which copy is loaded matters when a dev checkout and a lazy clone coexist.
  local src = debug.getinfo(require("shellcheck-md").setup, "S").source:gsub("^@", "")
  h.info("loaded from " .. vim.fn.fnamemodify(src, ":~"))

  if pcall(require, "plenary.job") then
    h.ok "plenary.nvim found"
  else
    h.error("plenary.nvim is missing", { "add it to the plugin's lazy `dependencies`" })
  end

  h.start "shellcheck-md: opentui.nvim"
  local ok, opentui = pcall(require, "opentui")
  if not ok then
    return h.error("opentui.nvim is missing", {
      'add { "hosua/opentui.nvim", dev = true } to the lazy `dependencies`',
      "without it, ShellCheck pages open in the browser after you confirm",
    })
  end
  h.ok "opentui.nvim found"
  -- The binary, bun and bundled modules are opentui's to check.
  local bin = opentui.bin()
  if vim.fn.executable(bin) == 1 then
    h.ok("binary " .. vim.fn.fnamemodify(bin, ":~"))
  else
    h.error("binary missing: " .. bin, { "run :OpenTUI build, then :checkhealth opentui" })
  end
  local has_ui, ui = pcall(require, "opentui.ui")
  if has_ui and ui.features and ui.features.app_mdview then
    h.ok "opentui.nvim can show pages (ui.app on MdView)"
  else
    h.error("opentui.nvim has no app_mdview", { "update opentui.nvim; until then gx opens the browser" })
  end
  h.info "details: :checkhealth opentui"

  h.start "shellcheck-md: cache"
  local dir = require("shellcheck-md.config").data_dir()
  local n = require("shellcheck-md.view").count_cached()
  h.info(("cache dir %s: %d page%s cached"):format(vim.fn.fnamemodify(dir, ":~"), n, n == 1 and "" or "s"))
  local probe = vim.fn.isdirectory(dir) == 1 and dir or vim.fn.fnamemodify(dir, ":h")
  if vim.fn.isdirectory(probe) == 1 and vim.fn.filewritable(probe) ~= 2 then
    h.error(probe .. " is not writable", { "set data_dir to a writable directory" })
  end
end

return M
