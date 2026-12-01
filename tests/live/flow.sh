#!/usr/bin/env bash
# The owner's flow, end to end, hermetic nvim (no user config) with a logging wrapper around
# the real opentui-nvim binary: miss -> `html2md --url .../SC2086 --redirects=same-origin` ->
# atomic write of $XDG_DATA_HOME/shellcheck-md/SC2086.md -> `md view --file <it>`; second open
# (dead proxy = offline) only runs `md view`; SC9999 caches nothing and offers the browser;
# a missing binary is explained with the browser offer. Needs network for step 1.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "${OPENTUI_SMOKE_LIB:-$HOME/dev/hosua/nvim/submodules/opentui.nvim/tests/smoke/lib.sh}"
real=${OPENTUI_DIR:-$HOME/dev/hosua/nvim/submodules/opentui.nvim}/bin/opentui-nvim
[ -x "$real" ] || { echo "flow: binary not built, skipping"; exit 0; }
tmp=$(mktemp -d); mkdir -p "$tmp/c/nvim"
log=$tmp/argv.log; : > "$log"
printf '#!/usr/bin/env bash\necho "$*" >> %q\nexec %q "$@"\n' "$log" "$real" > "$tmp/wrap"; chmod +x "$tmp/wrap"
cat > "$tmp/c/nvim/init.lua" <<LUA
vim.ui.open = function(u) local f = io.open("$tmp/opened", "a"); f:write(u, "\n"); f:close(); return { wait = function() end }, nil end
vim.opt.runtimepath:prepend("$root")
local found = dofile("$root/tests/deps.lua").setup("$root")
vim.o.termguicolors = true
vim.cmd "runtime plugin/shellcheck-md.lua"
vim.cmd "runtime plugin/opentui.lua"
require("opentui").setup { auto_build = false, bin = vim.env.FLOW_BIN }
require("shellcheck-md").setup {}
vim.keymap.set("n", "gx", require("shellcheck-md").gx(function() end))
LUA
printf 'echo $1 # shellcheck disable=SC2086\n' > "$tmp/t.sh"
fail=0
chk() { if "$@"; then echo "ok   $*" | cut -c1-130; else echo "FAIL $*"; fail=1; smoke_screen; fi; }
start() { # $1 = bin, $2... extra env
  local b=$1; shift
  smoke_start 140 36 env FLOW_BIN="$b" XDG_CONFIG_HOME="$tmp/c" XDG_DATA_HOME="$tmp/d" XDG_STATE_HOME="$tmp/s" XDG_CACHE_HOME="$tmp/x" "$@" nvim "$tmp/t.sh"
  sleep 2
}
cache=$tmp/d/shellcheck-md
start "$tmp/wrap"
chk test ! -e "$cache"
smoke_keys 1 G '$' h h h; smoke_keys g x; sleep 9
chk smoke_expect 'Double quote to prevent globbing'
chk smoke_expect 'q/Esc quit'
chk smoke_reject 'E[0-9]+:'
chk test -s "$cache/SC2086.md"
chk test "$(ls "$cache")" = SC2086.md
chk grep -qx "html2md --redirects=same-origin --url=https://www.shellcheck.net/wiki/SC2086" "$log"
chk grep -q "^md view --file=$cache/SC2086.md" "$log"
chk test "$(grep -c html2md "$log")" = 1
smoke_keys q; sleep 1
: > "$log"
smoke_stop
start "$tmp/wrap" https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 ALL_PROXY=http://127.0.0.1:9
smoke_keys 1 G '$' h h h; smoke_keys g x; sleep 3
chk smoke_expect 'Double quote to prevent globbing'
chk test "$(grep -c html2md "$log")" = 0
chk grep -q "^md view --file=" "$log"
smoke_keys q; sleep 1
smoke_keys ":ShellcheckMd refresh 2086" Enter; sleep 5
chk smoke_expect 'could not reach'
smoke_keys Enter; sleep .5; smoke_keys Escape
chk test -s "$cache/SC2086.md"
smoke_stop
start "$tmp/wrap"
smoke_keys ":ShellcheckMd 9999" Enter; sleep 6
chk smoke_expect 'no page for this code'
chk smoke_expect 'Open in browser'
chk test ! -e "$cache/SC9999.md"
chk test "$(ls "$cache")" = SC2086.md
chk test "$(ls "$cache"/.tmp* "$cache"/*.tmp* 2>/dev/null | wc -l)" = 0
smoke_stop
start /nonexistent/opentui-nvim
smoke_keys ":ShellcheckMd 2086" Enter; sleep 3
chk smoke_expect 'binary'
chk smoke_expect 'Open in browser'
chk smoke_reject 'stack traceback'
smoke_stop
smoke_rmdir "$tmp"
exit $fail
