"""효과음. 이름_1, 이름_2 … 는 같은 소리의 변주 (게임이 번갈아 쓴다)."""
from inst import *

S = {}


def put(name, x, peak=0.8, rev=0.0, sec=0.8):
    x = np.array(x, float)
    if rev:
        ir = room(sec, 5200, 9)[0]
        m = len(x) + len(ir)
        wet = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)
        x = np.pad(x, (0, len(ir))) + rev * wet
    loud = np.abs(x) > np.abs(x).max() * 0.003              # 들리지 않는 꼬리는 자른다
    x = x[:len(x) - loud[::-1].argmax()]
    k = min(len(x), int(0.02 * SR))
    x[-k:] *= np.linspace(1, 0, k)
    S[name] = norm(x, peak)


def lay(d, *parts):
    """(시각, 크기, 소리) 를 겹친다"""
    y = np.zeros(int(d * SR))
    for at, g, x in parts:
        i = int(max(at, 0) * SR)
        m = min(len(x), len(y) - i)
        if m > 0:
            y[i:i + m] += g * x[:m]
    return y


def burst(d, lo, hi, k):
    return norm(band(noise(d), lo, hi) * np.exp(-tt(d) / k))


def whoosh(d, f0, f1, q=1.6, peak=0.45):
    """지나가는 바람: 대역이 f0→f1 로 움직이는 잡음"""
    src = noise(d)
    t = np.linspace(0, 1, len(src))
    fs = np.geomspace(min(f0, f1) * 0.7, max(f0, f1) * 1.4, 7)
    c = np.log2(f0) + (np.log2(f1) - np.log2(f0)) * t
    y = sum(band(src, f / q, f * q) * np.exp(-((c - np.log2(f)) / 0.5) ** 2) for f in fs)
    return norm(y * np.where(t < peak, (t / peak) ** 2, (np.clip(1 - t, 0, 1) / (1 - peak)) ** 1.6))


def clang(f, d, v=1.0):
    t = tt(d)
    y = sum(np.sin(2 * np.pi * f * r * t + i) * np.exp(-t / (d * 0.3 / (1 + 0.35 * i))) / (1 + 0.3 * i)
            for i, r in enumerate((1, 1.73, 2.41, 3.19, 4.33, 5.71)))
    return norm(y + burst(d, 3000, 12000, 0.012) * 1.6) * v


def thud(f, d, v=1.0):
    t = tt(d)
    return norm(np.sin(2 * np.pi * np.cumsum(f * (1 + 1.2 * np.exp(-t / 0.02))) / SR) * np.exp(-t / (d * 0.25)) + burst(d, 80, 900, 0.025) * 0.5) * v


def rumble(d, lo, hi, a, r):
    y = band(noise(d), lo, hi)
    k = int(d * 14) + 2
    w = np.interp(np.arange(len(y)), np.linspace(0, len(y), k), rng.uniform(0.5, 1, k))
    return norm(y * w) * env(len(y), a, r)


def crackle(d, n):
    y = np.zeros(int(d * SR))
    for _ in range(n):
        k = int(rng.integers(60, 500))
        i = int(rng.integers(0, len(y) - k))
        y[i:i + k] += rng.standard_normal(k) * np.exp(-np.arange(k) / (k / 5)) * rng.uniform(0.2, 1) ** 2
    return norm(band(y, 900, 9000))


def growl(f, d):
    t = tt(d)
    fm = f * (1 + .35 * np.sin(np.pi * t / d)) * (1 + .03 * np.sin(2 * np.pi * 27 * t))
    ph = 2 * np.pi * np.cumsum(fm) / SR
    return sum(np.sin(k * ph) / k for k in range(1, 14)) * env(len(t), .15, 1.0) * (0.7 + .3 * np.sin(2 * np.pi * 23 * t)) * 0.4


def wrap(x, f=0.6):
    """양 끝을 겹쳐 이음매 없는 고리로"""
    k = int(f * SR)
    w = np.linspace(0, 1, k)
    y = x[:-k].copy()
    y[:k] = y[:k] * np.sqrt(w) + x[-k:] * np.sqrt(1 - w)
    return y


