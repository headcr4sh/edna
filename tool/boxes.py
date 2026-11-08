#!/usr/bin/env python3
"""Draws a box diagram from the layout dump written by
`test/ui/layout_report_test.dart`: tool/boxes.py DUMPFILE [maxrows]"""
import sys

path = sys.argv[1]
maxrows = int(sys.argv[2]) if len(sys.argv) > 2 else 78
entries = []
surface = (360, 640)
for line in open(path):
    if line.startswith('#surface '):
        surface = tuple(int(v) for v in line.split()[1:3])
    elif line.startswith('#'):
        continue
    else:
        parts = line.rstrip('\n').split('\t')
        if len(parts) < 6:
            continue
        kind, x, y, w, h, label = parts[0], *parts[1:5], parts[5]
        entries.append((kind, float(x), float(y), float(w), float(h), label))

W, H = surface
cols, rows = 150, maxrows
sx, sy = cols / W, rows / H
grid = [[' '] * cols for _ in range(rows)]


def put(cx, cy, ch):
    if 0 <= cx < cols and 0 <= cy < rows:
        grid[cy][cx] = ch


marks = {}
for i, (kind, x, y, w, h, label) in enumerate(entries):
    c0, c1 = int(x * sx), int((x + w) * sx)
    r0, r1 = int(y * sy), int((y + h) * sy)
    ch = chr(ord('A') + (i % 26))
    marks[i] = (ch, kind, x, y, w, h, label)
    for c in range(c0, min(c1 + 1, cols)):
        for r in (r0, r1):
            put(c, r, '-')
    for r in range(r0, min(r1 + 1, rows)):
        for c in (c0, c1):
            put(c, r, '|')
    put(c0, r0, ch)

print(f"# surface {W}x{H}, 1 char = {W/cols:.1f}x{H/rows:.1f}px")
for r in grid:
    print(''.join(r).rstrip())
print("\n# legend: letter, kind, x, y, width, height, label")
for i in sorted(marks):
    ch, kind, x, y, w, h, label = marks[i]
    flag = ''
    if x + w > W + 0.5:
        flag = '  <<< beyond right edge'
    if x < -0.5:
        flag = '  <<< beyond left edge'
    if y + h > H + 0.5:
        flag += '  <<< below bottom edge'
    print(f"{ch}  {kind:22} x={x:7.1f} y={y:7.1f} w={w:7.1f} h={h:6.1f}  {label}{flag}")
