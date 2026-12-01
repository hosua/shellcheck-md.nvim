# Decisions

- **Rules ported verbatim from `lua/configs/gx.lua`.** Same tables, same priority order, same cursor logic; only the last step changed (render in nvim vs `vim.ui.open`). The specs port the old behaviour case by case.
- **Sources are a third rule table.** A URL is rendered in Neovim when a `sources` entry matches it (Lua pattern), otherwise `vim.ui.open`. Adding devdocs later means one `add_source`, no handler change.
- **Unknown codes are caught in Lua, with curl.** shellcheck.net answers `/wiki/SC9999` with a 302 to GitHub, and the binary's fetch follows it and renders GitHub's page with exit code 0. A `curl -w %{http_code}` check (200 only) runs before an uncached page; it needs no change in opentui.nvim. A cached page skips it, so read pages work offline. Without `curl` the check is skipped.
- **Cache key is mirrored.** The binary caches `md view --url` pages at `sha256(url)[:24].md`; `view.cache_file` computes the same name to know whether the page is cached. If opentui.nvim changes its key, only the offline skip degrades (the check runs), nothing breaks.
- **No trimming flags needed.** `html2md` output for the wiki is already clean (title, a GitHub link, the sitemap link, then the page), so no `--main`/`--select`. `view_flags` passes any extra flag through.
- **gx is not mapped by default.** The config owns its mappings; `map_gx = true` is the opt-in.
- **No float code here.** Window, title and legend come from `opentui.open`, which uses popup.nvim.
- **Tests stub opentui, plus real-binary checks.** Specs replace `opentui`, `vim.ui.select/open` and the curl check. Integration uses the real binary for the argv contract and a real curl failure; the smoke renders a cached fixture in tmux, no network.
