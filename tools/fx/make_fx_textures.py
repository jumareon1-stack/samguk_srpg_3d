"""Procedural effect textures for the ink-wash battle effects (no generative model needed).

Writes into assets/fx/:
  flame_sheet.png  4x4 flipbook of a licking flame tongue (white-hot core -> orange -> red, alpha)
  smoke_sheet.png  4x4 flipbook of a billowing ink-wash smoke puff (grey, alpha)
  dragon_head(_blue).png / dragon_head_glow.png   화룡계 / 청룡 head: NovelAI ink-wash dragon (tools/fx/dragon_head_src.png,
                   text-to-image, our own prompt) keyed off the paper and tinted vermilion; glow = blurred mask
  seal_fire.png / seal_water.png / seal_rock.png   talisman seal circles (brush script 火/水/石)
  seal_thunder.png / seal_rally.png         雷 낙뢰계, 勇 고무
  dragon_body_{fire,blue}.png  tiling body band (fin / scales / belly) for the dragon ribbon
  dragon_claw_{fire,blue}.png  foreleg with talons
  slash.png        brush crescent for melee slashes
  ring_brush.png   a dry-brush ensō ring for shockwaves (also the army ring under each unit)
  glow.png         soft radial glow

usage: python make_fx_textures.py <project root>
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
OUT = ROOT / "assets" / "fx"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(7)
KAI = "C:/Windows/Fonts/simkai.ttf"


# ------------------------------------------------------------------ noise
def _grid_noise(n, cells, seed):
    r = np.random.default_rng(seed)
    g = r.random((cells + 1, cells + 1))
    g[-1, :] = g[0, :]
    g[:, -1] = g[:, 0]
    x = np.linspace(0, cells, n, endpoint=False)
    i = x.astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    a = g[i][:, i] * (1 - f)[None, :] + g[i][:, i + 1] * f[None, :]
    b = g[i + 1][:, i] * (1 - f)[None, :] + g[i + 1][:, i + 1] * f[None, :]
    return a * (1 - f)[:, None] + b * f[:, None]


def fbm(n, seed, octaves=5, base=3):
    out = np.zeros((n, n))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += _grid_noise(n, base * 2 ** o, seed + o * 31) * amp
        tot += amp
        amp *= 0.5
    return out / tot


def sample(field, x, y):
    """Bilinear, wrapping sample of `field` at float pixel coords."""
    n = field.shape[0]
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    x0 %= n
    y0 %= n
    x1, y1 = (x0 + 1) % n, (y0 + 1) % n
    return (field[y0, x0] * (1 - fx) * (1 - fy) + field[y0, x1] * fx * (1 - fy)
            + field[y1, x0] * (1 - fx) * fy + field[y1, x1] * fx * fy)


def sheet(frames, fsize=128, cols=4):
    rows = math.ceil(len(frames) / cols)
    img = Image.new("RGBA", (fsize * cols, fsize * rows), (0, 0, 0, 0))
    for k, f in enumerate(frames):
        img.paste(f, ((k % cols) * fsize, (k // cols) * fsize))
    return img


def ramp(t, stops):
    """t in [0,1] -> rgb via [(pos,(r,g,b)),...]."""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
        m = (t >= p0) & (t <= p1)
        s = ((t - p0) / max(p1 - p0, 1e-6))[m]
        for ch in range(3):
            out[..., ch][m] = c0[ch] + (c1[ch] - c0[ch]) * s
    return out


# ------------------------------------------------------------------ flame
def flame_frames(n=128, frames=16):
    """Ragged fire: noise scrolled upward, thresholded under a soft column so it breaks into licking tongues."""
    big = fbm(256, 11, 5, 4)
    warp = fbm(256, 23, 3, 3)
    yy, xx = np.mgrid[0:n, 0:n] / n
    up = 1 - yy                                   # 0 at the bottom, 1 at the top
    out = []
    for k in range(frames):
        t = k / frames
        w = sample(warp, xx * 128, yy * 128 + t * 256) - 0.5
        nz = sample(big, (xx + w * 0.35) * 256, yy * 256 + t * 512)
        col = np.exp(-((xx - 0.5 + w * 0.3 * up) / (0.07 + 0.13 * (1 - up) ** 1.5)) ** 2)
        base = np.clip((yy - 0.05) * 6, 0, 1) * np.clip((0.99 - yy) * 7, 0, 1)
        f = col * base * np.clip(1.05 - up, 0, 1) ** 0.7 + (nz - 0.5) * 1.1 * np.sqrt(col) * base
        heat = np.clip((f - 0.15) * 1.5, 0, 1)
        rgb = ramp(heat, [(0.0, (0.45, 0.05, 0.0)), (0.3, (0.9, 0.25, 0.03)),
                          (0.6, (1.0, 0.58, 0.12)), (0.85, (1.0, 0.85, 0.45)), (1.0, (1.0, 0.97, 0.8))])
        a = np.clip(heat * 2.0, 0, 1) * np.clip(heat * 6, 0, 1)
        img = np.dstack([rgb, a])
        out.append(Image.fromarray((img * 255).astype(np.uint8), "RGBA"))
    return out


# ------------------------------------------------------------------ smoke
def smoke_frames(n=128, frames=16):
    nz = fbm(256, 51, 5, 3)
    yy, xx = (np.mgrid[0:n, 0:n] / n) - 0.5
    r = np.sqrt(xx ** 2 + yy ** 2)
    ang = np.arctan2(yy, xx)
    out = []
    for k in range(frames):
        t = k / frames
        # the puff billows: lobes rotate slowly, edge boils
        edge = sample(nz, (ang / math.tau + 0.5) * 256 + t * 40, r * 120 + t * 90)
        inner = sample(nz, xx * 300 + 128 + t * 30, yy * 300 + 128 - t * 50)
        rad = 0.30 + 0.12 * edge
        d = np.clip(1 - r / rad, 0, 1)
        dens = d ** 0.8 * (0.55 + 0.7 * inner)
        a = np.clip(dens * 0.85, 0, 0.8) * np.clip(d * 3, 0, 1)
        # ink-wash grey: darker core, lighter boiling rim
        g = 0.86 + 0.12 * (1 - d) + 0.06 * (inner - 0.5)      # near white: the particle colour sets the tone
        rgb = np.dstack([g, g * 0.98, g * 0.95])
        out.append(Image.fromarray((np.dstack([np.clip(rgb, 0, 1), a]) * 255).astype(np.uint8), "RGBA"))
    return out


# ------------------------------------------------------------------ splash crown
def splash_frames(n=128, frames=16):
    out = []
    r0 = np.random.default_rng(5)
    drops = [(r0.uniform(-1, 1) * 0.9, r0.uniform(0.5, 1.0), r0.uniform(0.02, 0.05)) for _ in range(22)]
    for k in range(frames):
        t = (k + 0.5) / frames
        img = Image.new("RGBA", (n * 2, n * 2), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        fade = 1 - t ** 1.5
        # the crown: a sheet rising then breaking up
        h = math.sin(min(t * 1.6, 1.0) * math.pi * 0.5) * 0.55 * (1 - t * 0.5)
        w = 0.25 + 0.5 * t
        base = 1.9
        for i in range(40):
            u = i / 39 * 2 - 1
            x = 1 + u * w
            top = base - h * (1 - 0.35 * u * u) * 2
            col = (235, 245, 248, int(200 * fade * (0.6 + 0.4 * (1 - abs(u)))))
            d.line([(x * n, base * n), (x * n, top * n)], fill=col, width=max(2, int(n * 0.03 * (1 - t))))
        # flung droplets on ballistic arcs
        for (vx, vy, s) in drops:
            px = 1 + vx * t * 0.9
            py = base - (vy * 2.2 * t - 2.4 * t * t) * 1.0
            if py < base:
                rr = s * n * 2 * (1 - 0.4 * t)
                d.ellipse([px * n - rr, py * n - rr, px * n + rr, py * n + rr], fill=(240, 248, 250, int(230 * fade)))
        img = img.filter(ImageFilter.GaussianBlur(1.6)).resize((n, n), Image.LANCZOS)
        out.append(img)
    return out


# ------------------------------------------------------------------ seals & rings
def brush_ring(d, cx, cy, r, width, col, gaps=0, seed=0, start=0.0, sweep=360.0):
    rr = np.random.default_rng(seed)
    steps = 360
    for i in range(steps):
        a0 = start + sweep * i / steps
        if gaps and (int(a0 / (360 / gaps)) % 2 == 1 and (a0 % (360 / gaps)) < 8):
            continue
        dry = rr.random()
        if dry < 0.12:
            continue                                   # dry-brush skips
        w = width * (0.55 + 0.6 * rr.random()) * (0.5 + 0.5 * math.sin(math.radians(a0 - start) / max(sweep, 1) * math.pi * 0.9 + 0.3))
        a = math.radians(a0)
        x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        d.ellipse([x - w, y - w, x + w, y + w], fill=col)


def seal(char, tint, name, seed):
    S = 512
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = S / 2
    white = (255, 255, 255, 255)   # drawn white; tinted in the shader / material
    brush_ring(d, c, c, S * 0.46, S * 0.012, white, seed=seed)
    brush_ring(d, c, c, S * 0.40, S * 0.006, white, gaps=8, seed=seed + 1)
    brush_ring(d, c, c, S * 0.25, S * 0.007, white, seed=seed + 2)
    # eight trigram bars between the rings
    for k in range(8):
        a = math.radians(k * 45 + 22.5)
        for j in range(3):
            rr_ = S * (0.29 + j * 0.035)
            broken = (k >> j) & 1
            half = S * 0.045
            px, py = c + math.cos(a) * rr_, c + math.sin(a) * rr_
            tx, ty = -math.sin(a), math.cos(a)
            segs = [(-half, -half * 0.2), (half * 0.2, half)] if broken else [(-half, half)]
            for s0, s1 in segs:
                d.line([(px + tx * s0, py + ty * s0), (px + tx * s1, py + ty * s1)], fill=white, width=int(S * 0.012))
    # radial ticks on the outer band
    for k in range(48):
        a = math.radians(k * 7.5)
        r1, r2 = S * 0.41, S * (0.44 if k % 3 else 0.455)
        d.line([(c + math.cos(a) * r1, c + math.sin(a) * r1), (c + math.cos(a) * r2, c + math.sin(a) * r2)], fill=white, width=2)
    # the character, brush script
    f = ImageFont.truetype(KAI, int(S * 0.3))
    bb = d.textbbox((0, 0), char, font=f)
    d.text((c - (bb[0] + bb[2]) / 2, c - (bb[1] + bb[3]) / 2), char, font=f, fill=white)
    glow = img.filter(ImageFilter.GaussianBlur(6))
    out = Image.alpha_composite(glow, img)
    out.save(OUT / name)


def ring_brush():
    S = 512
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    brush_ring(d, S / 2, S / 2, S * 0.42, S * 0.035, (255, 255, 255, 255), seed=99, start=-80, sweep=340)
    img.filter(ImageFilter.GaussianBlur(1.5)).save(OUT / "ring_brush.png")


def glow():
    S = 128
    yy, xx = (np.mgrid[0:S, 0:S] / S) - 0.5
    r = np.sqrt(xx ** 2 + yy ** 2) * 2
    a = np.clip(1 - r, 0, 1) ** 2.2
    Image.fromarray((np.dstack([np.ones_like(a), np.ones_like(a), np.ones_like(a), a]) * 255).astype(np.uint8), "RGBA").save(OUT / "glow.png")


def slash():
    """A brush crescent for sword / spear slashes: thick in the middle, tapering, dry-brush streaks."""
    S = 512
    yy, xx = np.mgrid[0:S, 0:S] / S
    cx, cy = 0.5, 1.05
    r = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    ang = np.arctan2(yy - cy, xx - cx)                 # -pi..0 over the top
    u = np.clip((ang + math.pi * 0.85) / (math.pi * 0.7), 0, 1)
    thick = 0.11 * np.sin(u * math.pi) ** 0.8
    band = np.clip(1 - np.abs(r - 0.78) / np.maximum(thick, 1e-4), 0, 1)
    streak = fbm(S, 77, 4, 8)
    streak = sample(streak, u * 40, r * 900)
    a = np.clip(band * 1.6 - (streak < 0.42) * 0.8 * band, 0, 1) * (u > 0) * (u < 1)
    Image.fromarray((np.dstack([np.ones_like(a)] * 3 + [a]) * 255).astype(np.uint8), "RGBA").save(OUT / "slash.png")


def dragon_head():
    src = Image.open(Path(__file__).with_name("dragon_head_src.png")).convert("L")
    w, h = src.size
    src = src.crop((0, int(h * 0.02), int(w * 0.62), int(h * 0.98)))       # head + upper neck
    g = np.asarray(src).astype(float) / 255
    paper = np.percentile(g, 90)
    a = np.clip((paper - 0.04 - g) / (paper - 0.15), 0, 1)
    ink = 1 - a
    # ink core goes vermilion-black, thin wash goes hot orange: a dragon of fire painted in ink
    r = 0.22 + 0.75 * ink
    gg = 0.03 + 0.45 * ink ** 1.5
    b = 0.0 + 0.12 * ink ** 3
    hh, ww = a.shape
    vy, vx = np.mgrid[0:hh, 0:ww]
    edge = np.minimum.reduce([vx / ww, (ww - vx) / ww, vy / hh, (hh - vy) / hh])
    a = a * np.clip(edge / 0.12, 0, 1) ** 1.5                 # fade the cut-off neck and borders
    img = Image.fromarray((np.dstack([r, gg, b, a ** 0.9]) * 255).astype(np.uint8), "RGBA")
    img.thumbnail((512, 512))
    img.save(OUT / "dragon_head.png")
    # 청룡: same brushwork, indigo core and jade-cyan wash
    blue = Image.fromarray((np.dstack([0.02 + 0.35 * ink ** 1.6, 0.10 + 0.72 * ink, 0.22 + 0.72 * ink ** 0.8, a ** 0.9]) * 255).astype(np.uint8), "RGBA")
    blue.thumbnail((512, 512))
    blue.save(OUT / "dragon_head_blue.png")
    m = img.getchannel("A").filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(14))
    white = Image.new("L", img.size, 255)
    Image.merge("RGBA", (white, white, white, m)).save(OUT / "dragon_head_glow.png")


def dragon_body(name, base, dark, belly, fin):
    """Horizontally tiling dragon body band (u = along the body, v = back -> belly):
    spiky dorsal fin on top, overlapping scales in ink outline, a ridged belly below. Drawn at 2x then reduced."""
    W, H, K = 512, 128, 2
    img = Image.new("RGBA", (W * K, H * K), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    def c(col, a=255):
        return tuple(int(v * 255) for v in col) + (a,)
    top, bot = int(0.24 * H * K), int(0.88 * H * K)
    # dorsal fin: flame-like spikes, tiling every 64 px
    for x0 in range(-64 * K, W * K + 64 * K, 64 * K):
        pts = [(x0, top + 6 * K), (x0 + 20 * K, top - 26 * K), (x0 + 30 * K, top - 8 * K), (x0 + 44 * K, top - 30 * K), (x0 + 64 * K, top + 6 * K)]
        d.polygon(pts, fill=c(fin))
        d.line(pts, fill=c(dark), width=3 * K)
    # body
    d.rectangle([0, top, W * K, bot], fill=c(base))
    # belly plates
    bt = int(0.66 * H * K)
    d.rectangle([0, bt, W * K, bot], fill=c(belly))
    for x0 in range(0, W * K, 24 * K):
        d.line([(x0, bt), (x0 + 4 * K, bot)], fill=c(dark, 200), width=2 * K)
    d.line([(0, bt), (W * K, bt)], fill=c(dark), width=3 * K)
    # scales: staggered rows of arcs (open downward like roof tiles), tiling in u
    rows = 4
    for r in range(rows):
        y = top + 6 * K + r * (bt - top - 6 * K) / rows
        off = (r % 2) * 16 * K
        for x0 in range(-32 * K, W * K + 32 * K, 32 * K):
            x = x0 + off
            box = [x - 17 * K, y - 4 * K, x + 17 * K, y + 22 * K]
            d.pieslice(box, 0, 180, fill=c(tuple(min(1, v * 1.12) for v in base)))
            d.arc(box, 0, 180, fill=c(dark), width=3 * K)
            d.arc([box[0] + 6 * K, box[1] + 4 * K, box[2] - 6 * K, box[3] - 8 * K], 20, 160, fill=c(tuple(min(1, v * 1.35) for v in base), 160), width=2 * K)
    # outline of back and belly, soft dry brush
    d.line([(0, top), (W * K, top)], fill=c(dark), width=4 * K)
    d.line([(0, bot), (W * K, bot)], fill=c(dark), width=5 * K)
    img = img.resize((W, H), Image.LANCZOS)
    # dry-brush texture: knock alpha out in streaks along u
    a = np.asarray(img).astype(float) / 255
    streak = fbm(256, 41, 4, 6)
    yy, xx = np.mgrid[0:H, 0:W]
    n = sample(streak, xx * 256 / W * 4, yy * 0.6)
    a[..., 3] *= np.clip(0.75 + n * 0.5, 0, 1)
    a[..., :3] *= (0.85 + 0.3 * n)[..., None]
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA").save(OUT / name)


def claw(name, col, dark):
    """A dragon foreleg: a scaly shin and three hooked talons, in ink."""
    S, K = 128, 3
    img = Image.new("RGBA", (S * K, S * K), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cc = tuple(int(v * 255) for v in col) + (255,)
    dk = tuple(int(v * 255) for v in dark) + (255,)
    # shin from top-centre down to the foot
    d.line([(64 * K, 4 * K), (60 * K, 70 * K)], fill=dk, width=24 * K)
    d.line([(64 * K, 4 * K), (60 * K, 70 * K)], fill=cc, width=16 * K)
    for k in range(4):
        y = (14 + k * 14) * K
        d.arc([52 * K, y, 70 * K, y + 12 * K], 0, 180, fill=dk, width=2 * K)
    # three talons fanning out
    for ang in (-50, 0, 50):
        a0 = math.radians(90 + ang)
        x1, y1 = 60 * K + math.cos(a0) * 34 * K, 70 * K + math.sin(a0) * 34 * K
        d.line([(60 * K, 70 * K), (x1, y1)], fill=dk, width=12 * K)
        d.line([(60 * K, 70 * K), (x1, y1)], fill=cc, width=7 * K)
        # hooked nail
        hx, hy = x1 + math.cos(a0 + 0.9) * 14 * K, y1 + math.sin(a0 + 0.9) * 14 * K
        d.polygon([(x1 - 4 * K, y1 - 2 * K), (x1 + 4 * K, y1 + 2 * K), (hx, hy)], fill=(245, 240, 225, 255), outline=dk)
    img.resize((S, S), Image.LANCZOS).save(OUT / name)


if __name__ == "__main__":
    sheet(flame_frames()).save(OUT / "flame_sheet.png")
    sheet(smoke_frames()).save(OUT / "smoke_sheet.png")
    dragon_head()
    dragon_body("dragon_body_fire.png", (0.82, 0.26, 0.08), (0.18, 0.03, 0.02), (0.96, 0.74, 0.34), (1.0, 0.5, 0.12))
    dragon_body("dragon_body_blue.png", (0.10, 0.46, 0.56), (0.03, 0.10, 0.20), (0.78, 0.88, 0.72), (0.2, 0.7, 0.75))
    claw("dragon_claw_fire.png", (0.85, 0.32, 0.1), (0.18, 0.03, 0.02))
    claw("dragon_claw_blue.png", (0.12, 0.5, 0.6), (0.03, 0.1, 0.2))
    seal("火", None, "seal_fire.png", 1)
    seal("水", None, "seal_water.png", 2)
    seal("石", None, "seal_rock.png", 3)
    seal("雷", None, "seal_thunder.png", 4)
    seal("勇", None, "seal_rally.png", 5)
    slash()
    ring_brush()
    glow()
    print("wrote", sorted(p.name for p in OUT.iterdir()))
