"""make_judges_gift.py - printable keychain and desk emblem with the team logo, for the judges (2026-12-06).

User: "make something I can give to the judges like a 3d printable keychain or emblem with our logo on it".

The logo (docs/site_slides/assets/logo.png) is traced by colour, not redrawn: the picture is upscaled 6x, every pixel is
labelled black / orange / blue (blue + the cyan eyes) / yellow / white by the strongest of the blurred colour masks, and
each label becomes a layer.

Each item is a plate in team gold with the logo standing 0.8 mm proud of it:
  gold    base plate + the yellow parts of the logo (joints, feet, the "C") raised flush with the rest
  black   outlines, "Humanoid Robotics", the rim
  orange  head, hair, the "B"
  blue    legs, eyes, smile, the "A", the dots of the i's
4 filaments = one AMS. Black + gold set (AMS loaded with only those two): the robot's fills raised in gold inside
the black outlines, the ABC letters and i-dots black. Two-colour set (no AMS, one filament swap at z = 3.0 mm): the gold plate, and the black
linework and text on it (the coloured fills are left as recessed gold).
The back carries the team's official name, engraved 0.6 mm (mirrored, so it reads when the part is turned over).

Meshing: masks on a 0.08 mm grid, made into slabs between z planes; caps are split per pixel row and walls per pixel
edge with matching break points, so every body is closed (checked: each edge used once each way). Output binary STL,
millimetres, plate on z = 0.
"""
import json
import os
import struct
import sys

import cv2
import numpy as np
from matplotlib.font_manager import FontProperties
from matplotlib.textpath import TextPath

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
LOGO = os.path.join(ROOT, "docs", "site_slides", "assets", "logo.png")
OUT = os.path.join(HERE, "out")
RES = 12.5                     # px per mm (0.08 mm grid)
FONT = FontProperties(fname="C:/Windows/Fonts/ariblk.ttf")
FONT_B = FontProperties(fname="C:/Windows/Fonts/arialbd.ttf")
Z_BASE, Z_TOP, Z_ENGR = 3.0, 3.8, 0.6   # plate top, logo top, back engraving depth


# ---------------------------------------------------------------- logo labels
def logo_labels():
    im = cv2.imread(LOGO)
    k = 6
    big = cv2.resize(im, None, fx=k, fy=k, interpolation=cv2.INTER_CUBIC)
    H, S, V = cv2.split(cv2.cvtColor(big, cv2.COLOR_BGR2HSV))
    def hue(a, b):
        return (H >= a) & (H <= b) & (S > 80) & (V > 80)
    cls = [V < 90,                      # 0 black
           hue(3, 18),                  # 1 orange
           hue(80, 95) | hue(100, 115), # 2 blue (+ cyan)
           hue(25, 38),                 # 3 yellow
           (V > 170) & (S < 70)]        # 4 white / pale shadow
    f = np.stack([cv2.GaussianBlur(c.astype(np.float32), (0, 0), 2.5) for c in cls])
    lab = f.argmax(0).astype(np.uint8)
    lab[f.max(0) < 0.05] = 4
    ys, xs = np.nonzero(lab != 4)
    return lab[ys.min():ys.max() + 1, xs.min():xs.max() + 1]          # cropped to the drawing


LAB = logo_labels()


def small_labels():
    """Robot + "ABC" only (2026-12-06, user: "a smaller logo ... with just ABC and the robot", 30 x 30 mm): the
    "Humanoid Robotics" text (right of the robot, below the letters) is blanked and the rest cropped."""
    h, w = LAB.shape
    L = LAB.copy()
    thr = int(0.385 * w)
    R = L[:, thr:]
    rows = np.nonzero((R == 0).sum(1) > 0.3 * R.shape[1])[0]      # the first full-width black row = top of the text
    text_top = rows.min() - int(0.06 * h)
    abc = R[:text_top].copy()
    ya, xa = np.nonzero(abc != 4)
    abc = abc[ya.min():ya.max() + 1, xa.min():xa.max() + 1]
    abc = cv2.resize(abc, None, fx=1.4, fy=1.4, interpolation=cv2.INTER_NEAREST)   # letters 1.4x
    rob = L[:, :thr]
    yr, xr = np.nonzero(rob != 4)
    rob = rob[yr.min():yr.max() + 1, : xr.max() + 1]
    gap = int(0.03 * w)
    out = np.full((max(rob.shape[0], abc.shape[0]), rob.shape[1] + gap + abc.shape[1]), 4, np.uint8)
    out[:rob.shape[0], :rob.shape[1]] = rob
    y0 = int(0.48 * rob.shape[0] - abc.shape[0] / 2)          # letters beside the robot's middle
    out[y0:y0 + abc.shape[0], rob.shape[1] + gap:] = abc
    return out


