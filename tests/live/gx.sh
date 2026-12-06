#!/usr/bin/env bash
# Live check: the user's real config (copied to a throwaway XDG_CONFIG_HOME so the
# real checkout is untouched) with shellcheck-md wired the intended way:
#   lazy spec { "hosua/shellcheck-md.nvim", dev = true, cmd = { "ShellcheckMd" }, opts = {} }
# The page cache is $XDG_DATA_HOME/shellcheck-md/SC####.md; XDG_DATA_HOME is the throwaway
# $LIVE_TMP/data, so ~/.local/share/shellcheck-md is never read or written.
#   gx = function() require("shellcheck-md").gx(default_gx)() end
# Needs network for the render checks. Not run by CI or gates.sh without --live.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$HERE/../.." && pwd)
core=$(realpath "${OPENTUI_DIR:-$HOME/dev/hosua/nvim/submodules/opentui.nvim}")
subs=${LIVE_SUBMODULES:-$HOME/dev/hosua/nvim/submodules}
cfg_repo=${NVIM_CONFIG_REPO:-$HOME/.config/nvim}
LIVE_ISOLATE="base46"
# shellcheck source=/dev/null
source "$cfg_repo/scripts/live_lib.sh"
fail=0
chk() { if "$@"; then echo "ok   $*" | cut -c1-110; else echo "FAIL $*"; fail=1; smoke_screen; fi; }

live_setup
rm -f "$LIVE_TMP/data/nvim/base46"; cp -r "$LIVE_REAL_DATA/base46" "$LIVE_TMP/data/nvim/base46"
mkdir -p "$LIVE_TMP/cache"
# the branch under test: config checkout + this repo, the core and popup.nvim as submodule overrides
export LIVE_SUBMODULE_OVERRIDES="shellcheck-md.nvim=$root opentui.nvim=$core popup.nvim=${POPUP_DIR:-$subs/popup.nvim}"
live_config_from_repo
rm "$LIVE_TMP/cfg/nvim/lua"; cp -r "$cfg_repo/lua" "$LIVE_TMP/cfg/nvim/lua"
cat > "$LIVE_TMP/cfg/nvim/lua/plugins/zz-shellcheck-md.lua" <<'LUA'
vim.ui.open = function(u) -- stub: record instead of launching a browser
  local f = io.open(vim.env.LIVE_OPENED, "a"); f:write(u, "\n"); f:close()
  return { wait = function() end }, nil
end
return { {
  "hosua/shellcheck-md.nvim", dev = true, cmd = { "ShellcheckMd" },
  dependencies = { { "hosua/opentui.nvim", dev = true }, { "hosua/popup.nvim", dev = true }, "nvim-lua/plenary.nvim" },
  opts = {},
}, { "hosua/opentui.nvim", dev = true, opts = function()
  return { bin = vim.env.SCMD_BIN ~= "" and vim.env.SCMD_BIN or nil, auto_build = false }
end } }
LUA
export LIVE_OPENED="$LIVE_TMP/opened"; : > "$LIVE_OPENED"

cat > "$LIVE_PROJ/t.sh" <<'EOF'
#!/usr/bin/env bash
# shellcheck disable=SC2086
echo $1
# see https://example.com/page for more
EOF

# Text screens go to the throwaway dir; LIVE_CAPTURE=1 refreshes the committed
# copies in docs/tapes/captures/, with the per-run temp paths replaced.
cap() {
  local out="$LIVE_TMP/live-$1.txt"
  smoke_screen > "$out"
  if [ "${LIVE_CAPTURE:-0}" = 1 ]; then
    sed -E "s#$LIVE_TMP#<tmp>#g; s#/tmp/tmp\.[A-Za-z0-9]+#<tmp>#g" "$out" > "$HERE/../../docs/tapes/captures/live-$1.txt"
  fi
}
printf '#!/usr/bin/env bash\necho $1\n' > "$LIVE_PROJ/d.sh"

start() { # env assignments for nvim come in $SCMD_ENV (space separated)
  # shellcheck disable=SC2086
  smoke_start 150 40 env XDG_CONFIG_HOME="$LIVE_TMP/cfg" XDG_CACHE_HOME="$LIVE_TMP/cache" \
    XDG_DATA_HOME="$LIVE_TMP/data" XDG_STATE_HOME="$LIVE_TMP/state" LIVE_OPENED="$LIVE_OPENED" \
    SCMD_BIN="${SCMD_BIN:-}" ${SCMD_ENV:-} nvim "$@"
  sleep 5
}
close_float() { smoke_keys Escape; sleep 1; }

