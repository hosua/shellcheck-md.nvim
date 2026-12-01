--- Pure rule tables: which text means which documentation URL, and which URLs
--- are rendered inside Neovim instead of opened in a browser.
---
--- Three kinds of rule, all plain tables you can extend:
---   * diagnostic rules match a diagnostic's code (SC2145 -> wiki URL)
---   * word rules match text on the cursor line (SC2086 in a disable comment)
---   * sources say which URLs are rendered in Neovim (a Lua pattern on the URL)
---
--- No window, no job and no config is touched here, so every function is
--- testable headless.
local M = {}

---@class ShellcheckMdRule
---@field pattern string Lua pattern. Its captures (or the whole match when it has none) fill the url.
---@field url string|fun(...: string): string|nil A format string with one %s per capture, or a function taking the captures.
---@field source? string Diagnostic rules only: diag.source must equal this, compared lowercase.
---@field ft? string|string[] Only in buffers of these filetypes.

---@class ShellcheckMdSource
---@field pattern string Lua pattern on the URL; a match means "render in Neovim".
---@field title? string|fun(...: string): string Format string (one %s per capture) or function giving the window title.
---@field known? boolean When true the url is checked for existence (HTTP 200, no redirect) before it is rendered.

--- Matched against the diagnostic code, so anchor the pattern (^...$).
--- These run before the server's own codeDescription.href, so a rule here
--- can replace a link you do not like. Diagnostics without a rule use the
--- href when the server sends one (bashls, ruff, eslint do).
---@type ShellcheckMdRule[]
M.diagnostic_rules = {
  { pattern = "^(SC%d+)$", url = "https://www.shellcheck.net/wiki/%s" },
  -- shellcheck itself, via nvim-lint, reports the bare number.
  { pattern = "^(%d+)$", source = "shellcheck", url = "https://www.shellcheck.net/wiki/SC%s" },
}

--- Searched for along the cursor line; a match counts when the cursor is
--- inside it. Use %f frontiers rather than ^...$ to keep a match from
--- starting mid word.
---@type ShellcheckMdRule[]
M.word_rules = {
  { pattern = "%f[%w](SC%d%d%d%d)%f[%W]", url = "https://www.shellcheck.net/wiki/%s" },
}

--- URLs rendered inside Neovim. Anything else opens with vim.ui.open.
---@type ShellcheckMdSource[]
M.sources = {
  { pattern = "^https://www%.shellcheck%.net/wiki/(SC%d+)$", title = "%s", known = true },
}

---@param rule ShellcheckMdRule
function M.add_diagnostic_rule(rule)
  table.insert(M.diagnostic_rules, rule)
end

---@param rule ShellcheckMdRule
function M.add_word_rule(rule)
  table.insert(M.word_rules, rule)
end

---@param source ShellcheckMdSource
function M.add_source(source)
  table.insert(M.sources, source)
end

---@param rule ShellcheckMdRule
---@param ft string
local function ft_ok(rule, ft)
  if not rule.ft then
    return true
  end
  local fts = type(rule.ft) == "table" and rule.ft or { rule.ft }
  return vim.tbl_contains(fts, ft)
end

---@param rule ShellcheckMdRule
---@param captures string[]
---@return string|nil
local function build_url(rule, captures)
  if type(rule.url) == "function" then
    return rule.url(unpack(captures))
  end
  local ok, url = pcall(string.format, rule.url, unpack(captures))
  if not ok then
    vim.notify(("shellcheck-md rule %q: %s"):format(rule.pattern, url), vim.log.levels.WARN)
    return nil
  end
  return url
end

--- @param diag vim.Diagnostic
--- @param ft? string
--- @return string|nil
function M.diagnostic_url(diag, ft)
  ft = ft or vim.bo.filetype
  local code = diag.code and tostring(diag.code) or ""
  local source = (diag.source or ""):lower()
  for _, rule in ipairs(M.diagnostic_rules) do
    if ft_ok(rule, ft) and (not rule.source or rule.source:lower() == source) then
      local captures = { code:match(rule.pattern) }
      local url = #captures > 0 and build_url(rule, captures)
      if url then
        return url
      end
    end
  end
  local lsp = diag.user_data and diag.user_data.lsp
  local href = lsp and lsp.codeDescription and lsp.codeDescription.href
  if type(href) == "string" and href ~= "" then
    return href
  end
  return nil
end

--- URL from the first word rule whose match covers `col` (0-based) in `line`.
--- @param line string
--- @param col integer
--- @param ft? string
--- @return string|nil
function M.word_url(line, col, ft)
  ft = ft or vim.bo.filetype
  for _, rule in ipairs(M.word_rules) do
    if ft_ok(rule, ft) then
      local init = 1
      while init <= #line do
        local found = { line:find(rule.pattern, init) }
        local first, last = found[1], found[2]
        if not first then
          break
        end
        if col + 1 >= first and col + 1 <= last then
          local captures = #found > 2 and { unpack(found, 3) } or { line:sub(first, last) }
          local url = build_url(rule, captures)
          if url then
            return url
          end
        end
        init = math.max(last, first) + 1
      end
    end
  end
  return nil
end

--- The render-in-Neovim source for a URL, with its title.
--- @param url string
--- @return ShellcheckMdSource|nil source, string|nil title
function M.source_for(url)
  for _, source in ipairs(M.sources) do
    local captures = { url:match(source.pattern) }
    if #captures > 0 then
      local title = source.title
      if type(title) == "function" then
        title = title(unpack(captures))
      elseif type(title) == "string" then
        local ok, t = pcall(string.format, title, unpack(captures))
        title = ok and t or url
      else
        title = url
      end
      return source, title
    end
  end
  return nil
end

--- Normalise user input (`SC2086`, `sc2086`, `2086`) to `SC2086`, or nil.
--- @param code string|number|nil
--- @return string|nil
function M.normalize_code(code)
  if code == nil then
    return nil
  end
  local s = vim.trim(tostring(code)):upper()
  if s:match "^%d+$" then
    s = "SC" .. s
  end
  return s:match "^SC%d+$" and s or nil
end

--- URL for a ShellCheck code, through the diagnostic rules.
--- @param code string|number|nil
--- @return string|nil
function M.url_for_code(code)
  local norm = M.normalize_code(code)
  if not norm then
    return nil
  end
  return M.diagnostic_url({ code = norm, source = "shellcheck" }, vim.bo.filetype)
end

return M