def notes(text, step, g, fn, at=0.0):
    return [(at + step * i, g, fn(hz(n))) for i, n in enumerate(text.split())]


def build():
    u = rng.uniform
    # ---- 화면
    put("ui_click", lay(0.16, (0, 1, wood(0.9, 1150)), (0, .35, rim(0.5))), 0.45)
    put("ui_seal", lay(0.5, (0, 1, thud(120, 0.3)), (0.004, .5, wood(0.8, 520)), (0, .25, burst(0.1, 500, 3000, 0.015))), 0.75, 0.15)
    put("ui_open", lay(0.5, (0, .5, whoosh(0.32, 900, 3200)), (0.2, .7, wood(0.7, 760))), 0.5, 0.1)
    put("ui_deny", lay(0.35, (0, 1, wood(0.9, 330)), (0.11, 1, wood(0.9, 280))), 0.5)
    for i in (1, 2, 3):
        put(f"page_{i}", lay(0.6, (0, 1, whoosh(0.42 + 0.04 * i, 1500 + 200 * i, 4800, 1.9, 0.55)), (0.06, .3, crackle(0.35, 40)), (0.36, .35, thud(190, 0.12))), 0.5)
    put("brush", lay(0.9, (0, 1, whoosh(0.85, 700, 2600, 2.0, 0.35)), (0.05, .2, crackle(0.6, 60))), 0.5, 0.15)
    put("select", lay(0.5, (0, .8, pluck(hz("A4"), 0.1, 0.8, 0.5, 0.3)), (0.05, .7, pluck(hz("D5"), 0.1, 0.8, 0.5, 0.3))), 0.45, 0.1)
    put("stamp", lay(0.6, (0, 1, thud(85, 0.45)), (0, .6, rim(1))), 0.75, 0.25)
    put("equip", lay(0.6, (0, .6, clang(1450, 0.35, 0.8)), (0.07, .5, clang(1900, 0.4, 0.7)), (0, .6, thud(160, 0.15))), 0.5, 0.1)
    put("coin", lay(0.8, *[(0.055 * i, 0.8 - 0.08 * i, clang(3300 + 420 * ((i * 7) % 4), 0.4)) for i in range(6)]), 0.45, 0.12)
    put("year", bell(hz("D4"), 1, 3.0) + 0.4 * gong(1, 147, 3.0), 0.55, 0.4, 1.8)
    put("levelup", lay(2.2, *notes("D4 F#4 A4 B4 D5 F#5 A5", .09, .8, lambda f: pluck(f, 0.4, 0.95, 0.65, 0.8)), (0.6, .45, bell(hz("D6"), 1, 1.5))), 0.6, 0.35, 1.4)
    put("reward", lay(2.2, (0, .8, bigdrum(0.7, 70)), *notes("G4 B4 D5 G5", .07, .7, lambda f: pluck(f, 0.4, 0.9, 0.6, 0.8)), (0.28, .5, cymbal(0.5, 1.2))), 0.6, 0.3, 1.2)
    # ---- 이동
    for i in (1, 2, 3):
        put(f"step_{i}", lay(0.36, *[p for _ in range(5) for a, g in [(u(0, .16), u(.4, 1))]
                                     for p in ((a, .6 * g, thud(95 + 15 * i, 0.1)), (a, .3 * g, burst(0.07, 500, 3500, 0.014)))]), 0.32)
        put(f"hoof_{i}", lay(0.45, *[p for a, g in ((0, .7), (0.07, .9), (0.15, 1), (0.25, .6))
                                     for p in ((a + u(0, .015), g, thud(150 + 12 * i, 0.1)), (a, .35 * g, wood(1, 420 + 30 * i)))]), 0.42)
    put("march", lay(2.5, *[(k * 0.4 + u(0, .03), u(.5, 1), thud(90, 0.14)) for k in range(6) for _ in range(3)], *[(k * 0.8, .8, tom(.8, 100)) for k in range(3)]), 0.5, 0.2)
    # ---- 무기
    for i in (1, 2, 3):
        put(f"swing_{i}", whoosh(0.2 + 0.02 * i, 700 + 120 * i, 3000 + 300 * i, 1.7, 0.6), 0.4)
        put(f"hit_{i}", lay(0.55, (0, 1, thud(105 + 12 * i, 0.3)), (0, .5, clang(1250 + 260 * i, 0.4)), (0, .6, burst(0.16, 400, 4200, 0.022))), 0.75, 0.1)
        put(f"arrow_{i}", lay(0.4, *[p for _ in range(6) for a, g in [(u(0, .13), u(.5, 1))]
                                     for p in ((a, g, thud(210 + 25 * i, 0.1)), (a, .5 * g, rim(.8)))]), 0.6, 0.08)
        put(f"bow_{i}", lay(0.75, *[(u(0, .1), u(.4, .8), pluck(150 + 20 * i, 0.02, .9, .3, 0.05)) for _ in range(5)], (0.06, .8, whoosh(0.5, 3800, 1500, 1.6, 0.25))), 0.55)
    put("hit_heavy", lay(1.0, (0, 1, bigdrum(1, 58, .8)), (0, .5, clang(900, 0.6)), (0, .7, burst(0.3, 200, 3500, 0.045))), 0.88, 0.18)
    put("crit", lay(1.5, (0, .5, whoosh(0.16, 1200, 5000)), (0.12, 1, bigdrum(1, 50, 1.1)), (0.12, .75, clang(1700, 1.1)), (0.12, .6, cymbal(.8, .9))), 0.92, 0.3, 1.2)
    put("miss", whoosh(0.34, 2600, 900, 1.7, 0.3), 0.4)
    put("fall", lay(0.9, (0, .8, thud(75, 0.4)), (0.12, .6, thud(100, 0.25)), (0.05, .25, rumble(0.5, 300, 2200, .05, .4)), (0.2, .25, clang(1100, 0.4))), 0.65, 0.15)
    put("gate_hit", lay(0.9, (0, 1, thud(70, 0.5)), (0, .6, wood(1, 240)), (0.01, .3, crackle(0.3, 25))), 0.8, 0.25)
    put("gate_break", lay(2.2, (0, 1, bigdrum(1, 45, 1.4)), *[(u(.02, .8), u(.3, .8), wood(1, u(160, 420))) for _ in range(16)],
                          (0, .6, crackle(1.2, 170)), (0.1, .5, rumble(1.6, 40, 400, .02, 1.3))), 0.92, 0.3, 1.3)
    # ---- 계책
    put("cutin", lay(1.2, (0, .7, whoosh(0.3, 600, 3800, 1.8, 0.8)), (0.24, 1, bigdrum(1, 60)), (0.24, .4, cymbal(.7, .9))), 0.8, 0.25)
    put("cast", lay(1.4, *notes("A5 C6 D6 F6", .06, .6, lambda f: bell(f, 1, 1.0)), (0, .5, whoosh(0.6, 900, 4200))), 0.5, 0.35, 1.2)
    put("fire", lay(1.9, (0, .7, whoosh(0.5, 300, 1500, 2.0, 0.7)), (0.3, 1, rumble(1.5, 60, 900, .05, 1.2)), (0.35, .6, crackle(1.4, 130)), (0.32, .7, thud(60, 0.6))), 0.85, 0.15)
    put("ignite", lay(0.9, (0, 1, whoosh(0.5, 400, 1800, 2.0, 0.35)), (0.1, .5, crackle(0.7, 45))), 0.5)
    put("steam", rumble(1.1, 2500, 11000, .03, 1.0), 0.4)
    put("thunder", lay(3.0, (0, 1, burst(0.2, 500, 12000, 0.03)), (0.02, 1, rumble(2.8, 30, 320, .01, 2.6)), (0, .5, crackle(0.25, 60))), 0.92, 0.35, 1.8)
    put("water", lay(2.4, (0, 1, rumble(2.2, 120, 1600, .5, 1.3)), (0.2, .35, rumble(2.0, 2500, 9000, .5, 1.4))), 0.8, 0.2)
    put("rock", lay(1.9, (0, .6, rumble(1.7, 35, 260, .05, 1.2)), *[(0.1 + 0.16 * i + u(0, .07), u(.5, 1), thud(u(55, 110), .3)) for i in range(8)], (0.2, .25, crackle(1.4, 90))), 0.88, 0.2)
    put("quake", rumble(3.0, 22, 150, .3, 1.8), 0.9, 0.15)
    put("dragon", lay(2.4, (0, 1, np.tanh(3 * sum(growl(f, 2.0) for f in (58, 87, 117)))), (0, .5, rumble(2.2, 90, 1200, .3, 1.4)), (0.2, .3, crackle(1.8, 120))), 0.88, 0.35, 1.5)
    put("rally", lay(2.4, *[(k, g, bigdrum(g, 62)) for k, g in ((0, .8), (.18, .8), (.36, 1))],
                     (0.36, .5, brass(hz("D4"), 1.0, .9)), (0.36, .4, brass(hz("A4"), 1.0, .9)), (0.36, .3, cymbal(.6, 1.2))), 0.82, 0.3, 1.2)
    put("buff", lay(1.5, *notes("D5 A5 D6", .05, .6, lambda f: bell(f, 1, .9)), (0, .4, whoosh(0.5, 600, 2600))), 0.5, 0.3, 1.2)
    put("debuff", lay(1.3, (0, .8, bowed(hz("Eb4"), 0.3, .8)), (0.18, .9, bowed(hz("A3"), 0.5, .8)), (0, .5, thud(60, .5))), 0.5, 0.3, 1.2)
    put("heal", lay(1.9, *notes("G4 B4 D5 G5", .08, .6, lambda f: pluck(f, 0.4, .75, .5, .8)), (0.2, .35, bell(hz("G6"), 1, 1.2))), 0.5, 0.35, 1.3)
    put("rout", lay(1.5, *[(0.13 * i, .9 - .1 * i, tom(.9, 120 - 9 * i)) for i in range(6)], (0.1, .4, bowed(hz("E4"), .2, .7)), (0.35, .4, bowed(hz("C4"), .5, .7))), 0.6, 0.25)
    # ---- 차례
    put("turn_player", lay(1.8, (0, 1, bigdrum(1, 60)), (0.22, .8, bigdrum(.8, 60)), (0.22, .3, bell(hz("D5"), 1, 1.2))), 0.7, 0.25)
    put("turn_enemy", lay(2.2, (0, .9, brass(hz("D3"), .9, .9)), (0, .6, brass(hz("A2"), .9, .9)), (0, .9, bigdrum(1, 48, 1.4))), 0.7, 0.35, 1.4)
    put("opening", lay(4.2, (0, 1, gong(1, 82, 4.0)), (0, .9, bigdrum(1, 48, 1.5)), (0.5, .55, brass(hz("D3"), 1.3, 1)), (0.5, .45, brass(hz("A3"), 1.3, 1))), 0.85, 0.3, 1.8)
    # ---- 계속 도는 소리
    d = 8.6
    sw = np.interp(np.arange(int(d * SR)), np.linspace(0, d * SR, 14), u(.35, 1, 14))
    loops = {"amb_rain": band(noise(d), 700, 9000) * 0.5 + band(noise(d), 200, 900) * 0.25 + crackle(d, 2600),
             "amb_wind": band(noise(d), 180, 900) * sw + band(noise(d), 900, 2400) * 0.25 * sw ** 2,
             "amb_fire": norm(band(noise(d), 60, 500)) * 0.4 + crackle(d, 520)}
    for k, x in loops.items():
        S[k] = norm(wrap(x), 0.5)
    return S
