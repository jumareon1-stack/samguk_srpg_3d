"""2D 전국지도를 층으로 굽는다 — 게임(world_view_2d.gd)이 차례로 겹쳐 그린다.
  assets/world/2d/base.png     바탕: 청록산수 그림 (--art: Nano Banana 가 그린 그림을 타일로 다시 그려 이은 고해상도판,
                               tools/world/art_base_hi.png; KB px/지도 단위). 그림이 없으면 한지와 은은한 채색.
  assets/world/2d/water.png    물: 강(물길 따라 굵어지는 옅은 쪽빛 붓선)·호수
  assets/world/2d/coast.png    해안선: 가는 먹선과 바다 쪽 물결 선
  assets/world/2d/borders.png  주 경계선 (옅은 황갈색 점선)
  assets/world/2d/names.png    주·나라·강 이름 (해서체, 옅게)
  (예전의 산 도장 층 terrain.png 는 그림의 산과 겹쳐서 없앴다; --peaks 를 주면 다시 굽는다)
사용:
  python tools/world/bake_layers.py --control out.png     이미지 엔진에 넣을 밑그림 (선·글씨 없음)
  python tools/world/bake_layers.py [--art art.png] [--peaks sheet.png] [--preview out.png]
"""
import math, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
import bake_world as B   # noqa: E402  (geo, proj, pts, heightfield, fbm, blur ...)

K = 2.0                                     # 2 px per map unit (overlay layers)
KB = 3.0                                    # base painting: 3 px per map unit (crisp when zoomed in)
DENSITY = float(sys.argv[sys.argv.index("--density") + 1]) if "--density" in sys.argv else 0.55
OUT = B.ROOT / "assets/world/2d"
PAPER = np.array([0.9, 0.86, 0.76], np.float32)
INK = (36, 28, 20)


def arg(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def size(k=K):
    return int(B.W * k), int(B.H * k)


def control(path, k=1.0):
    """plain picture for img2img: paper land, grey-blue sea, soft relief, rivers — no lines, no text."""
    hgt, water, land = B.heightfield(k)
    n = B.fbm(hgt.shape, seed=3, base=int(40 * k))
    img = PAPER[None, None] * (0.95 + 0.06 * n[..., None])
    sea = np.array([0.66, 0.72, 0.72], np.float32)
    img = img * land[..., None] + sea * (1 - land[..., None])
    gy, gx = np.gradient(hgt * 60)
    shade = np.clip((gx + gy) * 0.5, -1, 1)
    dark = np.clip(hgt * 0.45 + np.clip(shade, 0, 1) * 0.3, 0, 0.6)
    green = np.array([0.55, 0.6, 0.5], np.float32)
    img = img * (1 - dark[..., None]) + green * 0.6 * dark[..., None]
    # rivers stay out of the control: the water layer draws them crisply on top
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(path)


def base(hgt, water, land, art=None):
    w, h = size()
    if art:
        w, h = size(KB)
        im = Image.open(art).convert("RGB").resize((w, h), Image.LANCZOS)
        return im
    n = B.fbm((h, w), seed=3, base=int(40 * K))
    grain = B.fbm((h, w), seed=11, octaves=3, base=4)
    img = PAPER[None, None] * (0.94 + 0.08 * n[..., None] + 0.03 * grain[..., None])
    sea = np.array([0.74, 0.77, 0.74], np.float32)
    m = (1 - land)[..., None] * (0.75 + 0.2 * n[..., None])
    img = img * (1 - m) + sea * m
    gy, gx = np.gradient(hgt * 60)
    shade = np.clip((gx + gy) * 0.5, 0, 1)
    dark = np.clip(hgt * 0.22 + shade * 0.18, 0, 0.35)
    img = img * (1 - dark[..., None]) + np.array([0.42, 0.45, 0.38]) * dark[..., None]
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))


