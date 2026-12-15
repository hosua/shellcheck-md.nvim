"""A committed search colours its matches: the text argv[3] on the screen read from stdin
(`tmux capture-pane -p -e`) is bold, in a colour other than the text around it, and readable
(contrast >= 4.5) on its background (the cell's own, else argv[2] "r,g,b").
argv[1] is an opentui.nvim checkout (its tests/live/cells.py parses the capture)."""
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("cells", sys.argv[1] + "/tests/live/cells.py")
cells = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cells)
default_bg = tuple(map(int, sys.argv[2].split(",")))
needle = sys.argv[3]
for row in cells.parse(sys.stdin.read()):
    text = "".join(c[0] for c in row)
    at = text.find(needle)
    if at < 0:
        continue
    hit = row[at : at + len(needle)]
    around = [c for c in row[max(0, at - 6) : at] if c[0].strip() and c[1] is not None]
    letters = [c for c in hit if c[0].strip()]
    ratio = min(cells.cr(c[1], c[2] or default_bg) for c in letters if c[1] is not None)
    bold = all(c[3] for c in letters)
    colours = {c[1] for c in letters}
    differs = bool(around) and all(c[1] not in colours for c in around)
    print(f"  {needle!r}: bold={bold} own colour={differs} contrast={ratio:.2f}:1")
    sys.exit(0 if bold and differs and ratio >= 4.5 else 1)
print(f"  {needle!r} is not on the screen")
sys.exit(2)
