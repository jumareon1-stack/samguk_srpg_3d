# -*- coding: utf-8 -*-
"""Field blocks: build big battlefields from 8x8 blocks that join seamlessly.

A map is drawn as a coarse block layout (one letter per 8x8 block):
    S sea   C coast   P plains   V village/fields   F forest   R river lowland
    H hills   M mountains   K canyon (mountains cut by a pass)
Each block type sets targets at its centre (elevation, land use). Every tile interpolates the
targets of the surrounding block centres and adds world-space noise, so coastlines, foothills and
field patches run smoothly across block seams instead of following the block grid. Rivers, roads
and canyon passes are splines in tile coordinates, carved on top; their banks get their own
textures (reeds, sand, shingle), as do the shores (beach, shingle, rocky shore, tidal flat).

    python tools/field_blocks.py            -> data/maps/great_field.json + art_tests/blocks/*.png
"""
import json
import math
import os
import random

B = 8                                       # tiles per block
LEGEND = {"~": ["sea", -0.3], "w": ["river", -0.3], "b": ["sand", 0.0], "p": ["shingle", 0.0],
          "k": ["rocky_shore", 0.05], "u": ["tidal_flat", 0.0], "m": ["reed_bank", 0.0], "g": ["grass", 0.0],
          "q": ["meadow", 0.0], "f": ["field", 0.0], "y": ["paddy", 0.0], "F": ["forest", 0.0],
          "h": ["hill", 0.3], "H": ["hill_high", 0.6], "x": ["scree", 0.45], "M": ["mountain", 0.9],
          "e": ["road", 0.0], "v": ["village", 0.0], "r": ["road", 0.3], "T": ["thicket", 0.0],
          # 동산 (grassy knoll: slope, crown) and 대지 (plateau with sheer cliff edges, reached by a ramp)
          "o": ["knoll", 0.32], "O": ["knoll_top", 0.78], "D": ["plateau", 1.45], "d": ["ramp", 0.8], "j": ["ramp", 0.3]}
# block type -> elevation target and land-use weights (field, paddy, meadow, forest, village)
TYPES = {
    "S": {"elev": -1.0},
    "C": {"elev": -0.28, "use": {"q": 1.0, "g": 1.0, "f": 0.3}},
    "P": {"elev": 0.05, "use": {"g": 1.0, "q": 0.8, "f": 0.6, "F": 0.25}},
    "V": {"elev": 0.05, "use": {"f": 0.8, "y": 0.9, "v": 0.9, "g": 0.4}},
    "F": {"elev": 0.12, "use": {"F": 1.6, "g": 0.4, "q": 0.3}},
    "R": {"elev": 0.0, "use": {"y": 1.2, "q": 0.6, "m": 0.25, "g": 0.3}},
    "H": {"elev": 0.48, "use": {"g": 0.6, "F": 0.6, "q": 0.4}},
    "M": {"elev": 1.0, "use": {"F": 0.6, "g": 0.2}},
    "K": {"elev": 0.95, "use": {"F": 0.3, "g": 0.2}},
    "G": {"elev": 0.1, "use": {"q": 1.3, "g": 1.0, "F": 0.05}},          # 대초원: open grassland
    "T": {"elev": 0.12, "use": {"F": 3.0, "g": 0.2}},                    # deep forest
    "L": {"elev": -0.9},                                                  # lake (inland water)
}
NAMES = {"G": "초원", "T": "깊은 숲", "L": "호수", "S": "바다", "C": "해안", "P": "들판", "V": "마을·논밭", "F": "숲", "R": "강 저지대", "H": "구릉",
         "M": "산맥", "K": "협곡"}


class Noise:
    """Small value noise (smooth), deterministic, no dependencies."""

    def __init__(self, seed):
        r = random.Random(seed)
        self.p = [r.random() for _ in range(4096)]

    def _h(self, i, j):
        return self.p[(i * 73856093 ^ j * 19349663) & 4095]

    def __call__(self, x, y):
        i, j = math.floor(x), math.floor(y)
        fx, fy = x - i, y - j
        sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a = self._h(i, j) + (self._h(i + 1, j) - self._h(i, j)) * sx
        b = self._h(i, j + 1) + (self._h(i + 1, j + 1) - self._h(i, j + 1)) * sx
        return a + (b - a) * sy

    def fbm(self, x, y, o=3):
        s, a, f, n = 0.0, 1.0, 1.0, 0.0
        for _ in range(o):
            s += a * self(x * f, y * f)
            n += a
            a *= 0.5
            f *= 2.0
        return s / n


