"""Contact sheets: original crop | local reading typeset | reference (current model's) typeset.
  contact.py out.png ts_local ts_ref crops name[,name...]   -> one row per name
Rows are scaled to a common height; the PNG is shrunk (and quantised) to stay small."""
import sys, os
from PIL import Image, ImageDraw
out, ts_local, ts_ref, crops, names = sys.argv[1:6]
names = names.split(",")
def load(path): return Image.open(path).convert("RGB")
def find(name):
    for e in ("png", "jpg"):
        p = f"{crops}/{name}.{e}"
        if os.path.exists(p): return p
CW = 760   # every column is this wide; a cell keeps its own proportions
rows = []
for n in names:
    cells = [load(find(n)), load(f"{ts_local}/{n}-typeset.png"), load(f"{ts_ref}/{n}-typeset.png")]
    rows.append([c.resize((CW, max(1, int(c.height * CW / c.width))), Image.LANCZOS) for c in cells])
cols = [CW] * 3
heights = [max(c.height for c in r) for r in rows]
W = 3 * CW + 4 * 12; H = sum(heights) + (len(rows) + 1) * 12 + 22
sheet = Image.new("RGB", (W, H), (32, 32, 32)); d = ImageDraw.Draw(sheet)
for i, t in enumerate(["original crop", "local reading (Vision + formula model), typeset by the app", "reference (hand-checked), typeset by the app"]):
    d.text((12 + i * (CW + 12), 4), t, fill=(200, 200, 200))
y = 22
for r, h in zip(rows, heights):
    for i, c in enumerate(r): sheet.paste(c, (12 + i * (CW + 12), y))
    y += h + 12
scale = min(1, 2400 / W)
if scale < 1: sheet = sheet.resize((int(W * scale), int(H * scale)), Image.LANCZOS)
sheet.quantize(128).save(out, optimize=True)
print(out, os.path.getsize(out) // 1024, "KB", sheet.size)
