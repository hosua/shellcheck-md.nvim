-- Rule resolution, ported from the config's gx.lua: same tables, same priorities.
local rules = require "shellcheck-md.rules"

local function diag(code, source, href)
  return {
    code = code,
    source = source,
    user_data = href and { lsp = { codeDescription = { href = href } } } or nil,
  }
end

describe("diagnostic_url", function()
  it("maps SC codes to the wiki", function()
    eq("https://www.shellcheck.net/wiki/SC2145", rules.diagnostic_url(diag("SC2145", "bashls"), "sh"))
  end)

  it("maps the bare number only for source shellcheck, case-insensitively", function()
    eq("https://www.shellcheck.net/wiki/SC2086", rules.diagnostic_url(diag(2086, "ShellCheck"), "sh"))
    eq(nil, rules.diagnostic_url(diag("2086", "ruff"), "sh"))
    eq(nil, rules.diagnostic_url(diag "2086", "sh"))
  end)

  it("anchors the pattern", function()
    eq(nil, rules.diagnostic_url(diag("XSC2145", "x"), "sh"))
    eq(nil, rules.diagnostic_url(diag("SC2145x", "x"), "sh"))
  end)

  it("falls back to the server's codeDescription.href", function()
    eq("https://docs.example/E1", rules.diagnostic_url(diag("E1", "ruff", "https://docs.example/E1"), "py"))
  end)

  it("lets a rule beat the href", function()
    eq(
      "https://www.shellcheck.net/wiki/SC1000",
      rules.diagnostic_url(diag("SC1000", "bashls", "https://elsewhere/SC1000"), "sh")
    )
  end)

  it("returns nil with no code and no href", function()
    eq(nil, rules.diagnostic_url({}, "sh"))
  end)

  it("honours ft on added rules", function()
    local n = #rules.diagnostic_rules
    rules.add_diagnostic_rule { pattern = "^(W%d+)$", ft = "lua", url = "https://luacheck/%s" }
    eq("https://luacheck/W123", rules.diagnostic_url(diag "W123", "lua"))
    eq(nil, rules.diagnostic_url(diag "W123", "sh"))
    table.remove(rules.diagnostic_rules, n + 1)
  end)

  it("accepts function urls and skips a nil result", function()
    local n = #rules.diagnostic_rules
    rules.add_diagnostic_rule {
      pattern = "^(Z)(%d)$",
      url = function(a, b)
        return b == "1" and (a .. b) or nil
      end,
    }
    eq("Z1", rules.diagnostic_url(diag "Z1", "sh"))
    eq(nil, rules.diagnostic_url(diag "Z2", "sh"))
    table.remove(rules.diagnostic_rules, n + 1)
  end)
end)

describe("word_url", function()
  local line = "# shellcheck disable=SC2086,SC2046"
  it("matches when the cursor is inside the word", function()
    eq("https://www.shellcheck.net/wiki/SC2086", rules.word_url(line, 24, "sh"))
    eq("https://www.shellcheck.net/wiki/SC2046", rules.word_url(line, 31, "sh"))
  end)
  it("does not match outside a word", function()
    eq(nil, rules.word_url(line, 2, "sh"))
    eq(nil, rules.word_url(line, 27, "sh")) -- the comma
  end)
  it("needs exactly four digits and a word start", function()
    eq(nil, rules.word_url("SC20861", 1, "sh"))
    eq(nil, rules.word_url("XSC2086", 2, "sh"))
    eq(nil, rules.word_url("SC208", 1, "sh"))
  end)
  it("matches at the start and end of the line", function()
    eq("https://www.shellcheck.net/wiki/SC2086", rules.word_url("SC2086", 0, "sh"))
    eq("https://www.shellcheck.net/wiki/SC2086", rules.word_url("SC2086", 5, "sh"))
  end)
  it("uses the whole match when a rule has no captures", function()
    local n = #rules.word_rules
    rules.add_word_rule { pattern = "TODO%-%d+", url = "https://t/%s" }
    eq("https://t/TODO-12", rules.word_url("see TODO-12 here", 5, "sh"))
    table.remove(rules.word_rules, n + 1)
  end)
end)

describe("codes", function()
  it("normalises", function()
    eq("SC2086", rules.normalize_code "sc2086")
    eq("SC2086", rules.normalize_code " 2086 ")
    eq("SC2086", rules.normalize_code(2086))
    eq(nil, rules.normalize_code "foo")
    eq(nil, rules.normalize_code "SC")
    eq(nil, rules.normalize_code(nil))
  end)
  it("builds the url", function()
    eq("https://www.shellcheck.net/wiki/SC2086", rules.url_for_code "2086")
    eq(nil, rules.url_for_code "nope")
  end)
end)

describe("sources", function()
  it("claims shellcheck wiki pages with the code as title", function()
    local s, title, name = rules.source_for "https://www.shellcheck.net/wiki/SC2086"
    ok(s)
    eq("SC2086", title)
    eq("SC2086", name)
  end)
  it("leaves other urls to the browser", function()
    eq(nil, rules.source_for "https://example.com/SC2086")
    eq(nil, rules.source_for "https://www.shellcheck.net/wiki/SC2086/extra")
  end)
  it("takes added sources", function()
    local n = #rules.sources
    rules.add_source {
      pattern = "^https://devdocs%.io/(%w+)/",
      title = function(n2)
        return "devdocs " .. n2
      end,
    }
    local _, title = rules.source_for "https://devdocs.io/lua/foo"
    eq("devdocs lua", title)
    table.remove(rules.sources, n + 1)
  end)
end)
