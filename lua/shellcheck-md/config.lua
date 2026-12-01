--- Config: defaults, validation, and the resolved table the rest of the
--- plugin reads. The defaults table below IS the README's config section;
--- keep the two identical.
local M = {}

--- @class ShellcheckMdConfig
M.defaults = {
  notify = true,
  -- Map gx in normal mode (keeps the previous gx as the fallback).
  map_gx = false,
  -- Where opentui's `md view --url` caches rendered pages. nil = <stdpath cache>/shellcheck-md.
  cache = nil,
  -- Before rendering a page that is not cached, ask the site with curl whether the code exists
  -- (shellcheck.net redirects unknown codes to GitHub). Off = always try to render.
  check_code = true,
  -- Seconds curl waits for that check.
  check_timeout = 8,
  -- After a failure, offer to open the page in the browser instead.
  offer_browser = true,
  -- Size of the float, as a share of the editor (<= 1) or in cells. nil = opentui's default.
  float = { width = nil, height = nil },
  -- Extra flags for `opentui-nvim md view` (see opentui.argv), e.g. { select = { "main" } }.
  view_flags = {},
}

local resolved

--- Collect "a.b.c" paths present in `user` but absent from `defaults`, so a
--- typo in the user's opts is reported instead of silently ignored.
local function unknown_keys(user, defaults, prefix, out)
  for k, v in pairs(user) do
    local path = prefix .. tostring(k)
    if k == "view_flags" or k == "float" then
      -- free-form tables
    elseif defaults[k] == nil and not (k == "cache") then
      out[#out + 1] = path
    elseif type(v) == "table" and type(defaults[k]) == "table" and not vim.islist(defaults[k]) then
      unknown_keys(v, defaults[k], path .. ".", out)
    end
  end
  return out
end

--- @param opts table|nil
--- @return ShellcheckMdConfig cfg, string[] unknown
function M.resolve(opts)
  opts = opts or {}
  local unknown = unknown_keys(opts, M.defaults, "", {})
  resolved = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)
  if #unknown > 0 then
    vim.notify("shellcheck-md: unknown config key(s): " .. table.concat(unknown, ", "), vim.log.levels.WARN)
  end
  return resolved, unknown
end

--- @return ShellcheckMdConfig
function M.get()
  return resolved or M.resolve()
end

--- Cache directory for rendered pages.
--- @return string
function M.cache_dir()
  return M.get().cache or (vim.fn.stdpath "cache" .. "/shellcheck-md")
end

return M
