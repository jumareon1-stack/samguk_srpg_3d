"""악기·타악·잔향 합성 (numpy). 표본 음원 없이 모두 계산으로 만든다."""
import numpy as np

SR = 44100
rng = np.random.default_rng(1800)
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(n):
    """'Bb3' -> Hz"""
    s = NAMES[n[0]] + n.count("#") - n[1:].count("b")
    return 440.0 * 2 ** ((s + 12 * (int(n[-1]) + 1) - 69) / 12)


def tt(d):
    return np.arange(int(d * SR)) / SR


def noise(d):
    return rng.standard_normal(int(d * SR))


def band(x, lo=0.0, hi=SR / 2, soft=0.35):
    """부드러운 대역 통과 (옥타브 단위 경사)"""
    m = len(x) + 2048
    X = np.fft.rfft(x, m)
    f = np.maximum(np.fft.rfftfreq(m, 1 / SR), 1e-3)
    g = np.ones_like(f)
    k = soft * 0.35
    if lo > 0:
        g *= 1 / (1 + np.exp(np.clip(-np.log2(f / lo) / k, -60, 60)))
    if hi < SR / 2:
        g *= 1 / (1 + np.exp(np.clip(np.log2(f / hi) / k, -60, 60)))
    return np.fft.irfft(X * g, m)[:len(x)]


