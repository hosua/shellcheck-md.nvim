#!/usr/bin/env bash
# Regenerate docs/media/*. Hermetic: this plugin + opentui.nvim + popup.nvim + plenary, no user
# config, a seeded page cache (no network), a throwaway demo dir. Needs vhs, tmux-free.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/demo" "$tmp/cache" "$tmp/c/nvim"
url=https://www.shellcheck.net/wiki/SC2086
key=$(printf %s "$url" | sha256sum | cut -c1-24)
# the fixture minus its test marker line
grep -v 'FIXTURE-ONLY-TEXT' tests/fixtures/SC2086.md > "$tmp/cache/$key.md"
printf '#!/usr/bin/env bash\n# shellcheck disable=SC2086\nfiles=$1\nls $files\n' > "$tmp/demo/deploy.sh"
echo "dofile('$root/tests/smoke/init.lua')" > "$tmp/c/nvim/init.lua"
export SCMD_ROOT="$root" SCMD_CACHE="$tmp/cache" SCMD_DEMO="$tmp/demo"
export XDG_CONFIG_HOME="$tmp/c" XDG_DATA_HOME="$tmp/d" XDG_STATE_HOME="$tmp/s" XDG_CACHE_HOME="$tmp/x"
for tape in docs/tapes/*.tape; do vhs "$tape"; done