LAB_SMALL = small_labels()
ROBOT_W = int(0.385 * LAB.shape[1])               # robot's width in LAB_SMALL columns (it starts at column 0)


def place_logo(shape, width_mm, cx_mm, cy_mm, lab=None, min_fill=0.0):
    """Logo label masks on a canvas (rows, cols) at RES, logo width_mm wide centred at (cx, cy) mm (canvas coords:
    x right from the left edge, y down from the top edge)."""
    LAB_ = LAB if lab is None else lab
    h, w = LAB_.shape
    W = int(round(width_mm * RES)); Hh = int(round(W * h / w))
    out = {}
    for i, name in enumerate(("black", "orange", "blue", "yellow")):
        m = cv2.resize((LAB_ == i).astype(np.float32), (W, Hh), interpolation=cv2.INTER_AREA) > 0.5
        full = np.zeros(shape, bool)
        x0 = int(round(cx_mm * RES - W / 2)); y0 = int(round(cy_mm * RES - Hh / 2))
        full[y0:y0 + Hh, x0:x0 + W] = m
        out[name] = full
    # black lines at least ~0.5 mm: grow the black by one pixel into the fills
    grow = cv2.dilate(out["black"].astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    for n in ("orange", "blue", "yellow"):
        out[n] &= ~grow
        if min_fill:                    # fills narrower than min_fill mm cannot print: they become black
            k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (int(min_fill * RES) | 1,) * 2)
            keep = cv2.morphologyEx(out[n].astype(np.uint8), cv2.MORPH_OPEN, k).astype(bool)
            grow |= out[n] & ~keep
            out[n] = keep
    out["black"] = grow
    # right of the robot: the "ABC" letters and the i-dots (black in the black + gold set, for contrast)
    right = np.zeros(shape, bool); right[:, x0 + int((0.385 * LAB.shape[1] if lab is None else ROBOT_W) / w * W):] = True   # robot's right edge
    out["right"] = right
    return out, Hh / RES


# ---------------------------------------------------------------- 2-D helpers
def rounded_rect(shape, x0, y0, x1, y1, r):
    m = np.zeros(shape, np.uint8)
    p = lambda v: int(round(v * RES))
    cv2.rectangle(m, (p(x0 + r), p(y0)), (p(x1 - r), p(y1)), 1, -1)
    cv2.rectangle(m, (p(x0), p(y0 + r)), (p(x1), p(y1 - r)), 1, -1)
    for cx, cy in ((x0 + r, y0 + r), (x1 - r, y0 + r), (x0 + r, y1 - r), (x1 - r, y1 - r)):
        cv2.circle(m, (p(cx), p(cy)), p(r), 1, -1)
    return m.astype(bool)


def disc(shape, cx, cy, r):
    m = np.zeros(shape, np.uint8); cv2.circle(m, (int(round(cx * RES)), int(round(cy * RES))), int(round(r * RES)), 1, -1)
    return m.astype(bool)


def text_mask(shape, s, cap_mm, cx, cy, prop=FONT, mirror=False, max_w=None):
    """Text centred at (cx, cy) mm, cap height ~cap_mm (even-odd fill of the glyph outlines)."""
    tp = TextPath((0, 0), s, size=100, prop=prop)
    polys = tp.to_polygons()
    allp = np.vstack(polys)
    sc = cap_mm / 72.0                                   # Arial caps are ~72 % of the em
    wmm = (allp[:, 0].max() - allp[:, 0].min()) * sc
    if max_w and wmm > max_w:
        sc *= max_w / wmm
    mx = (allp[:, 0].max() + allp[:, 0].min()) / 2; my = (allp[:, 1].max() + allp[:, 1].min()) / 2
    m = np.zeros(shape, np.uint8)
    for p in polys:
        x = (p[:, 0] - mx) * sc * (-1 if mirror else 1) + cx
        y = -(p[:, 1] - my) * sc + cy
        one = np.zeros(shape, np.uint8)
        cv2.fillPoly(one, [np.round(np.c_[x, y] * RES * 16).astype(np.int32)], 1, lineType=cv2.LINE_8, shift=4)
        m ^= one
    return m.astype(bool)


