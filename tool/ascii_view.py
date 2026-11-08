#!/usr/bin/env python3
"""Shows a coarse ASCII rendering of a screenshot region, so that layout
problems can be read from a terminal: tool/ascii_view.py IMG [y0 y1] [cols]"""
import sys
from PIL import Image
import numpy as np

path = sys.argv[1]
y0 = int(sys.argv[2]) if len(sys.argv) > 2 else 0
y1 = int(sys.argv[3]) if len(sys.argv) > 3 else None
cols = int(sys.argv[4]) if len(sys.argv) > 4 else 150

im = Image.open(path).convert('L')
w, h = im.size
if y1 is None:
    y1 = h
im = im.crop((0, y0, w, min(y1, h)))
im = im.resize((cols, max(1, int(im.height / im.width * cols * 0.45))), Image.LANCZOS)
a = np.asarray(im, dtype=float)
chars = " .:-=+*#%@"
print(f"# {path} rows {y0}-{y1} of {h}, {cols} cols, each char = {w/cols:.1f}px")
for r in a:
    print("".join(chars[min(9, int(v / 256 * 10))] for v in r))
