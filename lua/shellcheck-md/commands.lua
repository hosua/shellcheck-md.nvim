--- :ShellcheckMd <sub> [args] dispatcher and its completion.
local M = {}

--- `:ShellcheckMd SC2086` (or `2086`) shows the page. `:ShellcheckMd` with no
--- argument uses the ShellCheck code under the cursor, if any.
--- @param fargs string[]
--- @param _ boolean
function M.dispatch(fargs, _)
  local code = fargs[1]
  if not code then
    local word = vim.fn.expand "<cword>"
    code = require("shellcheck-md.rules").normalize_code(word) and word or nil
  end
  if not code then
    vim.notify("shellcheck-md: usage :ShellcheckMd SC2086 (or put the cursor on a code)", vim.log.levels.ERROR)
    return
  end
  require("shellcheck-md").open(code)
end

--- Codes of the diagnostics in this buffer, as completion candidates.
--- @return string[]
function M.complete(arglead, cmdline, _)
  if #vim.split(cmdline, "%s+") > 2 then
    return {}
  end
  local seen, names = {}, {}
  for _, d in ipairs(vim.diagnostic.get(0)) do
    local c = require("shellcheck-md.rules").normalize_code(d.code)
    if c and not seen[c] then
      seen[c] = true
      names[#names + 1] = c
    end
  end
  table.sort(names)
  return vim.tbl_filter(function(n)
    return vim.startswith(n:upper(), arglead:upper())
  end, names)
end

return M