def spline(pts, step=0.25):
    """Catmull-Rom through pts -> dense list of (x, y)."""
    out = []
    P = [pts[0]] + pts + [pts[-1]]
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        n = max(int(math.dist(p1, p2) / step), 1)
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[d]) + (-p0[d] + p2[d]) * t + (2 * p0[d] - 5 * p1[d] + 4 * p2[d] - p3[d]) * t2
                                    + (-p0[d] + 3 * p1[d] - 3 * p2[d] + p3[d]) * t3) for d in (0, 1)))
    out.append(pts[-1])
    return out


def build(layout, rivers=(), roads=(), passes=(), seed=1):
    bh, bw = len(layout), len(layout[0])
    W, H = bw * B, bh * B
    n1, n2, n3 = Noise(seed), Noise(seed + 1), Noise(seed + 2)

    def target(x, y):
        # bilinear over block centres (clamped)
        fx, fy = (x + 0.5) / B - 0.5, (y + 0.5) / B - 0.5
        i0, j0 = math.floor(fx), math.floor(fy)
        tx, ty = fx - i0, fy - j0
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        e, use = 0.0, {}
        for di, dj, w in ((0, 0, (1 - tx) * (1 - ty)), (1, 0, tx * (1 - ty)), (0, 1, (1 - tx) * ty), (1, 1, tx * ty)):
            t = TYPES[layout[min(max(j0 + dj, 0), bh - 1)][min(max(i0 + di, 0), bw - 1)]]
            e += w * t["elev"]
            for k, v in t.get("use", {}).items():
                use[k] = use.get(k, 0.0) + w * v
        return e, use

    g = [[None] * W for _ in range(H)]
    elev = [[0.0] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            e, use = target(x, y)
            e += (n1.fbm(x * 0.07, y * 0.07) - 0.5) * 0.55 + (n2(x * 0.3, y * 0.3) - 0.5) * 0.12
            elev[y][x] = e
            if e < -0.42:
                t = "~"
            elif e < -0.24:
                # shore texture changes along the coast
                z = n3.fbm(x * 0.05 + 3.1, y * 0.05)
                t = "b" if z < 0.42 else ("p" if z < 0.52 else ("k" if z < 0.6 else "u"))
            elif e > 0.86:
                t = "M"
            elif e > 0.74:
                t = "x" if n2(x * 0.25 + 7, y * 0.25) > 0.62 else "H"
            elif e > 0.56:
                t = "H"
            elif e > 0.34:
                t = "h"
            else:
                best, bv = "g", -1.0
                for k, v in use.items():
                    s = v * (0.35 + n3(x * 0.2 + ord(k) * 7.3, y * 0.2 + ord(k) * 3.1) + 0.5 * n2(x * 0.5 + ord(k), y * 0.5))
                    if s > bv:
                        best, bv = k, s
                t = best if best != "m" else "q"
            g[y][x] = t

    def carve(path, width, kind):
        pts = spline(path)
        L = len(pts)
        for idx, (px, py) in enumerate(pts):
            w = width(idx / max(L - 1, 1)) if callable(width) else width
            # meander: push sideways by noise
            r = int(math.ceil(w + 2))
            for y in range(int(py) - r, int(py) + r + 1):
                for x in range(int(px) - r, int(px) + r + 1):
                    if not (0 <= x < W and 0 <= y < H):
                        continue
                    d = math.hypot(x + 0.5 - px, y + 0.5 - py)
                    if kind == "river":
                        if d <= w:
                            g[y][x] = "w"
                        elif d <= w + 1.3 and g[y][x] not in "w~":
                            z = n3(x * 0.2 + 5, y * 0.2)
                            g[y][x] = "m" if z < 0.45 else ("b" if z < 0.62 else ("p" if z < 0.75 else g[y][x]))
                    elif kind == "road":
                        if d <= w and g[y][x] not in "w~M":
                            g[y][x] = "r" if g[y][x] in "hHx" else "e"
                    elif kind == "pass":
                        if d <= w:
                            g[y][x] = "e"
                        elif d <= w + 1.0 and g[y][x] == "M":
                            g[y][x] = "x" if n2(x * 0.5, y * 0.5) > 0.5 else "H"

    for r in rivers:
        carve(r["path"], (lambda a, b: (lambda t: a + (b - a) * t))(*r["width"]), "river")
    for p_ in passes:
        carve(p_, 1.1, "pass")
    for rd in roads:
        carve(rd, 0.6, "road")
    return g, elev


def add_features(g, knolls=(), plateaus=(), seed=5):
    """Stamp 동산 and 대지 onto a built grid.

    knolls: (cx, cy, r) — a rounded grassy mound (crown 'O' inside r*0.5, slope 'o' to r).
    plateaus: (cx, cy, r, (dx, dy)) — an irregular raised table 'D' with sheer cliff edges; a two-step
    ramp ('d' then 'j') runs out from its rim in direction (dx, dy) so it can be climbed there only.
    Water, mountains, roads are left alone."""
    H, W = len(g), len(g[0])
    n = Noise(seed)
    keep = set("w~Mer")
    for (cx, cy, r) in knolls:
        for y in range(int(cy - r - 2), int(cy + r + 3)):
            for x in range(int(cx - r - 2), int(cx + r + 3)):
                if not (0 <= x < W and 0 <= y < H) or g[y][x] in keep:
                    continue
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy) / (r * (0.8 + 0.4 * n(x * 0.4, y * 0.4)))
                if d < 0.5:
                    g[y][x] = "O"
                elif d < 1.0:
                    g[y][x] = "o"
    for (cx, cy, r, (dx, dy)) in plateaus:
        for y in range(int(cy - r - 3), int(cy + r + 4)):
            for x in range(int(cx - r - 3), int(cx + r + 4)):
                if not (0 <= x < W and 0 <= y < H) or g[y][x] in keep:
                    continue
                a = math.atan2(y + 0.5 - cy, x + 0.5 - cx)
                rr = r * (0.75 + 0.45 * n(math.cos(a) * 2 + 9, math.sin(a) * 2 + 9))
                if math.hypot(x + 0.5 - cx, y + 0.5 - cy) < rr:
                    g[y][x] = "D"
        # ramp: walk out from the centre until past the rim, then lay 'd', 'j' (two tiles wide)
        x, y = cx, cy
        while 0 <= int(x) < W and 0 <= int(y) < H and g[int(y)][int(x)] == "D":
            x += dx
            y += dy
        for k, t in enumerate(("d", "j")):
            for w in (0, 1):
                xx, yy = int(x + dx * k + (w if dy else 0)), int(y + dy * k + (w if dx else 0))
                if 0 <= xx < W and 0 <= yy < H and g[yy][xx] not in "w~M":
                    g[yy][xx] = t
    return g