def _sheet_stamps(path):
    """cut an ink-mountain sheet (dark peaks on light paper) into RGBA stamps."""
    sh = Image.open(path).convert("RGB")
    a = np.asarray(sh, np.float32) / 255
    lum = a.mean(-1)
    bg = np.median(lum)
    alpha = np.clip((bg - lum) / max(bg - lum.min(), 0.05) * 1.6, 0, 1)
    mask = alpha > 0.12
    # connected blobs by a coarse grid scan (the sheet is laid out in rows of separate peaks)
    from collections import deque
    h, w = mask.shape
    seen = np.zeros_like(mask)
    stamps = []
    small = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))
    sm = np.asarray(small) > 0
    for y in range(0, h, 3):
        for x in range(0, w, 3):
            if sm[y, x] and not seen[y, x]:
                q = deque([(y, x)]); seen[y, x] = True
                x0 = x1 = x; y0 = y1 = y
                while q:
                    cy, cx = q.popleft()
                    x0, x1, y0, y1 = min(x0, cx), max(x1, cx), min(y0, cy), max(y1, cy)
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < h and 0 <= nx < w and sm[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True; q.append((ny, nx))
                if (x1 - x0) > w * 0.04 and (y1 - y0) > h * 0.04 and (x1 - x0) < w * 0.6:
                    rgba = np.dstack([a[y0:y1, x0:x1], alpha[y0:y1, x0:x1]])
                    stamps.append(Image.fromarray((rgba * 255).astype(np.uint8), "RGBA"))
    return stamps


def terrain(hgt, land, sheet=None, strength=0.6):
    """mountains as ink stamps where the height field is high (bigger where higher), drawn back to front."""
    w, h = size()
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    rng = np.random.default_rng(5)
    stamps = _sheet_stamps(sheet) if sheet else []
    step = int((12 if stamps else 9) * K)          # stamps are bigger: fewer of them
    cand = []
    for y in range(0, h, step):
        for x in range(0, w, step):
            jx, jy = x + rng.integers(0, step), y + rng.integers(0, step)
            if jx >= w or jy >= h:
                continue
            v = hgt[jy, jx]
            if v > 0.22 and land[jy, jx] > 0.5 and rng.random() < (v - 0.15) * (1.3 if v < 0.6 else 0.7) * DENSITY:
                cand.append((jy, jx, v))
    cand.sort()
    d = ImageDraw.Draw(layer)
    for y, x, v in cand:
        s = (6 + 16 * v) * K * rng.uniform(0.75, 1.25)
        if stamps:
            st = stamps[rng.integers(0, len(stamps))]
            sw = int(s * 2.3)
            sh = max(2, int(st.height * sw / st.width))
            st = st.resize((sw, sh), Image.LANCZOS)
            if rng.random() < 0.5:
                st = st.transpose(Image.FLIP_LEFT_RIGHT)
            layer.alpha_composite(st, (int(x - sw / 2), int(y - sh)))
        else:
            hh = s * rng.uniform(0.9, 1.4)
            tip = (x + rng.uniform(-0.15, 0.15) * s, y - hh)
            left, right = (x - s, y), (x + s * rng.uniform(0.8, 1.1), y)
            tone = int(120 - 70 * v)
            d.polygon([left, tip, right], fill=(tone + 90, tone + 84, tone + 70, 235))
            mid = (x + rng.uniform(-0.1, 0.25) * s, y)
            d.polygon([tip, right, mid], fill=(tone, tone - 4, tone - 10, 150))
            d.line([left, tip, right], fill=(30, 24, 18, 230), width=max(2, int(1.1 * K)))
    # deserts: sparse ink dots
    for ds in B.geo.get("deserts", []):
        poly = B.pts(ds["pts"], K)
        m = Image.new("L", (w, h), 0)
        ImageDraw.Draw(m).polygon(poly, fill=255)
        mm = np.asarray(m) > 0
        ys, xs = np.nonzero(mm[::7, ::7])
        for yy, xx in zip(ys * 7, xs * 7):
            if rng.random() < 0.12:
                r = rng.uniform(0.6, 1.4) * K
                d.ellipse([xx - r, yy - r, xx + r, yy + r], fill=(120, 96, 60, 120))
    # 은은하게: the whole layer at reduced strength
    a = np.asarray(layer).copy()
    a[..., 3] = (a[..., 3] * strength).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def _tapered(d, p, w0, w1, col, ss):
    """a brush stroke along p whose width grows from w0 (source) to w1 (mouth); drawn at ss x."""
    L = [0.0]
    for (ax, ay), (bx, by) in zip(p, p[1:]):
        L.append(L[-1] + math.hypot(bx - ax, by - ay))
    tot = L[-1] or 1.0
    for i, ((ax, ay), (bx, by)) in enumerate(zip(p, p[1:])):
        seg = max(1, int(math.hypot(bx - ax, by - ay) / (0.6 * ss)))
        for j in range(seg + 1):
            t = j / seg
            x, y = ax + (bx - ax) * t, ay + (by - ay) * t
            f = (L[i] + (L[i + 1] - L[i]) * t) / tot
            r = (w0 + (w1 - w0) * f ** 0.7) * 0.5
            d.ellipse([x - r, y - r, x + r, y + r], fill=col)


def _smooth(p, it=2):
    """Chaikin corner cutting: polyline corners become brush curves."""
    for _ in range(it):
        q = [p[0]]
        for (ax, ay), (bx, by) in zip(p, p[1:]):
            q += [(ax * 0.75 + bx * 0.25, ay * 0.75 + by * 0.25), (ax * 0.25 + bx * 0.75, ay * 0.25 + by * 0.75)]
        q.append(p[-1])
        p = q
    return p


def water_layer(water):
    """rivers: thin translucent indigo strokes that swell toward the mouth (the painting already carries the
    valleys, so they stay light); lakes: a soft wash that fades in from the shore, with faint ripples."""
    w, h = size()
    ss = 2                                          # supersample for clean tapered strokes
    rv = Image.new("L", (w * ss, h * ss), 0)
    halo = Image.new("L", (w * ss, h * ss), 0)
    d, dh = ImageDraw.Draw(rv), ImageDraw.Draw(halo)
    WID = {1: (0.5, 2.4, 205), 2: (0.35, 1.3, 165), 3: (0.3, 0.9, 120)}
    for r in sorted(B.geo.get("rivers", []), key=lambda r: -r.get("rank", 2)):
        w0, w1, a = WID.get(r.get("rank", 2), WID[2])
        p = _smooth(B.pts(r["pts"], K * ss))
        _tapered(d, p, w0 * K * ss, w1 * K * ss, a, ss)
        if r.get("rank", 2) == 1:
            _tapered(dh, p, 3 * K * ss, 7 * K * ss, 255, ss)
    rv = np.asarray(rv.resize((w, h), Image.LANCZOS), np.float32) / 255
    halo = np.asarray(halo.resize((w, h), Image.BILINEAR).filter(ImageFilter.GaussianBlur(3 * K)), np.float32) / 255
    lake = Image.new("L", (w, h), 0)
    ld = ImageDraw.Draw(lake)
    for lk in B.geo.get("lakes", []):
        ld.polygon(B.pts(lk["pts"], K), fill=255)
    lk = np.asarray(lake, np.float32) / 255
    soft = np.asarray(lake.filter(ImageFilter.GaussianBlur(3 * K)), np.float32) / 255
    a = np.zeros((h, w, 4), np.float32)
    a[..., :3] = (52, 82, 108)
    a[..., 3] = rv * 130
    # a pale blue-green bank wash along the great rivers (청록 물빛)
    hw = halo * 34 * (1 - rv)
    a[..., :3] = np.where((hw > a[..., 3])[..., None], np.array([110, 150, 150], np.float32), a[..., :3])
    a[..., 3] = np.maximum(a[..., 3], hw)
    # lake: a soft blue-green wash with no hard rim (the painting has no lakes of its own)
    soft2 = np.asarray(lake.filter(ImageFilter.GaussianBlur(5 * K)), np.float32) / 255
    lake_a = np.clip(soft2 * 1.4, 0, 1) * 46
    a[..., :3] = np.where((lake_a > a[..., 3])[..., None], np.array([104, 150, 152], np.float32), a[..., :3])
    a[..., 3] = np.maximum(a[..., 3], lake_a)
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    d = ImageDraw.Draw(out)
    rng = np.random.default_rng(9)
    for lkd in B.geo.get("lakes", []):
        p = B.pts(lkd["pts"], K)
        xs, ys = [q[0] for q in p], [q[1] for q in p]
        for _ in range(int((max(xs) - min(xs)) * (max(ys) - min(ys)) / (220 * K * K)) + 1):
            x = rng.uniform(min(xs), max(xs)); y = rng.uniform(min(ys), max(ys))
            if lake.getpixel((int(min(x, w - 1)), int(min(y, h - 1)))) > 0:
                L = rng.uniform(3, 7) * K
                d.arc([x - L, y - L * 0.4, x + L, y + L * 0.4], 200, 340, fill=(70, 100, 110, 60), width=max(1, int(0.6 * K)))
    return out


def coast_layer():
    """a fine ink shore line (the painting has its own; this keeps it true to the geo data) and two faint
    offshore echo lines (古地圖 물결)."""
    w, h = size()
    ss = 2
    big = Image.new("L", (w * ss, h * ss), 0)
    d = ImageDraw.Draw(big)
    coast = B.pts(B.geo["coast"], K * ss)
    d.line(coast, fill=255, width=int(1.3 * K * ss), joint="curve")
    isl = [B.pts(i["pts"], K) for i in B.geo.get("islands", [])]
    for i in B.geo.get("islands", []):
        p = B.pts(i["pts"], K * ss)
        d.line(p + [p[0]], fill=255, width=int(1.1 * K * ss), joint="curve")
    line = big.resize((w, h), Image.LANCZOS)
    lay = Image.new("RGBA", (w, h), INK + (0,))
    lay.putalpha(line.point(lambda v: int(v * 0.32)))   # the painting carries the shore; this only keeps it honest
    d = ImageDraw.Draw(lay)
    for lk in B.geo.get("lakes", []):
        p = B.pts(lk["pts"], K)
        d.line(p + [p[0]], fill=(60, 80, 92, 45), width=max(1, int(0.7 * K)), joint="curve")
    land = Image.new("L", (w, h), 0)
    ImageDraw.Draw(land).polygon(B.land_polygon(K), fill=255)
    for p in isl:
        ImageDraw.Draw(land).polygon(p, fill=255)
    for grow, al in ((int(6 * K), 60), (int(13 * K), 32)):
        g = land.filter(ImageFilter.MaxFilter(grow | 1))
        edge = np.asarray(g.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.GaussianBlur(0.6)), np.float32) / 255
        a = np.zeros((h, w, 4), np.uint8)
        a[..., :3] = (60, 84, 96)
        a[..., 3] = np.clip(edge * 2.2, 0, 1) * al
        lay.alpha_composite(Image.fromarray(a, "RGBA"))
    return lay


