# shellcheck-md.nvim

`gx` for documentation. On a ShellCheck code (`SC2086`, or the bare number shellcheck reports) it renders the wiki page **inside Neovim**, in a vim-like markdown viewer, instead of opening a browser. Everything else behaves like before: other URLs open with `vim.ui.open`, unmatched text falls back to the `gx` you had.

It replaces the config's `lua/configs/gx.lua`. The fetching, HTML to markdown conversion and the viewer are the compiled binary of [opentui.nvim](https://github.com/hosua/opentui.nvim); this plugin is the rules and the glue.

## Install

Private repo: lazy.nvim loads the local checkout, and only clones from GitHub (which needs `gh auth setup-git`) when the checkout is missing. Needs Neovim >= 0.11, `curl`, and a built opentui.nvim (needs `bun`).

```lua
-- lua/plugins/shellcheck-md.lua
return {
  {
    "hosua/shellcheck-md.nvim",
    dev = true,
    cmd = { "ShellcheckMd" },
    keys = { { "gx", desc = "Open docs for diagnostic/rule match, else URI under cursor" } },
    dependencies = {
      { "hosua/opentui.nvim", dev = true },
      { "hosua/popup.nvim", dev = true },
      "nvim-lua/plenary.nvim",
    },
    opts = {},
  },
}
```

The plugin does not touch `gx` unless you ask (`map_gx = true`). Otherwise wire it yourself, keeping the previous mapping as the fallback:

```lua
local default_gx = vim.fn.maparg("gx", "n", false, true).callback
  or function() for _, u in ipairs(require("vim.ui")._get_urls()) do vim.ui.open(u) end end
vim.keymap.set("n", "gx", require("shellcheck-md").gx(default_gx), { desc = "Open docs for diagnostic/rule match, else URI under cursor" })
```

## What gx does, in order

- A diagnostic under the cursor with a doc URL.
- A word rule match under the cursor (`SC2086` in `# shellcheck disable=SC2086`).
- A real URL or existing path under the cursor (Neovim's own `gx`).
- A diagnostic anywhere on the line (shellcheck often marks just `$@`).
- Neovim's `gx` on whatever is there.

A ShellCheck wiki URL is rendered in a float (title centered, key legend in the bottom border, `q` closes). Any other URL opens in the browser.

## Commands

| Command | What it does |
|---|---|
| `:ShellcheckMd {code}` | Show the wiki page for `SC2086`, `sc2086` or `2086`. Completes the codes of this buffer's diagnostics. |
| `:ShellcheckMd` | The same, for the ShellCheck code under the cursor. |

## Lua API

```lua
local scmd = require "shellcheck-md"
scmd.setup(opts)               -- optional
scmd.gx(fallback)              -- the gx handler
scmd.open("SC2086")            -- also "sc2086", 2086
scmd.add_diagnostic_rule { pattern = "^(E%d+)$", source = "ruff", url = "https://docs.astral.sh/ruff/rules/%s" }
scmd.add_word_rule { pattern = "%f[%w](SC%d%d%d%d)%f[%W]", url = "https://www.shellcheck.net/wiki/%s" }
scmd.add_source { pattern = "^https://example%.org/docs/(%w+)$", title = "%s" }  -- render this URL in nvim
```

- Rules turn text into a URL: `pattern` (captures fill `url`), `url` (format string or function), optional `source` (diagnostics only) and `ft`.
- A *source* says a URL is rendered in Neovim; `known = true` checks with `curl` that the page exists first. Add more sources (devdocs later) without touching the handler.

## Failure paths

Each one says why, then offers "Open in browser" (turn off with `offer_browser = false`).

- opentui.nvim is not installed.
- The binary is missing (checked with opentui's `ensure` before opening) or the viewer exits non-zero (no network, or a redirect to another host: opentui refuses those by default).
- `curl` cannot reach the site: "no network".
- The code does not exist: shellcheck.net redirects it to GitHub, which the viewer would render happily, so unknown codes are caught with a `curl` status check before rendering. A cached page skips the check, so pages you have read work offline.

## Configuration

Every option, with its default:

```lua
require("shellcheck-md").setup {
  notify = true,
  -- Map gx in normal mode (keeps the previous gx as the fallback).
  map_gx = false,
  -- Where opentui's `md view --url` caches rendered pages. nil = <stdpath cache>/shellcheck-md.
  cache = nil,
  -- Ask the site with curl whether the code exists before rendering an uncached page.
  check_code = true,
  -- Seconds curl waits for that check.
  check_timeout = 8,
  -- After a failure, offer to open the page in the browser instead.
  offer_browser = true,
  -- Size of the float, as a share of the editor (<= 1) or in cells. nil = opentui's default.
  float = { width = nil, height = nil },
  -- Extra flags for `opentui-nvim md view`, e.g. { select = { "main" } }.
  view_flags = {},
}
```

## Health

`:checkhealth shellcheck-md` checks plenary, curl, opentui.nvim and its binary (details: `:checkhealth opentui`).

## Development

```bash
make test         # headless specs (rule resolution, gx priority, failure paths with a stubbed opentui)
make integration  # against the real opentui binary, throwaway XDG tree
make smoke        # real nvim under tmux with a cached fixture page, no network
make check        # stylua --check
```
