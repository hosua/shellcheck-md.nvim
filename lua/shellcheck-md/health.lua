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
  if vim.fn.executable "curl" == 1 then
    h.ok "curl found (checks that a code exists before rendering)"
  else
    h.warn("curl is not on PATH", { "unknown codes will be rendered as whatever the site redirects to" })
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
  h.info "details: :checkhealth opentui"

  h.start "shellcheck-md: cache"
  h.info("cache dir " .. vim.fn.fnamemodify(require("shellcheck-md.config").cache_dir(), ":~"))
end

return M
