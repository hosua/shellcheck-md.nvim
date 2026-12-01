--- :ShellcheckMd <sub> [args] dispatcher and its completion.
local M = {}

--- `:ShellcheckMd SC2086` (or `2086`) shows the page; `:ShellcheckMd refresh SC2086` and
--- `:ShellcheckMd! SC2086` fetch it again first. With no code, the ShellCheck code under the
--- cursor is used.
--- @param fargs string[]
--- @param bang boolean
function M.dispatch(fargs, bang)
  local refresh = bang
  local args = vim.list_slice(fargs)
  if args[1] == "refresh" then
    refresh = true
    table.remove(args, 1)
  end
  local code = args[1]
  if not code then
    local word = vim.fn.expand "<cword>"
    code = require("shellcheck-md.rules").normalize_code(word) and word or nil
  end
  if not code then
    vim.notify(
      "shellcheck-md: usage :ShellcheckMd [refresh] SC2086 (or put the cursor on a code)",
      vim.log.levels.ERROR
    )
    return
  end
  require("shellcheck-md").open(code, { refresh = refresh })
end

--- Codes of the diagnostics in this buffer, as completion candidates.
--- @return string[]
function M.complete(arglead, cmdline, _)
  local words = vim.split(cmdline, "%s+")
  local refresh = words[2] == "refresh"
  if #words > (refresh and 3 or 2) then
    return {}
  end
  local seen, names = {}, {}
  if not refresh and #words == 2 then
    names[1] = "refresh"
  end
  for _, d in ipairs(vim.diagnostic.get(0)) do
    local c = require("shellcheck-md.rules").normalize_code(d.code)
    if c and not seen[c] then
      seen[c] = true
      names[#names + 1] = c
    end
  end
  table.sort(names, function(a, b)
    if (a == "refresh") ~= (b == "refresh") then
      return a == "refresh"
    end
    return a < b
  end)
  return vim.tbl_filter(function(n)
    return vim.startswith(n:upper(), arglead:upper())
  end, names)
end

return M