def _dashed(d, p, col, width, dash):
    for (ax, ay), (bx, by) in zip(p, p[1:]):
        L = math.hypot(bx - ax, by - ay)
        steps = max(1, int(L / dash))
        for i in range(0, steps, 2):
            t0, t1 = i / steps, min(1, (i + 1) / steps)
            d.line([(ax + (bx - ax) * t0, ay + (by - ay) * t0), (ax + (bx - ax) * t1, ay + (by - ay) * t1)], fill=col, width=width)


def _dots(d, p, gap, r):
    """evenly spaced round dots along a polyline (a 점선 boundary as brushed on old maps)."""
    carry = 0.0
    for (ax, ay), (bx, by) in zip(p, p[1:]):
        L = math.hypot(bx - ax, by - ay)
        t = carry
        while t < L:
            x, y = ax + (bx - ax) * t / L, ay + (by - ay) * t / L
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)
            t += gap
        carry = t - L


def borders_layer():
    """province borders: soft ochre-brown dots over a faint wide wash, low alpha (shared edges drawn once)."""
    w, h = size()
    ss = 2
    dots = Image.new("L", (w * ss, h * ss), 0)
    wash = Image.new("L", (w, h), 0)
    d, dw = ImageDraw.Draw(dots), ImageDraw.Draw(wash)
    for pv in B.geo.get("provinces", []):
        p = _smooth(B.pts(pv["pts"], K * ss), 1)
        _dots(d, p + [p[0]], 4.2 * K * ss, 0.55 * K * ss)
        q = B.pts(pv["pts"], K)
        dw.line(q + [q[0]], fill=255, width=int(3.5 * K), joint="curve")
    dots = np.asarray(dots.resize((w, h), Image.LANCZOS), np.float32) / 255
    wash = np.asarray(wash.filter(ImageFilter.GaussianBlur(2.2 * K)), np.float32) / 255
    a = np.zeros((h, w, 4), np.float32)
    a[..., :3] = (128, 78, 38)
    a[..., 3] = np.maximum(dots * 125, wash * 22)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def names_layer():
    """州 names as large faint 해서 (KaiTi), regions and the great rivers in smaller ink."""
    w, h = size()
    lay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    path = None
    for f in ("C:/Windows/Fonts/simkai.ttf", "C:/Windows/Fonts/kaiu.ttf", "C:/Windows/Fonts/simsun.ttc", "C:/Windows/Fonts/malgun.ttf"):
        try:
            ImageFont.truetype(f, 10); path = f; break
        except OSError:
            pass
    big = ImageFont.truetype(path, int(46 * K))
    mid = ImageFont.truetype(path, int(26 * K))
    small = ImageFont.truetype(path, int(17 * K))
    for pv in B.geo.get("provinces", []):
        lb = pv.get("label")
        if lb:
            x, y = B.proj(lb[0], lb[1], K)
            txt = pv.get("hanja", pv["name"])
            # vertical, spaced like a hand-written map title
            if len(txt) == 2:
                d.text((x, y - 26 * K), txt[0], font=big, fill=(118, 62, 34, 62), anchor="mm")
                d.text((x, y + 26 * K), txt[1], font=big, fill=(118, 62, 34, 62), anchor="mm")
            else:
                d.text((x, y), txt, font=big, fill=(118, 62, 34, 62), anchor="mm")
    for rg in B.geo.get("regions", []):
        x, y = B.proj(rg["label"][0], rg["label"][1], K)
        d.text((x, y), rg.get("hanja", rg["name"]), font=mid, fill=(40, 32, 24, 90), anchor="mm")
    for rv in B.geo.get("rivers", []):
        if rv.get("rank", 2) <= 1 and len(rv["pts"]) > 4:
            m = rv["pts"][len(rv["pts"]) * 2 // 3]
            x, y = B.proj(m[0], m[1], K)
            d.text((x + 8 * K, y - 14 * K), rv.get("hanja", ""), font=small, fill=(40, 62, 84, 130), anchor="mm")
    return lay.filter(ImageFilter.GaussianBlur(0.4))


def main():
    if arg("--control"):
        control(arg("--control"))
        print("control", arg("--control"))
        return
    OUT.mkdir(parents=True, exist_ok=True)
    hgt, water, land = B.heightfield(K)
    layers = {
        "base": base(hgt, water, land, arg("--art")),
        "water": water_layer(water),
        "coast": coast_layer(),
        "borders": borders_layer(),
        "names": names_layer(),
    }
    if arg("--peaks"):
        layers["terrain"] = terrain(hgt, land, arg("--peaks"), float(arg("--terrain") or 0.6))
    for k, im in layers.items():
        im.save(OUT / f"{k}.png", optimize=k != "base")
    B.bake_height()
    if arg("--preview"):
        out = layers["base"].convert("RGBA").resize(size(), Image.LANCZOS)
        for k in ("terrain", "water", "coast", "borders", "names"):
            if k in layers:
                out.alpha_composite(layers[k])
        out.convert("RGB").resize((B.W, B.H), Image.LANCZOS).save(arg("--preview"))
    print("layers", OUT)


if __name__ == "__main__":
    main()