def structures_for(g, seed=3):
    """Bridges where roads cross rivers, houses in villages, docks and boats on the coast, reeds."""
    rnd = random.Random(seed)
    H, W = len(g), len(g[0])
    S, occ = [], set()

    def add(kind, c, r, **kw):
        if (c, r) in occ:
            return
        occ.add((c, r))
        d = {"kind": kind, "cell": [c, r]}
        d.update(kw)
        S.append(d)

    for y in range(H):
        for x in range(W):
            t = g[y][x]
            nb = [g[y + dy][x + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if 0 <= x + dx < W and 0 <= y + dy < H]
            if t == "w" and sum(1 for n in nb if n in "er") >= 1 and sum(1 for n in nb if n == "w") >= 1:
                horiz = (x > 0 and g[y][x - 1] in "erw") and (x < W - 1 and g[y][x + 1] in "erw")
                add("stone_bridge" if (x // 8 + y // 8) % 2 else "bridge", x, y, rot=90 if not horiz else 0)
            elif t == "v" and rnd.random() < 0.55:
                add("house", x, y)
            elif t == "m" and rnd.random() < 0.3:
                add("reeds", x, y)
            elif t == "b" and "~" in nb and rnd.random() < 0.06:
                add("boat", x, y)
            elif t == "y" and rnd.random() < 0.015:
                add("scarecrow", x, y)
            elif t == "f" and rnd.random() < 0.012:
                add("hay", x, y)
            elif t == "h" and rnd.random() < 0.006:
                add("boulder_big", x, y)
    # bridges must span the whole crossing: extend along the road direction
    return S


def preview(g, path, scale=6):
    from PIL import Image
    COL = {"~": (52, 70, 82), "w": (60, 82, 96), "b": (214, 190, 140), "p": (170, 166, 156), "k": (110, 108, 100),
           "u": (120, 110, 92), "m": (110, 120, 95), "g": (128, 136, 104), "q": (150, 160, 120), "f": (190, 165, 100),
           "y": (120, 150, 120), "F": (70, 90, 66), "h": (110, 108, 90), "H": (86, 84, 72), "x": (140, 136, 126),
           "M": (45, 44, 40), "T": (30, 52, 34), "e": (190, 170, 130), "v": (200, 196, 184), "r": (170, 150, 116),
           "o": (150, 170, 110), "O": (170, 190, 120), "D": (180, 150, 90), "d": (200, 120, 80), "j": (220, 150, 110)}
    H, W = len(g), len(g[0])
    im = Image.new("RGB", (W * scale, H * scale))
    px = im.load()
    for y in range(H):
        for x in range(W):
            for i in range(scale):
                for j in range(scale):
                    px[x * scale + i, y * scale + j] = COL[g[y][x]]
    im.save(path)


if __name__ == "__main__":
    ROOT = os.path.join(os.path.dirname(__file__), "..")
    # 12 x 9 blocks = 96 x 72 tiles: mountains and a canyon pass in the north, hills, a river running
    # south-east through plains and village fields to a sea with beaches, rocky points and tidal flats
    layout = ["MMMKMMMMMHHM",
              "MHHKHHMMHHHH",
              "HHPPPHHFFHPP",
              "FPPVPRRPPPVP",
              "FPPPRRPPVVPP",
              "PVPRRPPFFPPC",
              "PPRRPPVPPPCC",
              "CCRCPPPPCCCS",
              "SSSSCCCCSSSS"]
    rivers = [{"path": [(52, -2), (50, 8), (46, 18), (44, 26), (38, 32), (32, 40), (26, 46), (20, 52), (18, 60), (20, 66), (22, 74)],
               "width": (0.8, 2.6)},
              {"path": [(98, 30), (88, 34), (78, 36), (68, 33), (58, 31), (44, 26)], "width": (0.6, 1.2)}]
    passes = [[(28, -1), (28, 6), (30, 12), (27, 18)]]
    roads = [[(27, 18), (30, 28), (40, 36), (52, 42), (66, 44), (76, 50), (86, 56)],
             [(52, 42), (48, 50), (40, 56), (30, 62), (14, 60)],
             [(66, 44), (70, 30), (80, 20), (90, 18)]]
    g, elev = build(layout, rivers, roads, passes, seed=11)
    # 동산 scattered on the plains, two cliff-edged plateaus (one by the river, one in the hills)
    add_features(g, knolls=[(60, 52, 3.2), (36, 46, 2.6), (72, 62, 2.8), (12, 34, 3.0), (86, 44, 2.4)],
                 plateaus=[(56, 22, 4.5, (0, 1)), (16, 42, 3.8, (1, 0))])
    S = structures_for(g)
    H, W = len(g), len(g[0])

    def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
        d = {"id": i, "name": name, "side": side, "glb": glb, "tile": [c, r], "yaw": 3.1416 if side == "player" else 0.0,
             "move": move, "hp": hp, "atk": atk}
        d.update(kw)
        return d

    def free(c, r):
        for dc in range(0, 12):
            for cc, rr in ((c + dc, r), (c - dc, r), (c, r + dc), (c, r - dc)):
                if 0 <= cc < W and 0 <= rr < H and LEGEND[g[rr][cc]][0] not in ("sea", "river", "mountain") \
                        and not any(s["cell"] == [cc, rr] for s in S):
                    return cc, rr
        raise SystemExit("no free cell near %s" % ((c, r),))

    taken = set()

    def spot(c, r):
        cc, rr = free(c, r)
        while (cc, rr) in taken:
            cc, rr = free(cc + 1, rr)
        taken.add((cc, rr))
        return [cc, rr]

    units = []
    for i, (n, glb, dc, kw) in enumerate((("조조", "unit_caocao.glb", 0, {}), ("하후돈", "unit_xiahoudun.glb", 1, {}),
                                          ("관우", "unit_guanyu.glb", 2, {}), ("하후연", "unit_xiahoudun.glb", 3, {"range": 2}))):
        c, r = spot(78 + dc, 52)
        units.append(U("p%d" % i, n, "player", glb, c, r, 150, 36, **kw))
    k = 0
    for (c0, r0, n) in ((50, 42, 3), (40, 36, 3), (30, 28, 2), (28, 16, 2), (20, 56, 2)):
        for j in range(n):
            c, r = spot(c0 + j, r0)
            units.append(U("e%d" % k, "황건적", "enemy", "unit_yellowturban.glb", c, r, 70, 22, move=4))
            k += 1
    c, r = spot(28, 10)
    units.append(U("e%d" % k, "황건 두목", "enemy", "unit_yellowturban.glb", c, r, 160, 30, boss=True))

    m = {"_doc": "필드 블럭(8x8)으로 조립한 거대 필드: 북쪽 산맥과 협곡 관도, 구릉, 남동으로 흐르는 강과 지류, 들판·마을·논, "
                 "모래사장·자갈·갯바위·갯벌이 바뀌는 해안. tools/field_blocks.py 의 layout 한 글자 = 블럭 하나.",
         "name": "대평원 — 산맥에서 바다까지", "cols": W, "rows": H, "tile_size": 1.0, "origin": [0, 0, 0],
         "backdrop": "grand_plains_mountains", "objective": "협곡 관도 위의 황건 두목 격파",
         "camera": {"focus": [44, 38], "zoom": 34}, "block_layout": layout, "streaming": {"chunk": 16, "radius": 46},
         "field": {"legend": LEGEND, "rows": ["".join(r) for r in g]}, "structures": S, "units": units}
    json.dump(m, open(os.path.join(ROOT, "data", "maps", "great_field.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    os.makedirs(os.path.join(ROOT, "art_tests", "blocks"), exist_ok=True)
    preview(g, os.path.join(ROOT, "art_tests", "blocks", "great_field_plan.png"))
    print("map", W, "x", H, "structures", len(S), "units", len(units))
