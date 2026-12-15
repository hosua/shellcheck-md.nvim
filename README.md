# shellcheck-md.nvim

`gx` for documentation. On a ShellCheck code (`SC2086`, or the bare number shellcheck reports) it renders the wiki page **inside Neovim**, in a vim-like markdown viewer, instead of opening a browser. Everything else behaves like before: other URLs open with `vim.ui.open`, unmatched text falls back to the `gx` you had.

It replaces the config's `lua/configs/gx.lua`. The fetching, HTML to markdown conversion and the viewer are the compiled binary of [opentui.nvim](https://github.com/hosua/opentui.nvim); this plugin is the rules and the glue.

![gx on SC2086 opens the page in a float](docs/media/gx.gif)

## Install

Private repo: lazy.nvim loads the local checkout. A clone from GitHub needs `gh auth setup-git`. Needs Neovim >= 0.11 and a built opentui.nvim (needs `bun`). The binary does the fetching, so there is no `curl` dependency.

```lua
-- lua/plugins/shellcheck-md.lua
return {
  {
    "hosua/shellcheck-md.nvim",
    dev = true,
    cmd = { "ShellcheckMd" },
    dependencies = {
      { "hosua/opentui.nvim", dev = true },
      { "hosua/popup.nvim", dev = true, lazy = true },
      "nvim-lua/plenary.nvim",
    },
    opts = {},
  },
}
```

- `cmd` loads the plugin for `:ShellcheckMd`.
- Your `gx` map loads it too. The map requires the plugin, so the spec needs no `keys` entry.

The plugin does not touch `gx` unless you ask (`map_gx = true`). Otherwise wire it yourself, keeping the previous mapping as the fallback:

```lua
local default_gx = vim.fn.maparg("gx", "n", false, true).callback
  or function() for _, u in ipairs(require("vim.ui")._get_urls()) do vim.ui.open(u) end end
vim.keymap.set("n", "gx", require("shellcheck-md").gx(default_gx), { desc = "Open docs for diagnostic/rule match, else URI under cursor" })
```

## Usage

Put the cursor on a ShellCheck code and press `gx`. The page opens in a float drawn with your colour scheme. `j` `k` scroll, `/` searches (a committed search marks every match in the page: bold, in the `match` colour, in paragraphs, headings and table cells; `n` `N` move between them), `Tab` picks a link (`⏎` opens a web link), `o` opens the page in the browser, `q` or `Esc` closes. Without the opentui binary, `gx` opens the wiki URL in the browser instead.

![gx on SC2086 in a deploy.sh buffer](docs/media/gx.png)

### What gx does, in order

- A diagnostic under the cursor with a doc URL.
- A word rule match under the cursor (`SC2086` in `# shellcheck disable=SC2086`).
- A real URL or existing path under the cursor (Neovim's own `gx`).
- A diagnostic anywhere on the line (shellcheck often marks just `$@`).
- Neovim's `gx` on whatever is there.

A ShellCheck wiki URL is rendered in a float (title centered, key legend in the bottom border, `q` or `Esc` closes). Any other URL opens in the browser.

## How a page gets on screen

In this order, every time:

1. **Cache path:** `$XDG_DATA_HOME/shellcheck-md/SC2086.md` (`~/.local/share/shellcheck-md/` when `XDG_DATA_HOME` is unset). Plain code-named files; change the directory with `data_dir`.
2. **Hit:** straight to step 4. Pages you have read work offline.
3. **Miss:** a background job runs `opentui-nvim html2md --url https://www.shellcheck.net/wiki/SC2086 --redirects=same-origin` (no float). There is at most one such job per page (a second `gx` on a page being fetched does nothing, the first one renders it), it is killed after `fetch_timeout` (30 s) and when Neovim quits, so no converter process outlives its request. On success the markdown is written to the cache atomically (temp file, rename). On failure the one-line stderr is turned into a message and the browser is offered.
4. **Render:** `ui.app` on `opentui/page.tsx`, which shows the cached text in opentui.nvim's `MdView` (title `SC2086`, key legend in the bottom border, `q`/`Esc` closes). It needs opentui.nvim with `ui.features.app_mdview`; without it, or without the binary, the wiki URL opens in the browser.

Only the cache file is kept. It is safe to delete by hand: any `SC####.md` (the next `gx` fetches it again) and leftover `SC####.md.tmp.<pid>` files.

## Commands

| Command | What it does |
|---|---|
| `:ShellcheckMd {code}` | Show the wiki page for `SC2086`, `sc2086` or `2086`. Completes the codes of this buffer's diagnostics. |
| `:ShellcheckMd` | The same, for the ShellCheck code under the cursor. |
| `:ShellcheckMd refresh {code}` or `:ShellcheckMd! {code}` | Fetch the page again, replace the cached file, then show it. A failed refresh keeps the old page. |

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
- A *source* says a URL is rendered in Neovim; its first capture names the cache file (`SC2086` becomes `SC2086.md`). Add more sources (devdocs later) without touching the handler.

## Troubleshooting

Start with `:checkhealth shellcheck-md`. Each failure below says why (in the message and in the prompt under it), then offers "Open in browser" (turn off with `offer_browser = false`). Nothing is cached after a failure.

| Where | stderr / cause | Message |
|---|---|---|
| fetch | `redirected (302) to <other host>` (shellcheck.net sends unknown codes to GitHub) | no page for this code |
| fetch | `could not fetch ...: ECONNREFUSED` and other network errors | could not reach www.shellcheck.net: <cause> |
| fetch | no answer within `fetch_timeout` (a server that accepts and stays silent) | <host> did not answer (gave up after 30s) |
| fetch | empty output | the page converted to nothing |
| fetch | cache file cannot be written | could not write <file>: <cause> |
| render | the viewer stops with an error | the viewer stopped (see :checkhealth shellcheck-md; the cached page is <file>) |
| any | opentui.nvim missing | explained, with the browser offer |
| any | the opentui binary is missing or cannot be built | says why (the reason opentui.nvim gives, or for an older one the path that is missing), then opens the wiki URL in the browser |

## Configuration

Every option, with its default:

```lua
require("shellcheck-md").setup {
  notify = true,
  -- Map gx in normal mode (keeps the previous gx as the fallback).
  map_gx = false,
  -- Where fetched pages are kept, one SC####.md per code.
  -- nil = $XDG_DATA_HOME/shellcheck-md (~/.local/share/shellcheck-md when XDG_DATA_HOME is unset).
  data_dir = nil,
  -- Give up on a page fetch after this many milliseconds (the converter is killed, nothing is cached).
  fetch_timeout = 30000,
  -- After a failure, offer to open the page in the browser instead.
  offer_browser = true,
  -- Size of the float, as a share of the editor (<= 1) or in cells. nil = opentui's default.
  float = { width = nil, height = nil },
}
```

## Highlight groups

The plugin defines no highlight groups. The float, its title and its key legend use the groups from popup.nvim and opentui.nvim.

## Health

`:checkhealth shellcheck-md` checks plenary, opentui.nvim and its binary (details: `:checkhealth opentui`), and shows the cache directory with how many pages are cached.

## Development

```bash
make test         # headless specs (rule resolution, gx priority, failure paths with a stubbed opentui)
make integration  # real opentui binary + a local http server: miss writes the file, hit skips the fetch, redirect, refused-connection and never-answering-server messages
make smoke        # real nvim under tmux with a seeded $XDG_DATA_HOME/shellcheck-md/SC2086.md, no network
make check        # stylua --check
```