start t.sh
chk smoke_reject 'E[0-9]+:'
# 1. :ShellcheckMd renders the real page (title, wiki text, legend)
smoke_type ':ShellcheckMd 2086'; smoke_keys Enter; sleep 9; cap cmd
chk smoke_expect 'Double quote to prevent globbing'
chk smoke_expect 'q/Esc quit'
chk smoke_reject 'E[0-9]+:'
# the miss wrote a plain code-named file into the throwaway XDG_DATA_HOME (never ~/.local/share)
CACHE="$LIVE_TMP/data/shellcheck-md"
chk test -s "$CACHE/SC2086.md"
chk grep -q 'ShellCheck Wiki' "$CACHE/SC2086.md"
chk test "$(ls "$CACHE")" = "SC2086.md"
# viewer keys: half page, search, then quit
smoke_keys C-d; chk smoke_expect '[0-9]+/[0-9]+'
close_float
chk smoke_reject 'Double quote to prevent globbing'
# a hit renders the file on disk without fetching: edit it, open again
printf '# HAND-EDITED-MARK\n' > "$CACHE/SC2086.md"
smoke_type ':ShellcheckMd 2086'; smoke_keys Enter; sleep 3
chk smoke_expect 'HAND-EDITED-MARK'
close_float
# refresh fetches again and replaces the edit
smoke_type ':ShellcheckMd refresh 2086'; smoke_keys Enter; sleep 9
chk smoke_expect 'Double quote to prevent globbing'
chk smoke_reject 'HAND-EDITED-MARK'
chk grep -q 'ShellCheck Wiki' "$CACHE/SC2086.md"
close_float
# health works once the plugin is loaded
smoke_type ':checkhealth shellcheck-md'; smoke_keys Enter; sleep 3; cap health
chk smoke_expect 'opentui.nvim found'
chk smoke_expect 'plenary.nvim found'
chk smoke_expect 'page(s)? cached'
smoke_type ':e t.sh'; smoke_keys Enter
# 2. gx on SC2086 inside the disable comment (line 2)
smoke_type '2G'; smoke_type '/SC2086'; smoke_keys Enter; smoke_type 'gx'; sleep 7; cap gx-word
chk smoke_expect 'Double quote to prevent globbing'
close_float
# 3. gx on the bashls/shellcheck diagnostic for `echo $1` (line 3)
smoke_type ':e d.sh'; smoke_keys Enter; sleep 8; smoke_type '2Gw'; smoke_type 'gx'; sleep 7; cap gx-diag
chk smoke_expect 'Double quote to prevent globbing'
close_float
smoke_type ':e t.sh'; smoke_keys Enter
# 4. gx on a plain URL goes to vim.ui.open (stub), no float
smoke_type '4G'; smoke_type '/example'; smoke_keys Enter; smoke_type 'gx'; sleep 2
chk grep -q 'https://example.com/page' "$LIVE_OPENED"
chk smoke_reject 'ShellCheck Wiki'
# 5. unknown code explains and offers the browser
smoke_type ':ShellcheckMd 9999'; smoke_keys Enter; sleep 6; cap unknown
chk smoke_expect 'no page for this code'
chk test ! -e "$CACHE/SC9999.md"
chk smoke_expect 'Open in browser'
smoke_type 1; smoke_keys Enter; sleep 1   # choose "Open in browser" -> stub records the url
chk grep -q 'shellcheck.net/wiki/SC9999' "$LIVE_OPENED"
# bad argument
smoke_type ':ShellcheckMd banana'; smoke_keys Enter; sleep 1; cap bad-arg
chk smoke_expect 'not a ShellCheck code'
smoke_stop

# 6. binary missing: says why and opens the wiki URL in the browser (the stub records it)
: > "$LIVE_OPENED"
SCMD_BIN=/nonexistent/opentui-nvim start t.sh
smoke_type ':ShellcheckMd 2086'; smoke_keys Enter; sleep 6; cap nobin
chk smoke_expect 'no opentui binary|does not exist'
chk grep -q 'shellcheck.net/wiki/SC2086' "$LIVE_OPENED"
# the core's own ERROR notice (opentui: the binary ... does not exist) shows lazy's frames; ours must not appear
chk smoke_reject 'shellcheck-md/(view|gx|init)\.lua'
smoke_stop

# 7. no network (dead proxy): the fetch job fails, message names the host
: > "$LIVE_OPENED"
rm -rf "$CACHE"
SCMD_ENV="https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9" start t.sh
smoke_type ':ShellcheckMd 2086'; smoke_keys Enter; sleep 6; cap nonet
chk smoke_expect 'could not reach'
chk test ! -e "$CACHE/SC2086.md"
chk smoke_reject 'stack traceback'
smoke_stop
live_teardown
exit $fail
