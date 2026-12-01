#!/usr/bin/env bash
# gx on SC2086 and :ShellcheckMd in a real nvim: the page (a cached fixture, no network) is
# rendered in the opentui float with the title centered in the top border and the viewer's
# key legend in the bottom border; q closes it; plain text falls back. Needs tmux and the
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
mkdir -p "$tmp/c/nvim" "$tmp/cache"
url=https://www.shellcheck.net/wiki/SC2086
key=$(printf %s "$url" | sha256sum | cut -c1-24)
cp tests/fixtures/SC2086.md "$tmp/cache/$key.md"
cat > "$tmp/c/nvim/init.lua" <<LUA
dofile("$root/tests/smoke/init.lua")
LUA
printf 'echo $1 # shellcheck disable=SC2086\nplain text here\n' > "$tmp/t.sh"

smoke_start 120 40 env SCMD_ROOT="$root" SCMD_CACHE="$tmp/cache" XDG_CONFIG_HOME="$tmp/c" XDG_DATA_HOME="$tmp/d" XDG_STATE_HOME="$tmp/s" XDG_CACHE_HOME="$tmp/x" nvim "$tmp/t.sh"
# gx with the cursor on the code in the comment
smoke_keys 1 G '$' h h h
smoke_keys g x
sleep 2
smoke_expect 'SC2086'
smoke_expect 'Double quote to prevent globbing'
smoke_expect 'FIXTURE-ONLY-TEXT'
smoke_expect 'j/k move'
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
# a bad code says why
smoke_keys ":ShellcheckMd hello" Enter
smoke_expect 'not a ShellCheck code'
smoke_stop
smoke_rmdir "$tmp"
echo "render smoke: ok"
