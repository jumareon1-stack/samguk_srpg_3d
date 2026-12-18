"""전역도 밑그림: 고지도(assets/world/2d/base.png)의 종이·물·산 조각을 짜 맞춘다. 좌표는 1344x768, 그림은 두 배.
    python tools/world/theater/compose.py <출력 폴더> [이름 …]
산과 물은 고지도의 조각 그대로, 숲·논밭·갈대는 NovelAI 로 같은 화풍에 맞춰 그린 조각(elements/)이다. 적벽만 NovelAI 로 한 번 더 다듬었다(chibi_compose.py, chibi_cliffs.py)."""
import math, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
B = Image.open(ROOT / "assets/world/2d/base.png").convert("RGB")
K, W, H = 2, 2688, 1536
PIECE = {"big": (0, 560, 870, 1020), "peak": (1880, 480, 2320, 760), "west": (0, 1020, 420, 1300), "ridge": (1130, 1530, 1800, 1840),
         "low": (1480, 1260, 1960, 1520), "knot": (2000, 1990, 2260, 2210), "tall": (1560, 2100, 1760, 2420), "blue": (2380, 2050, 2830, 2450)}


def curve(p, n=14):
    o, q = [], [p[0]] + list(p) + [p[-1]]
    for i in range(1, len(q) - 2):
        a, b, c, e = q[i - 1:i + 3]
        for k in range(n):
            t = k / n
            o.append(tuple(K * .5 * ((2 * b[j]) + (-a[j] + c[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - e[j]) * t * t + (-a[j] + 3 * b[j] - 3 * c[j] + e[j]) * t ** 3) for j in (0, 1)))
    return o + [(p[-1][0] * K, p[-1][1] * K)]


def wob(p, a, seed):
    r = random.Random(seed); ph = [r.random() * 6.28 for _ in range(4)]
    return [(x + a * math.sin(i * .9 + ph[0]) + a * .6 * math.sin(i * 2.3 + ph[1]), y + a * math.sin(i * .7 + ph[2]) + a * .5 * math.sin(i * 1.9 + ph[3])) for i, (x, y) in enumerate(p)]


def tile(box):
    c = B.crop(box); w, h = c.size; o = Image.new("RGB", (W, H))
    for i in range(W // w + 1):
        for j in range(H // h + 1):
            t = c.transpose(0) if i % 2 else c
            o.paste(t.transpose(1) if j % 2 else t, (i * w, j * h))
    a = np.asarray(o).astype(float); l = np.asarray(o.filter(ImageFilter.GaussianBlur(90))).astype(float)
    return Image.fromarray(np.clip(a - l + a.mean((0, 1)), 0, 255).astype("uint8"))


PAPER, WATER = tile((2130, 1220, 2640, 1560)), tile((3100, 2100, 3900, 2900))
PM = np.asarray(PAPER).astype(float).mean((0, 1))


class Sheet:
    def __init__(s, seed=1):
        s.im = PAPER.copy(); s.r = random.Random(seed); s.roads = []

    def mount(s, piece, x, y, w, flip=False, dark=1.15):
        c = B.crop(PIECE[piece]); h = int(w * K * c.height / c.width); c = c.resize((w * K, h), Image.LANCZOS)
        c = c.transpose(0) if flip else c
        a = np.clip(np.asarray(c).astype(float) / PM, 0, 1.06) ** dark
        m = Image.new("L", c.size, 0); ImageDraw.Draw(m).ellipse([c.width * .07, c.height * .07, c.width * .93, c.height * .93], fill=255)
        m = np.asarray(m.filter(ImageFilter.GaussianBlur(min(c.size) * .07))).astype(float)[..., None] / 255
        X, Y = x * K, y * K; L = np.asarray(s.im).astype(float)
        x0, y0, x1, y1 = max(0, X), max(0, Y), min(W, X + c.width), min(H, Y + h)
        if x1 <= x0 or y1 <= y0: return
        q = (slice(y0 - Y, y1 - Y), slice(x0 - X, x1 - X)); L[y0:y1, x0:x1] *= 1 - m[q] + m[q] * a[q]
        s.im = Image.fromarray(np.clip(L, 0, 255).astype("uint8"))

    def d(s): return ImageDraw.Draw(s.im, "RGBA")

    def road(s, p, w=1.0):
        c = wob(curve(p), 4, len(s.roads) + 5); s.roads.append(c); d = s.d()
        d.line(c, fill=(160, 124, 74, 170), width=int(19 * w), joint="curve"); d.line(c, fill=(226, 205, 156, 235), width=int(12 * w), joint="curve")

    def paint(s, name, cx, cy, w, h=0, flip=False, sat=.85, ink=1.0, clear=13, tint=(1, 1, 1), soft=.03):
        """붓그림 조각(elements/)을 (cx, cy) 가운데에 얹는다. 길 위(clear)는 비운다."""
        c = Image.open(ROOT / "tools/world/theater/elements" / f"{name}.png"); w = int(w * K); h = int(h * K) or int(w * c.height / c.width)
        c = c.resize((w, h), Image.LANCZOS); c = c.transpose(0) if flip else c
        r = np.asarray(c).astype(float) / 255; g = r.mean(2, keepdims=True); r = np.clip(g + (r - g) * sat, 0, 1) ** (ink * np.array(tint, float))
        # 물감이 짙은 곳만 밑그림을 덮고, 가장자리는 종이로 스민다
        e = Image.new("L", (w, h), 0); ImageDraw.Draw(e).ellipse([w * soft * .6, h * soft * .6, w * (1 - soft * .6), h * (1 - soft * .6)], fill=255)
        e = np.asarray(e.filter(ImageFilter.GaussianBlur(min(w, h) * soft))).astype(float) / 255
        body = np.asarray(Image.fromarray(((1 - r.min(2)) * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(5))).astype(float) / 255
        m = (np.clip(body * 3.2, 0, 1) * np.clip(e * 1.6, 0, 1))[..., None]; e = np.clip(e * 1.6, 0, 1)[..., None]
        X, Y = int(cx * K - w / 2), int(cy * K - h / 2); x0, y0, x1, y1 = max(0, X), max(0, Y), min(W, X + w), min(H, Y + h)
        if x1 <= x0 or y1 <= y0: return
        q = (slice(y0 - Y, y1 - Y), slice(x0 - X, x1 - X)); L = np.asarray(s.im).astype(float); P = np.asarray(PAPER).astype(float)[y0:y1, x0:x1]; U = L[y0:y1, x0:x1]
        o = (U * (1 - m[q]) + P * m[q]) * (1 - e[q] + e[q] * r[q])
        if clear and s.roads:
            k = Image.new("L", (W, H), 0); d = ImageDraw.Draw(k)
            for a in s.roads: d.line(a, fill=255, width=clear * K, joint="curve")
            k = np.asarray(k.filter(ImageFilter.GaussianBlur(5))).astype(float)[y0:y1, x0:x1, None] / 255; o = o * (1 - k) + U * k
        L[y0:y1, x0:x1] = o; s.im = Image.fromarray(np.clip(L, 0, 255).astype("uint8"))

    def wood(s, cx, cy, rx, ry, _n=0):
        """숲: 크고 작은 솔 무더기를 뒤에서 앞으로 겹쳐 가장자리가 들쭉날쭉하게"""
        G = dict(sat=.72, tint=(1.06, .9, 1.1), ink=1.0)
        if rx < 100: return s.paint(s.pick("grove0", "grove2", "grove1"), cx, cy - 8, rx * 1.9, flip=s.r.random() < .5, **G)
        spots = []; k = max(3, round(rx * ry / 1900))
        for i in range(k):
            a = i * 2.4 + s.r.uniform(-.4, .4); q = .62 * math.sqrt((i + .3) / k); spots.append((cy + q * ry * math.sin(a), cx + q * rx * math.cos(a), s.pick("pine2", "pine0", "pine1"), s.r.uniform(1.0, 1.35)))
        for i in range(5):                                # 가장자리로 흘러나온 나무들
            a = .5 + i * 1.26 + s.r.uniform(-.3, .3); spots.append((cy + .95 * ry * math.sin(a), cx + .95 * rx * math.cos(a), s.pick("grove0", "grove2"), 0))
        for y, x, n, z in sorted(spots):
            if z: s.paint(n, x, y, 190 * z, 84 * z, s.r.random() < .5, soft=.08, **G)
            else: s.paint(n, x, y - 8, s.r.uniform(84, 112), flip=s.r.random() < .5, soft=.06, **G)

    def reeds(s, cx, cy, rx, ry, _n=0, dry=True):
        """갈대밭: 무더기를 뒤에서 앞으로 겹쳐 놓는다"""
        pw, gap, dy, tint = (128, 78, 30, (.95, 1, 1)) if dry else (74, 40, 22, (1.5, 1.0, .85))     # 물가 갈대는 작고 푸르다
        rows = max(2, round(ry * 2 / dy)); spots = []
        for i in range(rows):
            y = -1 + (i + .5) * 2 / rows; hw = rx * math.sqrt(max(0, 1 - y * y * .8)); n = max(1, round(hw * 2 / gap))
            for j in range(n): spots.append((cy + y * ry + s.r.uniform(-7, 7), cx - hw + (j + .5) * 2 * hw / n + s.r.uniform(-18, 18)))
        for y, x in sorted(spots): s.paint("reed2", x, y - 10, pw * s.r.uniform(.8, 1.25), flip=s.r.random() < .5, sat=.8, ink=1.25 if dry else 1.0, soft=.07, tint=tint)

    def field(s, x, y, w, h, _n=0):
        """논밭: 두렁으로 나뉜 들이 종이로 스며 사라진다"""
        s.paint(s.pick("farm0", "farm2", "farm1"), x + w / 2, y + h / 2, w * 2.0, h * 2.5, s.r.random() < .5, sat=.9, ink=1.15, soft=.13, tint=(1.08, .96, 1))

    def pick(s, *names):
        s.n = getattr(s, "n", -1) + 1; return names[s.n % len(names)]

    def water(s, poly=None, line=None, w=0, isles=()):
        m = Image.new("L", (W, H), 0); d = ImageDraw.Draw(m)
        if poly: d.polygon(poly, fill=255)
        if line:
            c = wob(curve(line), 5, 3)
            for x, y in c: d.ellipse([x - w * K / 2, y - w * K / 2, x + w * K / 2, y + w * K / 2], fill=255)
            d.line(c, fill=255, width=w * K, joint="curve")
        for x, y, rx, ry in isles:                       # 물에 잠기지 않은 높은 땅
            c = [(x + rx * math.cos(a / 20 * 6.283) * (1 + .12 * math.sin(a / 20 * 6.283 * 3 + x)), y + ry * math.sin(a / 20 * 6.283) * (1 + .12 * math.cos(a / 20 * 6.283 * 2))) for a in range(20)]
            d.polygon(curve(c + c[:1], 6), fill=0)
        o = Image.composite(WATER, s.im, m.filter(ImageFilter.GaussianBlur(1.2))); e = np.asarray(m.filter(ImageFilter.GaussianBlur(min(26, max(6, w * .5 or 26))))).astype(float) / 255
        mm = np.asarray(m) > 128; sh = np.where(mm, np.clip((1 - e) * 1.5, 0, .75), 0)[..., None]
        o = Image.fromarray((np.asarray(o) * (1 - sh * .34) + np.array([196, 196, 170]) * sh * .34).astype("uint8"))
        o.paste((48, 46, 42), (0, 0), m.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.MaxFilter(3))); s.im = o

    def bridge(s, x, y, dx, dy, l, w=15):
        d = s.d(); n = math.hypot(dx, dy); dx, dy = dx / n, dy / n; X, Y = x * K, y * K; l *= K; w *= K / 2
        c = lambda t, q: (X + dx * t - dy * q, Y + dy * t + dx * q)
        d.polygon([c(-l / 2, -w), c(l / 2, -w), c(l / 2, w), c(-l / 2, w)], fill=(164, 122, 78, 255), outline=(50, 34, 22, 255))
        for i in range(1, int(l / 9)):
            t = -l / 2 + i * 9; d.line([c(t, -w), c(t, w)], fill=(96, 66, 40, 220), width=2)
        for q in (-w, w): d.line([c(-l / 2, q), c(l / 2, q)], fill=(46, 30, 20, 255), width=4)


def bowang_fire():
    s = Sheet(4)
    for a in (("big", -70, -70, 470), ("peak", 330, -40, 330), ("blue", 560, -60, 280, True), ("low", 250, 120, 330), ("ridge", 20, 190, 360), ("peak", -70, 330, 240, True),
              ("ridge", 900, 560, 480), ("big", 620, 560, 420, True), ("blue", 1080, 330, 300), ("low", 840, 420, 320, True), ("peak", 1190, 180, 240), ("tall", 1230, 480, 150)): s.mount(*a)
    s.road([(1380, 20), (1180, 130), (960, 255), (790, 350), (630, 430), (430, 545), (230, 625), (-20, 680)], 1.3)
    s.wood(520, 290, 190, 62, 190); s.wood(880, 470, 180, 52, 170); s.wood(330, 400, 90, 46, 70); s.wood(1120, 300, 90, 34, 50)
    s.reeds(745, 330, 150, 44, 330); s.reeds(735, 425, 160, 44, 330); s.reeds(600, 420, 90, 40, 150)
    s.field(30, 520, 120, 46); s.field(240, 690, 170, 56)
    return s.im


def zhuo_yt():
    s = Sheet(5)
    for a in (("big", -120, -60, 430), ("peak", 270, -60, 280), ("west", -70, 210, 240), ("blue", 1130, -50, 270), ("low", 1060, 110, 320), ("ridge", -110, 600, 380), ("tall", 1250, 250, 130)): s.mount(*a)
    s.water(line=[(-30, 390), (190, 420), (430, 385), (660, 410), (900, 385), (1130, 430), (1380, 400)], w=26)
    s.road([(820, -20), (760, 110), (700, 250), (640, 400), (655, 530), (690, 800)], 1.2); s.road([(700, 250), (860, 330), (905, 390), (860, 490), (680, 590)])
    s.bridge(641, 404, .05, 1, 48); s.bridge(903, 388, .1, 1, 48)
    s.wood(1150, 560, 150, 110, 200); s.wood(1210, 330, 90, 36, 50); s.wood(180, 520, 90, 40, 50)
    s.field(440, 560, 130, 54); s.field(330, 655, 170, 62); s.field(800, 655, 170, 60)
    return s.im


def xiapi_defense():
    s = Sheet(6)
    for a in (("low", 990, 60, 330), ("peak", 1120, -50, 270), ("ridge", 420, -90, 380), ("west", -90, -40, 250), ("blue", 1160, 420, 230), ("big", -140, 560, 330)): s.mount(*a)
    s.water(line=[(330, -30), (300, 110), (330, 250), (300, 390), (215, 520), (200, 650), (130, 800)], w=62)
    s.road([(680, 330), (520, 335), (320, 330), (150, 345), (-20, 320)]); s.road([(690, 340), (700, 480), (690, 620), (715, 800)], 1.3); s.road([(700, 320), (880, 315), (1080, 290), (1370, 300)])
    s.bridge(318, 330, 1, .02, 92)
    s.wood(1180, 560, 130, 60, 120); s.wood(120, 460, 80, 40, 40); s.wood(930, 130, 60, 30, 30)
    for x, y in ((440, 470), (500, 590), (830, 460), (900, 640)): s.field(x, y, 150, 54)
    s.reeds(395, 180, 26, 60, 60, dry=False); s.reeds(255, 640, 30, 60, 50, dry=False)
    return s.im


def hulao_liubei():
    s = Sheet(7)
    for a in (("big", 90, 330, 560), ("ridge", 330, 480, 520), ("blue", 420, 300, 300), ("peak", 620, 560, 330), ("west", -60, 430, 280), ("ridge", 820, 640, 420), ("peak", 330, 100, 270), ("low", 470, 105, 270, True), ("ridge", 340, 160, 230), ("tall", 450, 300, 180), ("blue", 560, 320, 240)): s.mount(*a)
    N = wob(curve([(-20, 96), (220, 84), (470, 112), (720, 92), (980, 120), (1190, 88), (1380, 108)]), 5, 1)
    s.water(poly=[(-40, -40), (W + 40, -40)] + N[::-1])
    s.road([(1380, 430), (1150, 400), (920, 350), (720, 305), (520, 296), (330, 300), (150, 330), (-20, 320)], 1.4)
    s.wood(760, 470, 90, 36, 50); s.wood(150, 420, 90, 34, 50)
    return s.im


def changban():
    s = Sheet(8)
    for a in (("big", 430, -90, 520), ("ridge", 690, 60, 330), ("peak", 290, -50, 240, True), ("ridge", 120, 510, 480), ("big", 480, 560, 440, True), ("low", -60, 400, 280), ("west", 1130, 560, 280), ("peak", 1170, -40, 250)): s.mount(*a)
    s.water(line=[(1075, -30), (1050, 110), (1080, 250), (1015, 390), (1000, 500), (1060, 640), (1030, 800)], w=58)
    s.road([(-20, 60), (140, 130), (330, 270), (540, 345), (760, 385), (1005, 430), (1180, 420), (1380, 360)], 1.3)
    s.bridge(1007, 430, 1, .06, 96, 18)
    s.wood(420, 440, 130, 40, 80); s.wood(820, 290, 110, 34, 60); s.wood(1210, 520, 80, 34, 40); s.reeds(930, 560, 40, 70, 90, dry=False); s.reeds(1130, 300, 30, 60, 60, dry=False)
    s.field(70, 270, 130, 52)
    return s.im


def changsha():
    s = Sheet(9)
    for a in (("ridge", -90, 40, 300), ("big", -130, 190, 330), ("peak", -60, 480, 240, True), ("big", 1010, -60, 420), ("low", 1060, 110, 300), ("ridge", 980, 520, 420), ("blue", 1180, 330, 240), ("low", 330, -60, 270)): s.mount(*a)
    s.water(line=[(330, -30), (290, 120), (330, 280), (270, 430), (300, 600), (240, 800)], w=70)
    s.road([(730, 800), (690, 640), (655, 480), (648, 320), (650, 225)], 1.4); s.road([(690, 240), (860, 280), (1080, 300), (1380, 270)])
    s.wood(1010, 430, 130, 46); s.wood(450, 190, 70, 34)
    s.field(790, 520, 150, 56); s.field(420, 430, 130, 54); s.field(430, 610, 150, 56); s.reeds(390, 320, 26, 50, dry=False)
    return s.im


def luocheng():
    s = Sheet(10)
    for a in (("ridge", -120, 60, 320), ("big", -170, 240, 330), ("tall", 60, 560, 120), ("big", 300, 270, 380), ("blue", 330, 420, 250), ("peak", 430, 60, 260), ("ridge", -110, 520, 280), ("low", 1120, -50, 300), ("peak", 1180, 560, 230), ("low", 300, -50, 260)): s.mount(*a)
    s.water(line=[(470, 330), (560, 375), (650, 380), (760, 350), (900, 365), (1060, 345), (1220, 370), (1380, 350)], w=40)
    s.road([(330, 800), (420, 725), (620, 690), (840, 610), (950, 490), (965, 360), (965, 220)], 1.4)
    s.road([(420, 725), (300, 650), (235, 520), (225, 400), (265, 270), (390, 205), (640, 190), (940, 200)])
    s.bridge(965, 356, .02, 1, 62, 18)
    s.wood(140, 420, 105, 80); s.wood(335, 360, 76, 40); s.wood(330, 500, 80, 40); s.wood(170, 250, 80, 34)
    s.field(650, 560, 150, 56); s.field(1060, 590, 150, 54); s.field(700, 440, 130, 44)
    return s.im


def dingjun_mountain():
    s = Sheet(11)
    for a in (("ridge", 780, 20, 480), ("big", 820, 90, 520), ("peak", 900, -50, 360), ("low", 1040, 230, 330), ("big", 60, 20, 420, True), ("peak", 130, 110, 300), ("ridge", -120, 560, 460), ("big", 330, 610, 420), ("blue", -110, 270, 240), ("ridge", 900, 620, 480), ("tall", 1250, 330, 130)): s.mount(*a)
    s.water(line=[(560, -30), (590, 110), (550, 260), (590, 420), (560, 570), (600, 800)], w=36)
    s.road([(700, -20), (680, 120), (690, 290), (670, 440), (690, 600), (670, 800)], 1.3); s.road([(690, 290), (800, 300), (900, 270), (990, 215)]); s.road([(672, 440), (590, 440), (460, 450), (340, 440)]); s.road([(680, 520), (820, 510), (960, 500)])
    s.bridge(583, 441, 1, 0, 54)
    s.wood(800, 400, 100, 34); s.wood(1130, 420, 110, 40); s.wood(430, 340, 80, 34); s.wood(240, 560, 110, 34)
    return s.im


def _fancheng(flood):
    s = Sheet(12)
    for a in (("ridge", -110, -60, 330), ("low", 260, -60, 270), ("big", 1080, 190, 380), ("ridge", 1010, 360, 400), ("peak", 1170, 60, 240), ("blue", 1120, 480, 280), ("low", 560, 640, 330), ("big", -150, 640, 360)): s.mount(*a)
    if not flood: s.road([(930, -20), (880, 90), (790, 200), (700, 330), (660, 420)], 1.3); s.road([(660, 420), (450, 420), (280, 400), (-20, 350)]); s.road([(700, 330), (900, 400), (1120, 400)])
    if not flood:
        s.field(380, 250, 170, 60); s.field(760, 450, 170, 60); s.field(180, 450, 150, 50); s.wood(470, 500, 80, 30)
    river = [(-30, 560), (250, 600), (560, 620), (900, 590), (1150, 640), (1380, 620)]
    if not flood: s.water(line=river, w=84)
    if flood:
        e = [(-40, 250), (140, 270), (330, 225), (520, 250), (760, 215), (930, 260), (1040, 330), (1010, 430), (1060, 520), (1010, 590), (700, 640), (300, 620), (-40, 590)]
        s.water(poly=wob(curve(e + e[:1], 8), 6, 5), line=river, w=84, isles=[(600, 385, 120, 46), (240, 440, 88, 36), (420, 320, 46, 15), (800, 320, 54, 17), (440, 520, 40, 13), (820, 490, 46, 15)])
        s.reeds(260, 260, 60, 18, dry=False); s.reeds(985, 480, 40, 40, dry=False); s.wood(225, 425, 50, 18)
    return s.im


def fancheng_flood(): return _fancheng(False)
def fancheng_flood_after(): return _fancheng(True)


def xuchang_siege():
    s = Sheet(13)
    for a in (("ridge", -120, -50, 340), ("low", -100, 330, 280), ("peak", -80, 560, 250), ("low", 860, -70, 300), ("low", 330, -80, 250)): s.mount(*a)
    s.water(line=[(1240, -30), (1270, 130), (1225, 290), (1265, 450), (1230, 600), (1270, 800)], w=64)
    s.road([(660, 800), (640, 650), (655, 500), (640, 380), (648, 260)], 1.6); s.road([(640, 260), (420, 270), (200, 250), (-20, 280)]); s.road([(660, 260), (860, 275), (1060, 300)])
    s.mount("low", 350, 380, 190)
    s.wood(150, 420, 120, 50); s.wood(240, 130, 110, 40)
    s.field(800, 480, 170, 60); s.field(960, 610, 170, 56); s.field(330, 590, 160, 56); s.reeds(1180, 230, 24, 50, dry=False); s.reeds(1180, 530, 24, 50, dry=False)
    return s.im


def ye_final():
    s = Sheet(14)
    for a in (("ridge", -120, -60, 340), ("peak", 10, 20, 260), ("big", 1050, -80, 400), ("low", -120, 560, 300), ("ridge", 1080, 590, 340)): s.mount(*a)
    s.water(line=[(-30, 470), (200, 500), (430, 465), (660, 490), (900, 465), (1130, 505), (1380, 480)], w=48)
    s.road([(680, 800), (665, 640), (655, 490), (660, 340), (645, 200)], 1.6); s.road([(630, 215), (380, 240), (-20, 225)]); s.road([(670, 215), (960, 235), (1380, 215)])
    s.bridge(656, 488, 0, 1, 70, 20)
    s.wood(200, 360, 140, 52); s.wood(1140, 355, 140, 52); s.wood(1090, 600, 70, 30)
    s.field(380, 560, 170, 60); s.field(830, 570, 170, 60); s.field(880, 130, 140, 48); s.reeds(420, 520, 50, 14, dry=False); s.reeds(930, 515, 50, 14, dry=False)
    return s.im


def jianye_final():
    s = Sheet(15)
    for a in (("ridge", -120, -60, 330), ("big", 560, -90, 400), ("low", -80, 120, 260), ("ridge", 1060, 560, 330), ("peak", 1090, 330, 260), ("blue", 1150, 420, 230), ("low", 330, 640, 320), ("big", 640, 600, 330)): s.mount(*a)
    s.water(line=[(400, -30), (370, 90), (410, 220), (390, 350), (430, 480)], w=26)
    A = wob(curve([(-40, 520), (220, 470), (480, 375), (740, 260), (1000, 130), (1240, 40), (1400, -20)]), 5, 1); D = wob(curve([(-40, 690), (260, 645), (540, 540), (800, 410), (1060, 285), (1290, 180), (1400, 140)]), 5, 2)
    s.water(poly=A + D[::-1])
    s.road([(-20, 180), (130, 250), (270, 330), (350, 380)], 1.3); s.road([(530, -20), (520, 120), (500, 260), (470, 340)]); s.road([(860, 420), (940, 470), (1100, 480), (1380, 440)]); s.road([(960, 500), (900, 620), (930, 800)])
    s.wood(640, 180, 110, 40); s.wood(700, 560, 80, 36); s.wood(1200, 260, 80, 30)
    s.reeds(150, 470, 60, 14, dry=False); s.reeds(600, 300, 40, 14, dry=False); s.reeds(620, 535, 40, 12, dry=False)
    s.field(180, 190, 140, 50); s.field(1010, 560, 140, 48)
    return s.im


if __name__ == "__main__":
    out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    for n in sys.argv[2:] or ["bowang_fire", "zhuo_yt", "xiapi_defense", "hulao_liubei", "changban", "changsha", "luocheng", "dingjun_mountain", "fancheng_flood", "fancheng_flood_after", "xuchang_siege", "ye_final", "jianye_final"]: globals()[n]().save(out / f"{n}.png")