def env(n, a, r):
    e = np.ones(n)
    a, r = min(int(a * SR), n // 2), min(int(r * SR), n // 2)
    if a:
        e[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    if r:
        e[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return e


def norm(x, p=1.0):
    return x * (p / max(np.abs(x).max(), 1e-9))


# ------------------------------------------------------------------ 가락 악기

def pluck(f, d, v=1.0, bright=0.5, ring=1.0, bend=0.0):
    """가야금·쟁: Karplus-Strong, 농현(bend: 끝에서 흔들기)"""
    d = d + 1.3 * ring + 0.1
    N = max(int(SR / f), 8)
    b = band(rng.uniform(-1, 1, max(N * 4, 64)), 0, 900 + 7000 * bright * (0.5 + 0.5 * v))[:N]
    b -= b.mean()
    per = int(d * SR / N) + 4
    g = 0.5 ** (1.0 / (f * 0.42 * ring * (220 / f) ** 0.35))
    s = 0.12 + 0.3 * (1 - bright)
    out = np.empty((per, N))
    for i in range(per):
        out[i] = b
        b = g * ((1 - s) * b + s * np.roll(b, 1))
    x = out.ravel()
    t = tt(d)
    cents = bend * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.18) / 0.3, 0, 1) + 14 * np.exp(-t / 0.03)
    # 한 주기는 N 표본이고 roll 이 위상을 s 표본씩 늦추므로 실제 주기는 N + s
    pos = np.cumsum(f * 2 ** (cents / 1200) * (N + s) / SR)
    y = np.interp(pos, np.arange(len(x)), x)
    y = y + band(y, 90, 420) * 0.6
    return norm(y * env(len(y), 0.001, 0.25)) * v


def _tone(f, d, amps, vib=0.0, vf=5.4, scoop=0.0, delay=0.25):
    t = tt(d)
    c = vib * np.sin(2 * np.pi * vf * t + rng.uniform(0, 6)) * np.clip((t - delay) / 0.35, 0, 1) - scoop * np.exp(-t / 0.045)
    ph = 2 * np.pi * np.cumsum(f * 2 ** (c / 1200)) / SR
    y = np.zeros(len(t))
    for i, a in enumerate(amps):
        if a and f * (i + 1) < 15000:
            y += a * np.sin((i + 1) * ph)
    return y


def flute(f, d, v=1.0):
    """대금·소: 숨소리 섞인 부드러운 관악"""
    d += 0.12
    y = _tone(f, d, [1, 0.42, 0.2, 0.07, 0.04], vib=16, vf=4.8, scoop=70)
    t = tt(d)
    n = norm(band(noise(d), f * 0.9, f * 3.2)) * 0.07 + norm(band(noise(d), 2500, 7000)) * 0.015
    puff = norm(band(noise(d), 600, 3000)) * np.exp(-t / 0.03) * 0.15
    trem = 1 + 0.10 * np.sin(2 * np.pi * 4.8 * t) * np.clip((t - 0.3) / 0.4, 0, 1)
    return (norm(y) * trem + n + puff) * env(len(y), 0.055, 0.12) * v


def _formant(f, n, peaks):
    k = np.arange(1, n + 1) * f
    return sum(a * np.exp(-((k - c) / w) ** 2) for c, w, a in peaks) + 0.10


def bowed(f, d, v=1.0):
    """해금·얼후"""
    d += 0.1
    n = int(min(24, 9000 // f))
    a = (1 / np.arange(1, n + 1) ** 0.85) * _formant(f, n, [(520, 380, 1.0), (1250, 420, 0.75), (2700, 700, 0.4)])
    y = norm(_tone(f, d, a, vib=24, vf=5.7, scoop=45, delay=0.15)) + norm(band(noise(d), 1800, 5200)) * 0.02
    return y * env(len(y), 0.07, 0.11) * v


def spic(f, d, v=1.0):
    """저현 스타카토 (긴박한 바탕 가락)"""
    d = min(d, 0.22) + 0.06
    n = int(min(22, 5200 // f))
    k = np.arange(1, n + 1)
    y = band(_tone(f, d, 1 / k ** 0.9) + _tone(f * 1.004, d, 1.0 / k), 50, 900 + 1500 * v)
    return norm(y) * np.exp(-tt(d) / 0.11) * env(len(y), 0.006, 0.05) * v


def pad(f, d, v=1.0):
    d += 0.9
    y = sum(_tone(f * 2 ** (c / 1200), d, 1 / np.arange(1, 9) ** 1.7) for c in (-7, 0, 6))
    return norm(y) * env(len(y), 0.5, 0.95) * v


def brass(f, d, v=1.0):
    """나발·각(角): 세게 불수록 밝아진다"""
    d += 0.08
    n = int(min(26, 9000 // f))
    k = np.arange(1, n + 1)
    dull = _tone(f, d, np.exp(-k / 2.2), scoop=40)
    lit = _tone(f, d, np.exp(-k / 7.5), vib=7, scoop=40) + _tone(f * 1.005, d, np.exp(-k / 6.5), scoop=30)
    e = env(len(dull), 0.06, 0.12) * (0.72 + 0.28 * np.exp(-tt(d) / 0.16))
    return (norm(dull) * 0.6 + norm(lit) * e * (0.35 + 0.5 * v)) * e * v


# ------------------------------------------------------------------ 타악

def bigdrum(v=1.0, f=52, d=1.1):
    t = tt(d)
    ph = 2 * np.pi * np.cumsum(f + f * 0.95 * np.exp(-t / 0.035)) / SR
    y = np.sin(ph) * np.exp(-t / 0.28) + 0.35 * np.sin(ph * 1.59) * np.exp(-t / 0.12)
    y += band(noise(d), 120, 1400) * np.exp(-t / 0.018) * 0.9 * v
    return norm(np.tanh(1.6 * y)) * env(len(y), 0.0005, 0.2) * v


def tom(v=1.0, f=115):
    t = tt(0.5)
    ph = 2 * np.pi * np.cumsum(f * (1 + 0.7 * np.exp(-t / 0.02))) / SR
    y = np.sin(ph) * np.exp(-t / 0.11) + band(noise(0.5), 300, 2600) * np.exp(-t / 0.012) * 0.7
    return norm(y) * env(len(y), 0.0005, 0.1) * v


def rim(v=1.0):
    t = tt(0.12)
    y = band(noise(0.12), 900, 5200) * np.exp(-t / 0.012) + 0.6 * np.sin(2 * np.pi * 640 * t) * np.exp(-t / 0.02)
    return norm(y) * env(len(y), 0.0003, 0.03) * v


def wood(v=1.0, f=980):
    t = tt(0.2)
    y = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.032) + 0.4 * np.sin(2 * np.pi * f * 2.71 * t) * np.exp(-t / 0.014)
    return norm(y) * env(len(y), 0.0006, 0.05) * v


def shaker(v=1.0):
    t = tt(0.09)
    return norm(band(noise(0.09), 5000, 12000)) * np.sin(np.pi * t / 0.09) ** 2 * v * 0.5


def cymbal(v=1.0, d=1.8):
    t = tt(d)
    y = band(noise(d), 3000, 13000) * np.exp(-t / (0.28 * d))
    y += sum(np.sin(2 * np.pi * f * t + i) for i, f in enumerate((3170, 4310, 5230, 6890))) * 0.12 * np.exp(-t / 0.35)
    return norm(y) * env(len(y), 0.002, 0.3) * v


def gong(v=1.0, f=88, d=5.0):
    t = tt(d)
    y = np.zeros(len(t))
    for i, r in enumerate((1, 1.48, 2.03, 2.51, 2.98, 3.63, 4.21, 5.4, 6.7)):
        rise = 1 - np.exp(-t / (0.01 + 0.045 * i))
        y += np.sin(2 * np.pi * f * r * t + i * 1.7) * rise * np.exp(-t / (d * 0.34 / (1 + 0.22 * i))) / (1 + 0.28 * i)
    y += norm(band(noise(d), 900, 6000)) * (1 - np.exp(-t / 0.08)) * np.exp(-t / 0.5) * 0.5
    return norm(y) * env(len(y), 0.002, 0.8) * v


def bell(f, v=1.0, d=2.2):
    t = tt(d)
    y = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / (d * k))
            for r, a, k in ((1, 1, .32), (2.0, .5, .22), (3.01, .28, .14), (4.2, .2, .08), (5.43, .12, .05)))
    return norm(y) * env(len(y), 0.001, 0.3) * v


# ------------------------------------------------------------------ 자리 놓기 · 잔향

def room(sec=1.9, bright=5200, seed=5):
    r = np.random.default_rng(seed)
    n = int(sec * SR)
    t = np.arange(n) / SR
    out = []
    for _ in range(2):
        h = band(r.standard_normal(n) * np.exp(-6.9 * t / sec), 160, bright) * np.clip(t / 0.012, 0, 1)
        out.append(h / np.sqrt((h ** 2).sum()))
    return out


BUS = {"pluck": "pluck", "flute": "wind", "bowed": "string", "brass": "brass"}      # 가락 악기 → 믹서 줄


class Track:
    """악기 줄(stem)마다 따로 담는다. loop=True 면 꼬리가 처음으로 되감긴다. 섞는 일은 soundcraft.py 가 한다."""

    def __init__(self, bpm, beats, loop=True, tail=0.0):
        self.spb = 60.0 / bpm
        self.n = int(round(beats * self.spb * SR)) + (0 if loop else int(tail * SR))
        self.loop = loop
        self.stems = {}

    def add(self, x, beat, gain=1.0, pan=0.0, bus="drums", human=0.006):
        buf = self.stems.setdefault(bus, np.zeros((2, self.n)))
        i = int((beat * self.spb + rng.uniform(-human, human)) * SR)
        i = i % self.n if self.loop else max(i, 0)
        a = (pan + 1) * np.pi / 4
        for c, g in enumerate((np.cos(a), np.sin(a))):
            y, at = x * gain * g * 1.2, i
            while len(y) and at < self.n:
                m = min(len(y), self.n - at)
                buf[c, at:at + m] += y[:m]
                y, at = y[m:], 0
                if not self.loop:
                    break

    def line(self, fn, text, beat=0.0, gain=1.0, pan=0.0, **kw):
        """'A4:2 D5:1.5 -:.5 | …' 을 차례로 놓는다. 끝 '!' 는 강세."""
        for tok in text.replace("|", " ").split():
            n, d = tok.split(":")
            acc = d.endswith("!")
            d = float(d.rstrip("!"))
            if n != "-":
                v = min(1.0, rng.uniform(0.78, 0.9) + 0.12 * acc)
                self.add(fn(hz(n), d * self.spb, v, **kw), beat, gain, pan, BUS[fn.__name__])
            beat += d

    def mix(self, level=-19.0, wet=1.0, decay=1.9):
        """믹스 지시: 목표 크기(dB RMS), 잔향 양, 잔향 길이(초)"""
        self.level, self.wet, self.decay = level, wet, decay
        return self