def ring(mask, width_mm):
    n = max(1, int(round(width_mm * RES)))
    er = cv2.erode(mask.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * n + 1, 2 * n + 1)),
                   borderType=cv2.BORDER_CONSTANT, borderValue=0)      # the canvas edge counts as outside
    return mask & ~er.astype(bool)


def clean(m):
    """Drop specks under 0.3 mm and fill pinholes, so nothing unprintable is left."""
    k = np.ones((3, 3), np.uint8)
    m = cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_OPEN, k)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, k)
    n, lab, st, _ = cv2.connectedComponentsWithStats(m, 4)
    keep = np.zeros(n, bool); keep[1:] = st[1:, cv2.CC_STAT_AREA] >= (0.3 * RES) ** 2 * 2
    return keep[lab]


# ---------------------------------------------------------------- mesher
def runs(row):
    d = np.diff(np.r_[0, row.astype(np.int8), 0])
    return list(zip(np.nonzero(d == 1)[0], np.nonzero(d == -1)[0]))


def mesh_slabs(slabs, rows, cols):
    """slabs: list of (mask, z0, z1), z ascending, touching or apart. Returns triangles (n, 3, 3) in mm; world X = col,
    world Y = -row (picture up = +Y)."""
    planes = sorted({z for _, a, b in slabs for z in (a, b)})
    E = np.zeros((rows, cols), bool)
    below = {z: E for z in planes}; above = {z: E for z in planes}
    for m, a, b in slabs:
        above[a] = above[a] | m; below[b] = below[b] | m
    R = [[runs(m[r]) for r in range(rows)] for m, _, _ in slabs]
    # break points per plane and grid line y (0..rows): ends of every run of the slabs touching that plane, rows y-1, y
    bp = {}
    for z in planes:
        rr_b = [runs(below[z][r]) for r in range(rows)]; rr_a = [runs(above[z][r]) for r in range(rows)]
        for r in range(rows):
            # also cap runs (xor) -- their ends are ends of below/above runs, already included
            pts = set()
            for a, b in rr_b[r] + rr_a[r]:
                pts.add(a); pts.add(b)
            for y in (r, r + 1):
                bp.setdefault((z, y), set()).update(pts)
    bp = {k: np.array(sorted(v)) for k, v in bp.items()}
    tris, nrm = [], []
    def T(a, b, c, n):                          # winding fixed afterwards so the normal points along n
        tris.append((a, b, c)); nrm.append(n)
    W = lambda x, y, z: (x / RES, -y / RES, z)
    def pts_on(z, y, a, b):
        p = bp.get((z, y), np.array([]))
        p = p[(p >= a) & (p <= b)]
        return np.unique(np.r_[a, p, b])
    # caps
    for z in planes:
        up = below[z] & ~above[z]; dn = above[z] & ~below[z]
        for m, nz in ((up, 1), (dn, -1)):
            for r in range(rows):
                for a, b in runs(m[r]):
                    top = pts_on(z, r, a, b); bot = pts_on(z, r + 1, a, b)
                    poly = [W(x, r, z) for x in top] + [W(x, r + 1, z) for x in bot[::-1]]
                    c = np.mean(poly, axis=0)
                    for i in range(len(poly)):
                        p, q = np.array(poly[i], float), np.array(poly[(i + 1) % len(poly)], float)
                        if np.abs(q - p).sum() > 1e-9:
                            T(tuple(c), poly[i], poly[(i + 1) % len(poly)], (0, 0, nz))
    # walls
    for si, (m, z0, z1) in enumerate(slabs):
        for r in range(rows):
            for a, b in R[si][r]:                       # vertical walls at run ends
                for x, nx in ((a, -1), (b, 1)):
                    p = [W(x, r, z0), W(x, r + 1, z0), W(x, r + 1, z1), W(x, r, z1)]
                    T(p[0], p[1], p[2], (nx, 0, 0)); T(p[0], p[2], p[3], (nx, 0, 0))
        for y in range(rows + 1):                        # horizontal walls on grid line y
            above_row = m[y - 1] if y > 0 else np.zeros(cols, bool)
            below_row = m[y] if y < rows else np.zeros(cols, bool)
            for edge, ny in ((below_row & ~above_row, 1), (above_row & ~below_row, -1)):
                for a, b in runs(edge):
                    lo = pts_on(z0, y, a, b); hi = pts_on(z1, y, a, b)
                    i = j = 0
                    while i < len(lo) - 1 or j < len(hi) - 1:      # strip between the two point rows
                        if j >= len(hi) - 1 or (i < len(lo) - 1 and lo[i + 1] <= hi[j + 1]):
                            T(W(lo[i], y, z0), W(lo[i + 1], y, z0), W(hi[j], y, z1), (0, ny, 0)); i += 1
                        else:
                            T(W(lo[i], y, z0), W(hi[j + 1], y, z1), W(hi[j], y, z1), (0, ny, 0)); j += 1
    t = np.array(tris, float); n = np.array(nrm, float)
    flip = np.einsum("ij,ij->i", np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), n) < 0
    t[flip, 1], t[flip, 2] = t[flip, 2].copy(), t[flip, 1].copy()
    return t


