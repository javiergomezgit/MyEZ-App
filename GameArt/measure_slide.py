#!/usr/bin/env python3
"""Measure ww-slide.png and print the constants minigame.html needs.

Run it after re-exporting the slide, then paste the two lines it prints over
SLIDE_ART_BOX / SLIDE_ART_EDGE in minigame.html:

    python3 GameArt/measure_slide.py MyEZ/Games/ww-slide.png

BOX is the drawing's opaque bounds inside the PNG. EDGE is the right-hand
outline the birds collide with, sampled at 41 even heights as fractions of BOX's
width. Samples at or below SPLIT are the pool, which is not a hit surface, so
they are clamped to EXIT instead of measured.
"""
import json, struct, sys, zlib

SPLIT = 29        # first sample where the pool takes over the silhouette
# Below SPLIT the pool hides the lane, so these are measured from the original art instead:
# the lane's last taper, then the flat exit wall all the way down.
TAIL = [0.704, 0.711, 0.723]
EXIT = 0.733      # where the lane meets the pool; re-check by eye if the art changes shape
ALPHA = 8         # a pixel counts as drawn above this alpha


def load(path):
    data = open(path, 'rb').read()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', 'not a PNG'
    pos, idat, trns = 8, b'', None
    while pos < len(data):
        ln = struct.unpack('>I', data[pos:pos + 4])[0]
        typ, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + ln]
        if typ == b'IHDR':
            w, h, depth, color, _, _, inter = struct.unpack('>IIBBBBB', body)
        elif typ == b'IDAT':
            idat += body
        elif typ == b'tRNS':
            trns = body
        elif typ == b'IEND':
            break
        pos += 12 + ln
    assert depth == 8 and inter == 0, 'need an 8-bit non-interlaced PNG'
    ch = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color]
    raw, stride = zlib.decompress(idat), w * ch
    out, prev, p = bytearray(h * stride), bytearray(stride), 0
    for y in range(h):
        f = raw[p]; p += 1
        line = bytearray(raw[p:p + stride]); p += stride
        if f == 1:
            for i in range(ch, stride): line[i] = (line[i] + line[i - ch]) & 255
        elif f == 2:
            for i in range(stride): line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                b, c = prev[i], (prev[i - ch] if i >= ch else 0)
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                line[i] = (line[i] + (a if (pa <= pb and pa <= pc) else (b if pb <= pc else c))) & 255
        out[y * stride:(y + 1) * stride] = line
        prev = line
    if color == 6:   alpha = lambda i: out[i * 4 + 3]
    elif color == 4: alpha = lambda i: out[i * 2 + 1]
    elif color == 3: alpha = lambda i: (trns[out[i]] if trns and out[i] < len(trns) else 255)
    else:            alpha = lambda i: 255
    return w, h, alpha


def main(path):
    w, h, alpha = load(path)
    rows, minx, miny, maxx, maxy = [], w, h, -1, -1
    for y in range(h):
        lo = hi = -1
        for x in range(w):
            if alpha(y * w + x) > ALPHA:
                if lo < 0: lo = x
                hi = x
        rows.append(hi)
        if hi >= 0:
            miny = min(miny, y); maxy = y
            minx = min(minx, lo); maxx = max(maxx, hi)
    bx, by, bw, bh = minx, miny, maxx - minx + 1, maxy - miny + 1
    edge = []
    for i in range(41):
        if i >= SPLIT:
            edge.append(TAIL[i - SPLIT] if i - SPLIT < len(TAIL) else EXIT)
            continue
        hi = rows[by + round(i * (bh - 1) / 40)]
        edge.append(round((hi - bx) / (bw - 1), 3) if hi >= 0 else 0.0)

    print(f"# {path}: canvas {w}x{h}, art {bw}x{bh}, aspect h/w={bh / bw:.4f}")
    print(f"# drawn up to 340pt wide = 1020px on a 3x screen -> {1020 / bw:.2f}x upscale"
          f"{'  (soft: export the art wider)' if bw < 1020 else '  (1:1 or better)'}")
    print(f"    const SLIDE_ART_BOX = {{ x: {bx}, y: {by}, w: {bw}, h: {bh} }};")
    body = ', '.join(f'{v:g}' for v in edge)
    print(f"    const SLIDE_ART_EDGE = [{body}];")
    print(f"    const SLIDE_ART_EXIT = {EXIT};")


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'MyEZ/Games/ww-slide.png')
