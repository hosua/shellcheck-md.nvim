#!/usr/bin/env bash
# The page app in the real config, in tmux: no network (the page is seeded in the throwaway data
# dir), an isolated XDG tree, vim.ui.open stubbed. Opens SC2086, drives the viewer's keys (j, Tab,
# o, /, q), checks the legend, the browser handler, and measures the contrast of the window in
# three themes (catppuccin, ashes, one_light).
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
core=$(realpath "${OPENTUI_DIR:-$HOME/dev/hosua/nvim/submodules/opentui.nvim}")
subs=${LIVE_SUBMODULES:-$HOME/dev/hosua/nvim/submodules}
s=${NVIM_CONFIG_REPO:-$HOME/.config/nvim}/scripts
if [ ! -x "$core/bin/opentui-nvim" ]; then
  echo "skipping: the opentui-nvim binary was not found (build opentui.nvim, or set OPENTUI_DIR)"
  exit 0
fi
for flag in app_mdview mdview_search_highlight ensure_why; do
  if ! grep -q "$flag" "$core/lua/opentui/features.lua" 2>/dev/null; then
    echo "skipping: this opentui.nvim has no $flag"
    exit 0
  fi
done
# shellcheck disable=SC2034
LIVE_ISOLATE="base46"
# shellcheck source=/dev/null
source "$s/live_lib.sh"
live_setup
trap live_teardown EXIT
rm -f "$LIVE_TMP/data/nvim/base46"
cp -r "$LIVE_REAL_DATA/base46" "$LIVE_TMP/data/nvim/base46"
fail=0
chk() { "$@" || fail=1; }
export LIVE_SUBMODULE_OVERRIDES="shellcheck-md.nvim=$root opentui.nvim=$core popup.nvim=${POPUP_DIR:-$subs/popup.nvim}"
live_config_from_repo
mkdir -p "$LIVE_TMP/data/shellcheck-md"
cp "$root/tests/fixtures/SC2086.md" "$LIVE_TMP/data/shellcheck-md/SC2086.md"
printf '#!/usr/bin/env bash\necho $1\n' > "$LIVE_PROJ/t.sh"
export LIVE_OPENED="$LIVE_TMP/opened"
: > "$LIVE_OPENED"
live_nvim 150 40 t.sh
smoke_keys ":call writefile([v:servername], '$LIVE_TMP/rpc')" Enter
rx() { timeout 10 nvim --server "$(cat "$LIVE_TMP/rpc")" --remote-expr "$1"; }
rx "luaeval('(function() vim.ui.open = function(u) vim.fn.writefile({u}, \"$LIVE_OPENED\", \"a\") return { wait = function() end }, nil end return 1 end)()')" >/dev/null
case "$(rx "stdpath('data')")" in "$LIVE_TMP"/*) ;; *) echo "FAIL data dir is not isolated"; exit 1 ;; esac

wait_screen() { # pattern [tries]: poll the pane (no fixed sleeps)
  local i
  for ((i = 0; i < ${2:-40}; i++)); do
    smoke_screen | grep -qE -- "$1" && return 0
    sleep 0.25
  done
  echo "  FAIL timed out waiting for /$1/:"
  smoke_screen | sed 's/^/        |/'
  return 1
}
contrast() { # title: the float whose title has it, in three themes
  local theme bg rgb
  for theme in catppuccin ashes one_light; do
    rx "luaeval('(function() require(\"nvconfig\").base46.theme=\"$theme\"; require(\"base46\").load_all_highlights(); return 1 end)()')" >/dev/null
    sleep 1
    bg=$(rx "luaeval('require(\"opentui.theme\").resolve().tokens.bg')")
    rgb=$(printf '%d,%d,%d' "0x${bg:1:2}" "0x${bg:3:2}" "0x${bg:5:2}")
    echo "  $1 / $theme"
    tmux -L "$SMOKE_SOCK" capture-pane -p -e | python3 -I "$root/tests/live/screen_contrast.py" "$core" "$rgb" "$1" || fail=1
  done
}

echo "== :ShellcheckMd opens the cached page in the app"
smoke_type ':ShellcheckMd 2086'; smoke_keys Enter
chk wait_screen 'Double quote to prevent globbing'
chk smoke_expect 'FIXTURE-ONLY-TEXT'
chk smoke_expect 'j k move'
chk smoke_expect 'o browser'
chk smoke_expect 'q/Esc quit'
chk smoke_reject 'E[0-9]+:'
echo "== / searches, Tab picks a link, o opens the browser"
smoke_type '/Rationale'; smoke_keys Enter; sleep 1
chk smoke_expect '/Rationale'
smoke_keys Tab; sleep 1
chk smoke_expect '→'
chk smoke_expect '⏎ follow'
smoke_type 'o'; sleep 1
chk grep -q 'shellcheck.net/wiki/SC2086' "$LIVE_OPENED"
echo "== a committed search colours its matches (bold, their own colour, readable) in three themes"
smoke_type '/glob expansion'; smoke_keys Enter; sleep 1
match() { # the match's colours in three themes
  local theme bg rgb
  for theme in catppuccin ashes one_light; do
    rx "luaeval('(function() require(\"nvconfig\").base46.theme=\"$theme\"; require(\"base46\").load_all_highlights(); return 1 end)()')" >/dev/null
    sleep 1
    bg=$(rx "luaeval('require(\"opentui.theme\").resolve().tokens.bg')")
    rgb=$(printf '%d,%d,%d' "0x${bg:1:2}" "0x${bg:3:2}" "0x${bg:5:2}")
    echo "  match / $theme"
    tmux -L "$SMOKE_SOCK" capture-pane -p -e | python3 -I "$root/tests/live/screen_match.py" "$core" "$rgb" "glob expansion" || fail=1
  done
}
match
echo "== contrast in three themes"
contrast "SC2086"
echo "== q closes it"
smoke_type 'q'; sleep 1
chk smoke_reject 'FIXTURE-ONLY-TEXT'
chk smoke_reject 'E[0-9]+:'
smoke_stop
echo "fail=$fail"
exit "$fail"