def check_closed(t):
    v = np.round(t.reshape(-1, 3) * 1e5).astype(np.int64)
    _, idx = np.unique(v, axis=0, return_inverse=True); idx = idx.reshape(-1, 3)
    e = np.r_[idx[:, [0, 1]], idx[:, [1, 2]], idx[:, [2, 0]]]
    fw = {tuple(x) for x in e}
    bad = sum(1 for a, b in fw if (b, a) not in fw) + (len(e) - len(fw))
    vol = np.einsum("ij,ij->i", t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() / 6
    return bad, vol


def write_stl(path, t, name):
    t = t.astype(np.float32)
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    rec = np.zeros(len(t), dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]))
    rec["n"] = n; rec["v"] = t
    with open(path, "wb") as f:
        f.write(name.encode()[:80].ljust(80, b" ")); f.write(struct.pack("<I", len(t))); f.write(rec.tobytes())


# ---------------------------------------------------------------- items
def item_keychain():
    Wd, Ht = 66.0, 47.0                            # plate, mm; ring tab on the left
    shape = (int(Ht * RES) + 4, int((Wd + 10) * RES) + 4)
    ox = 10.0                                      # plate starts 10 mm in (tab sits left of it)
    plate = rounded_rect(shape, ox, 0, ox + Wd, Ht, 6.0) | rounded_rect(shape, 2.0, 4.0, ox + 8, 17.0, 6.5)
    hole = disc(shape, 7.5, 10.5, 2.6)             # 5.2 mm hole for a split ring
    plate &= ~hole
    logo, lh = place_logo(shape, 56.0, ox + Wd / 2, Ht / 2)
    rim = ring(plate, 1.4)
    back = (text_mask(shape, "TEAM AUTONOMOUS", 4.4, ox + Wd / 2, 13.0, mirror=True, max_w=54)
            | text_mask(shape, "BIPED CONTROLS", 4.4, ox + Wd / 2, 21.5, mirror=True, max_w=54)
            | text_mask(shape, "G02  \u00b7  ME 4723 CAPSTONE", 3.2, ox + Wd / 2, 30.5, prop=FONT_B, mirror=True, max_w=54)
            | text_mask(shape, "2026", 3.2, ox + Wd / 2, 37.0, prop=FONT_B, mirror=True))
    return dict(name="115-A ABC logo keychain", shape=shape, plate=plate, logo=logo, rim=rim, back=back & plate & ~ring(plate, 2.5),
                note=f"plate {Wd:.0f} x {Ht:.0f} mm + ring tab, logo 56 x {lh:.1f} mm")


