--- Frames of the page app (opentui/page.tsx) on fixed markdown fixtures: headings, lists and
--- links, code, a table, long lines. The binary runs the app standalone, so the page is the `md`
--- arg and the handlers reject. Skipped when the binary is not built.
local frames = require "frames_lib"
if not frames.core() then
  io.stdout:write "skip page frames: opentui-nvim is not built (make build in opentui.nvim)\n"
  return
end
local view = require "shellcheck-md.view"

local fixtures = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h") .. "/fixtures/pages/"

local function page(name)
  return {
    md = table.concat(vim.fn.readfile(fixtures .. name .. ".md"), "\n"),
    title = name,
    url = "https://x/" .. name,
  }
end

local function check(name, steps, size, theme)
  frames.check_app(view.ENTRY, page(name), steps, size or "80x24", theme)
end

describe("page frames", function()
  it("headings", function()
    check("headings", { { wait = "idle" }, { frame = "page-headings" } })
  end)

  it("lists, a quote and links: Tab picks a link and names its target", function()
    check("lists", { { wait = "idle" }, { frame = "page-lists" }, { key = "tab" }, { frame = "page-lists-link" } })
  end)

  it("code blocks", function()
    check("code", { { wait = "idle" }, { frame = "page-code" } })
  end)

  it("a table stays aligned", function()
    check("table", { { wait = "idle" }, { frame = "page-table" } })
  end)

  it("long lines wrap; a narrow window still reads", function()
    check("long", { { wait = "idle" }, { frame = "page-long" } }, "46x14")
  end)

  it("the real wiki page, scrolled", function()
    frames.check_app(view.ENTRY, {
      md = table.concat(vim.fn.readfile(fixtures .. "../SC2086.md"), "\n"),
      title = "SC2086",
      url = "https://www.shellcheck.net/wiki/SC2086",
    }, { { wait = "idle" }, { frame = "page-sc2086" }, { key = "G" }, { frame = "page-sc2086-end" } }, "100x24")
  end)

  it("rule 07: the legend lists every key that does something, and only those", function()
    check("lists", { { wait = "idle" }, { key = "tab" }, { frame = "page-legend" } }, "205x14")
    local frame = vim.fn.readfile(frames.golden .. "/page-legend.txt")
    local legend = frame[#frame]
    for _, item in ipairs { "j k move", "⇥/⇧⇥ link", "⏎ follow", "o browser", "q/Esc quit" } do
      ok(legend:find(item, 1, true), ("legend lacks %q: %s"):format(item, legend))
    end
  end)
end)
