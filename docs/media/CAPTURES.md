# README captures

- `docs/media/gx.png`: the SC2086 ShellCheck wiki page rendered in the centered float over a `deploy.sh` buffer; title `SC2086` centered in the top border, one-line key legend (`j/k move  gg/G ends  C-d/C-u half  C-f/C-b page  1-9 count  / search  n/N next  q/Esc quit`) in the bottom border; keys pressed: `gx` with the cursor on `SC2086` in `# shellcheck disable=SC2086`; README section: Usage.
- `docs/media/gx.gif`: same flow animated: `gx`, scroll with `jjjjj`, `G`, `gg`, close with `q`; README section: top of the README (demo).
- Refresh these with `LIVE_CAPTURE=1 bash tests/live/gx.sh`; a plain run leaves them alone.
- `docs/tapes/captures/live-cmd.txt`: text screen of `:ShellcheckMd 2086` (real network, real config); README section: Commands.
- `docs/tapes/captures/live-unknown.txt`: text screen of `:ShellcheckMd 9999`: "no page for this code (www.shellcheck.net redirected to another host)" plus the "Open in browser / Dismiss" choice; README section: Troubleshooting.
- `docs/tapes/captures/live-nonet.txt`, `live-gx-word.txt`, `live-gx-diag.txt`, `live-health.txt`, `live-bad-arg.txt`, `live-nobin.txt`: text screens for gx on a word, gx on a bashls diagnostic, `:checkhealth`, a bad argument and a missing binary; no README section needed.

Regenerate stills and GIF: `docs/tapes/capture.sh` (vhs, hermetic, seeded cache, no network).