def item_emblem():
    Wd, Ht = 120.0, 100.0
    shape = (int(Ht * RES) + 4, int(Wd * RES) + 4)
    plate = rounded_rect(shape, 0, 0, Wd, Ht, 9.0)
    logo, lh = place_logo(shape, 96.0, Wd / 2, 8.0 + 96.0 * LAB.shape[0] / LAB.shape[1] / 2)
    y = 8.0 + lh
    txt = (text_mask(shape, "TEAM AUTONOMOUS BIPED CONTROLS", 4.6, Wd / 2, y + 7.0, max_w=104)
           | text_mask(shape, "Inverted Pendulum Based Balancing Bipedal Robot", 3.8, Wd / 2, y + 14.5,
                       prop=FONT_B, max_w=104))
    logo["black"] = logo["black"] | txt
    rim = ring(plate, 2.0)
    back = (text_mask(shape, "ME 4723 CAPSTONE DESIGN", 6.0, Wd / 2, 36.0, mirror=True, max_w=96)
            | text_mask(shape, "TEAM ABC  \u00b7  G02  \u00b7  2026", 6.0, Wd / 2, 50.0, mirror=True, max_w=96)
            | text_mask(shape, "Thank you for judging", 5.0, Wd / 2, 66.0, prop=FONT_B, mirror=True, max_w=96))
    return dict(name="116-A ABC logo emblem", shape=shape, plate=plate, logo=logo, rim=rim, back=back & plate,
                note=f"plate {Wd:.0f} x {Ht:.0f} mm, logo 96 x {lh:.1f} mm; stands in two 117-A stands")


def item_stand(thick=Z_TOP):
    """Side profile of a desk stand (extruded 14 mm): a wedge with a slot leaning back 12 deg for the emblem."""
    L, Hs, depth = 40.0, 16.0, 10.0
    shape = (int((Hs + 2) * RES), int((L + 2) * RES))
    p = lambda pts: np.round(np.array(pts) * RES * 16).astype(np.int32)
    m = np.zeros(shape, np.uint8)
    # profile in canvas coords (y down): base on y = Hs+1
    yb = Hs + 1
    cv2.fillPoly(m, [p([(1, yb), (L + 1, yb), (L + 1, yb - 5), (26, yb - Hs), (12, yb - Hs), (1, yb - 6)])], 1, shift=4)
    a = np.radians(12); w = thick + 0.35                  # slot: emblem thickness + 0.35 clearance
    x0 = 16.0                                             # slot's front lower corner
    d = np.array([np.sin(a), -np.cos(a)]); nrm = np.array([np.cos(a), np.sin(a)])
    c0 = np.array([x0, yb - (Hs - depth)]); far = c0 + d * 40
    slot = [c0, c0 + nrm * w, far + nrm * w, far]
    cv2.fillPoly(m, [p(slot)], 0, shift=4)
    return m.astype(bool)


def item_small():
    """30 x 30 mm keychain tag: robot + ABC, black + gold (part 118-A)."""
    S = 30.0
    shape = (int(S * RES) + 4, int(S * RES) + 4)
    plate = rounded_rect(shape, 0, 0, S, S, 4.0)
    hole = disc(shape, 4.6, 4.6, 1.9)                  # 3.8 mm hole for a small split ring or a chain
    plate &= ~hole
    logo, lh = place_logo(shape, 26.0, 15.5, 17.6, lab=LAB_SMALL, min_fill=0.45)
    rim = ring(plate, 1.0)
    back = (text_mask(shape, "TEAM ABC", 3.6, S / 2, 11.5, mirror=True, max_w=22)
            | text_mask(shape, "G02", 3.6, S / 2, 17.0, mirror=True)
            | text_mask(shape, "2026", 3.0, S / 2, 22.5, prop=FONT_B, mirror=True))
    return dict(name="118-A ABC robot tag 30mm", shape=shape, plate=plate, logo=logo, rim=rim, back=back & plate,
                only=("black gold AMS",), note=f"plate 30 x 30 mm, logo 26 x {lh:.1f} mm")


