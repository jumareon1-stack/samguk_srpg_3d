"""geo.json → 월드맵 그림 두 장.
  assets/world/height.png  (r 높이 0..1, g 물(강·호수), b 땅)   — 3D 보기의 지형
  assets/world/map_2d.png  한지 위 먹으로 그린 고지도 바탕(지명·길·판도는 게임이 그 위에 그림) — 2D 보기
투영: data/world/geo.json 의 projection.  사용: python tools/world/bake_world.py [--preview]
"""
import json, math, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
geo = json.loads((ROOT / "data/world/geo.json").read_text(encoding="utf-8"))
PJ = geo.get("projection", {"lon0": 97.0, "lat0": 42.0, "sx": 40, "sy": 46})
W, H = geo.get("size", [1040, 966])
OUT = ROOT / "assets/world"
OUT.mkdir(parents=True, exist_ok=True)


def proj(lon, lat, k=1.0):
    return ((lon - PJ["lon0"]) * PJ["sx"] * k, (PJ["lat0"] - lat) * PJ["sy"] * k)


def pts(arr, k=1.0):
    return [proj(p[0], p[1], k) for p in arr]


def land_polygon(k):
    """coast runs north-east (Liaodong) → south-west (Jiaozhi); land lies west/north of it,
    so close the polygon through the bottom-left, left, top and right edges of the frame."""
    c = pts(geo["coast"], k)
    if c[0][1] > c[-1][1]:
        c = c[::-1]
    w, h = W * k, H * k
    return c + [(c[-1][0], h + 10), (-10, h + 10), (-10, -10), (w + 10, -10), (w + 10, c[0][1])]


def mask(k, polys, width=0, fill=255):
    im = Image.new("L", (int(W * k), int(H * k)), 0)
    d = ImageDraw.Draw(im)
    for p in polys:
        if len(p) > 2:
            d.polygon(p, fill=fill)
    return im


def blur(a, r):
    im = Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), dtype=np.float32) / 255


