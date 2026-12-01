--- The gx handler: project rules on top of Neovim's own gx.
---
--- What wins, in order: a diagnostic under the cursor, a word rule match
--- under the cursor, a real URL or file path under the cursor (Neovim's gx),
--- a diagnostic anywhere on the line (shellcheck often marks just `$@`), and
--- finally Neovim's gx on whatever is there.
local rules = require "shellcheck-md.rules"

local M = {}

--- @param diag vim.Diagnostic
--- @param row integer 0-based
--- @param col integer 0-based
function M.covers(diag, row, col)
  local end_lnum = diag.end_lnum or diag.lnum
  local end_col = diag.end_col or diag.col
  if row < diag.lnum or row > end_lnum then
    return false
  end
  if row == diag.lnum and col < diag.col then
    return false
  end
  -- end_col is exclusive, but a zero-width diagnostic still covers its column.
  return row ~= end_lnum or col < math.max(end_col, diag.col + 1)
end

--- Diagnostics with a URL on the cursor line, the ones covering the cursor
--- first, then most severe first.
--- @return { label: string, url: string, covers: boolean, severity: integer }[]
function M.line_diagnostics(row, col)
  local found = {}
  for _, diag in ipairs(vim.diagnostic.get(0, { lnum = row })) do
    local url = rules.diagnostic_url(diag)
    if url then
      found[#found + 1] = {
        label = diag.code and tostring(diag.code) or "",
        url = url,
        covers = M.covers(diag, row, col),
        severity = diag.severity,
      }
    end
  end
  table.sort(found, function(a, b)
    if a.covers ~= b.covers then
      return a.covers
    end
    return a.severity < b.severity
  end)
  return found
end

--- True when Neovim's gx would open a URL or an existing path here.
function M.cursor_on_link()
  local cfile = vim._with({ go = { isfname = vim.o.isfname .. ",@-@" } }, function()
    return vim.fn.expand "<cfile>"
  end)
  if cfile:match "^%a[%w+.-]*://" then
    return true
  end
  return cfile ~= "" and vim.uv.fs_stat(vim.fn.expand(cfile)) ~= nil
end

--- Build the gx handler. `fallback` is the gx mapping that was there before
--- (Neovim's default).
--- @param fallback fun()
--- @return fun()
function M.handler(fallback)
  local view = require "shellcheck-md.view"
  return function()
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    row = row - 1
    local diags = M.line_diagnostics(row, col)
    if diags[1] and diags[1].covers then
      return view.show(diags[1].url, diags[1].label)
    end
    local word = rules.word_url(vim.api.nvim_get_current_line(), col)
    if word then
      return view.show(word, "")
    end
    if diags[1] and not M.cursor_on_link() then
      return view.show(diags[1].url, diags[1].label)
    end
    fallback()
  end
end

return M