def build(item):
    rows, cols = item["shape"]
    plate, logo, rim, back = item["plate"], item["logo"], item["rim"], item["back"]
    fills = {k: clean(v & plate & ~rim) for k, v in logo.items() if k != "right"}
    black = clean((fills["black"] | rim) & plate)
    for k in ("orange", "blue", "yellow"):
        fills[k] &= ~black
    under = plate & ~back
    colfill = fills["orange"] | fills["blue"] | fills["yellow"]
    letters = colfill & logo["right"]
    sets = {
        "4 colour": {
            "gold": [(under, 0, Z_ENGR), (plate, Z_ENGR, Z_BASE), (fills["yellow"], Z_BASE, Z_TOP)],
            "black": [(black, Z_BASE, Z_TOP)],
            "orange": [(fills["orange"], Z_BASE, Z_TOP)],
            "blue": [(fills["blue"], Z_BASE, Z_TOP)]},
        "2 colour": {
            # no AMS: one filament swap at z = Z_BASE, so nothing gold above it; the fills stay recessed gold
            "gold": [(under, 0, Z_ENGR), (plate, Z_ENGR, Z_BASE)],
            "black": [(black, Z_BASE, Z_TOP)]},
        "black gold AMS": {
            # AMS with black and gold only: the robot's fills raised in gold inside the black outlines, the ABC
            # letters and i-dots in black (gold on gold would only show as relief)
            "gold": [(under, 0, Z_ENGR), (plate, Z_ENGR, Z_BASE), (colfill & ~letters, Z_BASE, Z_TOP)],
            "black": [(black | letters, Z_BASE, Z_TOP)]}}
    res = {}
    for sname, bodies in sets.items():
        if item.get("only") and sname not in item["only"]:
            continue
        for col, slabs in bodies.items():
            slabs = [(m, a, b) for m, a, b in slabs if m.any()]
            t = mesh_slabs(slabs, rows, cols)
            bad, vol = check_closed(t)
            fn = f"{item['name']} {sname} - {col}.stl"
            write_stl(os.path.join(OUT, sname.replace(' ', '_'), fn), t, fn)
            res[f"{sname}/{col}"] = dict(file=fn, triangles=len(t), open_edges=bad, volume_cm3=round(vol / 1000, 2))
            print(f"  {fn}: {len(t)} tris, open edges {bad}, {vol / 1000:.2f} cm3", flush=True)
    preview(item, {"orange": fills["orange"], "blue": fills["blue"], "gold": fills["yellow"], "black": black}, "")
    preview(item, {"gold": colfill & ~letters, "black": black | letters}, " black gold")
    return res


def preview(item, raised, tag):
    """Top view in the print colours (raised: colour -> mask on the plate), and the back."""
    plate, back = item["plate"], item["back"]
    C = dict(gold=(56, 158, 212), black=(36, 33, 33), orange=(60, 130, 235), blue=(200, 95, 45), bg=(255, 255, 255))
    img = np.full(plate.shape + (3,), 255, np.uint8)
    img[plate] = (np.array(C["gold"]) * 0.82).astype(np.uint8)          # base, a shade darker (lower)
    for k, m in raised.items():
        img[m] = C[k]
    bk = np.full(plate.shape + (3,), 255, np.uint8)
    bk[plate] = C["gold"]; bk[back] = (np.array(C["gold"]) * 0.6).astype(np.uint8)
    bk = bk[:, ::-1]                                                     # seen from behind
    gap = np.full((plate.shape[0], 40, 3), 255, np.uint8)
    cv2.imwrite(os.path.join(OUT, item["name"] + tag + " preview.png"), np.hstack([img, gap, bk]))


if __name__ == "__main__":
    for d in ("4_colour", "2_colour", "black_gold_AMS"):
        os.makedirs(os.path.join(OUT, d), exist_ok=True)
    report = {}
    for it in (item_keychain(), item_emblem(), item_small()):
        print(it["name"], "-", it["note"], flush=True)
        report[it["name"]] = dict(note=it["note"], bodies=build(it))
    st = item_stand()
    t = mesh_slabs([(st, 0, 14.0)], *st.shape)
    bad, vol = check_closed(t)
    fn = "117-A emblem desk stand (print 2).stl"
    write_stl(os.path.join(OUT, fn), t, fn)
    report["117-A emblem desk stand"] = dict(file=fn, triangles=len(t), open_edges=bad, volume_cm3=round(vol / 1000, 2))
    cv2.imwrite(os.path.join(OUT, "117-A stand profile.png"), np.where(st, 40, 255).astype(np.uint8))
    print(fn, len(t), bad, vol / 1000)
    json.dump(report, open(os.path.join(OUT, "report.json"), "w"), indent=1)
