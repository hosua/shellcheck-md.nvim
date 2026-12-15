#!/usr/bin/env bash
# gx on SC2086 and :ShellcheckMd in a real nvim: the page (a seeded $XDG_DATA_HOME/shellcheck-md/SC2086.md, no network) is
# rendered in the opentui float with the title centered in the top border and the viewer's
# key legend in the bottom border; q closes it; plain text falls back; with no binary gx opens the browser. Needs tmux and the
# built opentui binary; skipped with a message when the binary is not built.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$(pwd)
source "${OPENTUI_SMOKE_LIB:-$HOME/dev/hosua/nvim/submodules/opentui.nvim/tests/smoke/lib.sh}"
bin=${OPENTUI_DIR:-$HOME/dev/hosua/nvim/submodules/opentui.nvim}/bin/opentui-nvim
if [ ! -x "$bin" ]; then
  echo "render smoke: $bin is not built, skipping"
  exit 0
fi
tmp=$(mktemp -d)
mkdir -p "$tmp/c/nvim" "$tmp/d/shellcheck-md"
# the page cache the plugin reads first: $XDG_DATA_HOME/shellcheck-md/SC####.md
cp tests/fixtures/SC2086.md "$tmp/d/shellcheck-md/SC2086.md"
cat > "$tmp/c/nvim/init.lua" <<LUA
dofile("$root/tests/smoke/init.lua")
LUA
printf 'echo $1 # shellcheck disable=SC2086\nplain text here\n' > "$tmp/t.sh"
cp "$tmp/t.sh" "$tmp/t2.sh"   # the first nvim's swap file would stop a second one on t.sh

smoke_start 120 40 env SCMD_ROOT="$root" https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 XDG_CONFIG_HOME="$tmp/c" XDG_DATA_HOME="$tmp/d" XDG_STATE_HOME="$tmp/s" XDG_CACHE_HOME="$tmp/x" nvim "$tmp/t.sh"
# gx with the cursor on the code in the comment
smoke_keys 1 G '$' h h h
smoke_keys g x
sleep 2
smoke_expect 'SC2086'
smoke_expect 'Double quote to prevent globbing'
smoke_expect 'FIXTURE-ONLY-TEXT'
smoke_expect 'j k move'
smoke_expect 'q/Esc quit'
smoke_reject 'E[0-9]+:'
smoke_keys q
sleep 0.5
smoke_reject 'Double quote to prevent globbing'
# the command
smoke_keys ":ShellcheckMd 2086" Enter
sleep 2
smoke_expect 'Double quote to prevent globbing'
smoke_keys q
sleep 0.5
smoke_reject 'Double quote to prevent globbing'
# no match: falls back, nothing opens
smoke_keys 2 G g x
sleep 0.5
smoke_reject 'Double quote to prevent globbing'
smoke_reject 'E[0-9]+:'
# a miss with no network (dead proxy): says it could not reach the site, offers the browser,
# and caches nothing
smoke_keys ":ShellcheckMd 2087" Enter
sleep 3
smoke_expect 'could not reach www.shellcheck.net'
smoke_expect 'Open in browser'
smoke_keys 2 Enter
[ ! -e "$tmp/d/shellcheck-md/SC2087.md" ] || { echo "  FAIL  SC2087.md was cached after a failed fetch"; exit 1; }
echo "  ok    nothing cached after a failed fetch"
# health shows the cache dir and the page count
smoke_keys ":checkhealth shellcheck-md" Enter
sleep 2
smoke_expect '1 page cached'
smoke_keys ":bd" Enter
# a bad code says why
smoke_keys ":ShellcheckMd hello" Enter
smoke_expect 'not a ShellCheck code'
smoke_stop
# no binary: gx opens the wiki URL in the browser (vim.ui.open, recorded here), no prompt, no window
smoke_start 120 40 env SCMD_ROOT="$root" SCMD_BIN="$tmp/no-such-opentui-nvim" SCMD_OPENED="$tmp/opened" XDG_CONFIG_HOME="$tmp/c" XDG_DATA_HOME="$tmp/d" XDG_STATE_HOME="$tmp/s" XDG_CACHE_HOME="$tmp/x" nvim "$tmp/t2.sh"
smoke_keys 1 G '$' h h h
smoke_keys g x
sleep 2
smoke_expect 'no opentui binary'
smoke_expect 'does not exist|is missing'   # a core with ensure_why says "does not exist", an older one "is missing"
smoke_reject 'Double quote to prevent globbing'
smoke_reject 'Open in browser'
grep -qx 'https://www.shellcheck.net/wiki/SC2086' "$tmp/opened" || { echo "  FAIL  the wiki URL was not opened in the browser"; smoke_screen; exit 1; }
echo "  ok    no binary: the wiki URL went to the browser"
smoke_stop
smoke_rmdir "$tmp"
echo "render smoke: ok"