def fbm(shape, seed=7, octaves=5, base=24):
    rng = np.random.default_rng(seed)
    h, w = shape
    out = np.zeros(shape, np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        cell = max(2, base >> o)
        g = rng.random((h // cell + 2, w // cell + 2)).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((w + cell * 2, h + cell * 2), Image.BICUBIC)
        out += amp * (np.asarray(im, np.float32)[:h, :w] / 255)
        tot += amp
        amp *= 0.5
    return out / tot


WARP = None


def heightfield(k):
    """height 0..1, water 0..1, land 0/1 at k px per map unit."""
    w, h = int(W * k), int(H * k)
    land = np.asarray(mask(k, [land_polygon(k)] + [pts(i["pts"], k) for i in geo.get("islands", [])]), np.float32) / 255
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    global WARP
    WARP = fbm((h, w), seed=21, octaves=4, base=int(30 * k) or 2)
    hgt = np.zeros((h, w), np.float32)
    # ranges: gaussian ridge around each polyline
    for rg in geo.get("ranges", []):
        line = pts(rg["pts"], k)
        sig = max(4.0, rg.get("width", 0.6) * PJ["sx"] * k * 0.9)
        dist = np.full((h, w), 1e9, np.float32)
        x0 = max(0, int(min(p[0] for p in line) - sig * 4)); x1 = min(w, int(max(p[0] for p in line) + sig * 4))
        y0 = max(0, int(min(p[1] for p in line) - sig * 4)); y1 = min(h, int(max(p[1] for p in line) + sig * 4))
        if x1 <= x0 or y1 <= y0:
            continue
        X, Y = xx[y0:y1, x0:x1], yy[y0:y1, x0:x1]
        d = np.full(X.shape, 1e9, np.float32)
        for (ax, ay), (bx, by) in zip(line, line[1:]):
            vx, vy = bx - ax, by - ay
            L = vx * vx + vy * vy or 1.0
            t = np.clip(((X - ax) * vx + (Y - ay) * vy) / L, 0, 1)
            d = np.minimum(d, np.hypot(X - ax - t * vx, Y - ay - t * vy))
        wn = WARP[y0:y1, x0:x1] if WARP is not None else 0.5
        r = rg.get("height", 0.7) * np.exp(-(d / (sig * (0.6 + 0.8 * wn))) ** 2)
        hgt[y0:y1, x0:x1] = np.maximum(hgt[y0:y1, x0:x1], r)
    # highlands: blurred polygons
    for hl in geo.get("highlands", []):
        m = np.asarray(mask(k, [pts(hl["pts"], k)]), np.float32) / 255
        m = blur(m, 14 * k)
        m = np.clip((m - 0.25 + (WARP - 0.5) * 0.5) * 2.0, 0, 1)
        hgt = np.maximum(hgt, m * hl.get("height", 0.6) * (0.55 + 0.45 * WARP))
    # detail: ridged noise grows with height (mountains get crinkled), lowlands stay flat
    n = fbm((h, w), base=int(16 * k))
    ridge = 1 - np.abs(n * 2 - 1)
    hgt = hgt * (0.75 + 0.45 * ridge) + 0.03 * n
    hgt = np.clip(hgt, 0, 1) * land
    # water
    water = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(water)
    for rv in geo.get("rivers", []):
        wid = {1: 3.2, 2: 2.0, 3: 1.2}.get(rv.get("rank", 2), 1.5) * k
        d.line(pts(rv["pts"], k), fill=255, width=max(1, int(round(wid))), joint="curve")
    for lk in geo.get("lakes", []):
        d.polygon(pts(lk["pts"], k), fill=255)
    water = np.asarray(water, np.float32) / 255 * land
    # rivers cut valleys
    valley = blur(water, 5 * k)
    hgt = hgt * (1 - 0.7 * np.clip(valley * 3, 0, 1))
    return hgt, water, land


def bake_height():
    k = 0.5                       # 1 px = 2 map units → 520 x 483
    hgt, water, land = heightfield(k)
    hgt = blur(hgt, 1.2)              # no 8-bit terraces
    rgb = np.stack([hgt, water, land], -1)
    Image.fromarray((rgb * 255).astype(np.uint8), "RGB").save(OUT / "height.png")
    return hgt


def bake_2d():
    k = 3.0                       # 3 px per map unit → 3120 x 2898
    hgt, water, land = heightfield(k)
    h, w = hgt.shape
    paper = np.array([0.9, 0.86, 0.76], np.float32)
    ink = np.array([0.14, 0.11, 0.08], np.float32)
    n = fbm((h, w), seed=3, base=40)
    grain = fbm((h, w), seed=11, octaves=3, base=4)
    img = paper[None, None, :] * (0.94 + 0.08 * n[..., None] + 0.03 * grain[..., None])
    # sea: pale blue-grey wash with brushed ripples
    sea = np.array([0.72, 0.75, 0.72], np.float32)
    seamix = (1 - land)[..., None] * (0.75 + 0.2 * n[..., None])
    img = img * (1 - seamix) + sea * seamix
    # hill-shade in ink: light from the NW
    gy, gx = np.gradient(hgt * 60)
    shade = np.clip((gx + gy) * 0.5, -1, 1)
    relief = np.clip(hgt * 1.1, 0, 1)
    dark = np.clip(relief * 0.35 + np.clip(shade, 0, 1) * 0.35 * np.clip(relief * 4, 0, 1), 0, 0.6)
    dark *= 0.8 + 0.4 * grain
    img = img * (1 - dark[..., None]) + ink * dark[..., None]
    # water in indigo ink
    wcol = np.array([0.3, 0.38, 0.42], np.float32)
    wm = np.clip(water * 1.2, 0, 1)[..., None]
    img = img * (1 - wm) + wcol * wm
    out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB")
    _peaks(out, hgt, land, k)
    dr = ImageDraw.Draw(out, "RGBA")
    # coastline: a firm stroke and a faint echo line offshore
    coast = pts(geo["coast"], k)
    dr.line(coast, fill=(36, 28, 20, 255), width=7, joint="curve")
    for isl in geo.get("islands", []):
        p = pts(isl["pts"], k)
        dr.line(p + [p[0]], fill=(36, 28, 20, 255), width=5, joint="curve")
    for lk in geo.get("lakes", []):
        p = pts(lk["pts"], k)
        dr.line(p + [p[0]], fill=(36, 40, 44, 230), width=4, joint="curve")
    # province borders: dashed vermilion
    for pv in geo.get("provinces", []):
        p = pts(pv["pts"], k)
        p = p + [p[0]]
        for (ax, ay), (bx, by) in zip(p, p[1:]):
            L = math.hypot(bx - ax, by - ay)
            steps = max(1, int(L / 26))
            for i in range(0, steps, 2):
                t0, t1 = i / steps, min(1, (i + 1) / steps)
                dr.line([(ax + (bx - ax) * t0, ay + (by - ay) * t0), (ax + (bx - ax) * t1, ay + (by - ay) * t1)],
                        fill=(140, 50, 35, 120), width=5)
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/simsun.ttc", 120)
    except OSError:
        font = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 150)
    for pv in geo.get("provinces", []):
        lb = pv.get("label")
        if lb:
            x, y = proj(lb[0], lb[1], k)
            dr.text((x, y), pv.get("hanja", pv["name"]), font=font, fill=(140, 50, 35, 45), anchor="mm")
    small = ImageFont.truetype(font.path, 70)
    for rv in geo.get("rivers", []):
        if rv.get("rank", 2) <= 2 and len(rv["pts"]) > 4:
            m = rv["pts"][len(rv["pts"]) // 2]
            x, y = proj(m[0], m[1], k)
            dr.text((x + 30, y - 50), rv.get("hanja", ""), font=small, fill=(40, 60, 70, 150), anchor="mm")
    out = out.filter(ImageFilter.GaussianBlur(0.6))
    out.save(OUT / "map_2d.png", optimize=True)
    return out


def _peaks(out, hgt, land, k):
    """ink-wash peaks: scattered where the height field is high, bigger where higher, drawn back to front."""
    rng = np.random.default_rng(5)
    h, w = hgt.shape
    layer = Image.new("RGBA", out.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    step = int(9 * k)
    cand = []
    for y in range(0, h, step):
        for x in range(0, w, step):
            jx, jy = x + rng.integers(0, step), y + rng.integers(0, step)
            if jx >= w or jy >= h:
                continue
            v = hgt[jy, jx]
            if v > 0.22 and land[jy, jx] > 0.5 and rng.random() < (v - 0.15) * (1.3 if v < 0.6 else 0.7):
                cand.append((jy, jx, v))
    cand.sort()
    for y, x, v in cand:
        s = (6 + 16 * v) * k * rng.uniform(0.75, 1.25)
        hh = s * rng.uniform(0.9, 1.4)
        tip = (x + rng.uniform(-0.15, 0.15) * s, y - hh)
        left, right = (x - s, y), (x + s * rng.uniform(0.8, 1.1), y)
        tone = int(120 - 70 * v)
        d.polygon([left, tip, right], fill=(tone + 90, tone + 84, tone + 70, 235))
        # shadow side (east) washed darker, ink contour on the lit side
        mid = (x + rng.uniform(-0.1, 0.25) * s, y)
        d.polygon([tip, right, mid], fill=(tone, tone - 4, tone - 10, 150))
        d.line([left, tip, right], fill=(30, 24, 18, 230), width=max(2, int(1.1 * k)))
    out.alpha_composite(layer) if out.mode == "RGBA" else out.paste(layer, (0, 0), layer)


if __name__ == "__main__":
    bake_height()
    im = bake_2d()
    if "--preview" in sys.argv:
        im.resize((1040, 966)).save(sys.argv[sys.argv.index("--preview") + 1])
    print("baked", OUT)
