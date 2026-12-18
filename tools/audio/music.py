"""배경음악 작곡표. 다섯 음 음계(평조·계면조 풍)로 쓴 창작곡이다."""
from inst import *


def arp(t, notes, beat, step=0.5, gain=0.3, pan=-0.25, **kw):
    for i, n in enumerate(notes.split()):
        if n != "-":
            t.add(pluck(hz(n), step * t.spb, 0.62 + 0.25 * (i % 4 == 0), **kw), beat + i * step, gain, pan + 0.06 * (i % 3), "pluck")


def chords(t, prog, gain=0.12):
    """마디마다 화음 하나"""
    for i, c in enumerate(prog.split("|")):
        for j, n in enumerate(c.split()):
            t.add(pad(hz(n), 4 * t.spb, 0.9), i * 4, gain * (1.25 if j == 0 else 0.8), (-0.5, 0.5, 0.15, -0.2)[j % 4], "pad")


DM, C_, BB = "D3 A3 D4 F4 A4 F4 D4 A3", "C3 G3 C4 D4 G4 D4 C4 G3", "Bb2 F3 D4 F4 A4 F4 D4 F3"
F_, GM, AM = "F3 C4 F4 A4 C5 A4 F4 C4", "G2 D3 G3 D4 G4 D4 G3 D3", "A2 E3 A3 C4 E4 C4 A3 E3"


def title():
    t = Track(66, 64)
    for i, a in enumerate([DM, DM, BB, C_, DM, F_, C_, DM, BB, C_, AM, DM, GM, BB, C_, DM]):
        arp(t, a, i * 4, gain=0.27, bright=0.45, bend=6)
    chords(t, "D2 A2 F3|D2 A2 F3|Bb1 F2 D3|C2 G2 E3|D2 A2 F3|F2 C3 A3|C2 G2 E3|D2 A2 D3|"
              "Bb1 F2 D3|C2 G2 E3|A1 E2 C3|D2 A2 F3|G1 D2 G2|Bb1 F2 D3|C2 G2 E3|D2 A2 D3", gain=0.15)
    t.line(flute, "A4:2! D5:1.5 C5:.5 | A4:3 G4:1 | F4:1.5 G4:.5 A4:1 C5:1 | G4:3.5 -:.5 |"
                  "A4:1 C5:1 D5:1.5! F5:.5 | F5:1 D5:1 C5:2 | D5:1 C5:.5 A4:.5 G4:1 E4:1 | D4:3.5 -:.5", 0, 0.30, 0.2)
    t.line(bowed, "F5:2! D5:1 F5:1 | G5:3! F5:.5 D5:.5 | C5:1.5 D5:.5 C5:1 A4:1 | A4:3.5 -:.5 |"
                  "G4:1 A4:.5 C5:.5 D5:2 | F5:1.5! D5:.5 C5:1 D5:1 | E5:1 C5:1 G4:1 C5:1 | D5:3.5 -:.5", 32, 0.25, 0.1)
    t.line(flute, "D4:3 -:1 | G4:3 -:1 | E4:3 -:1 | D4:3 -:1 | D4:3 -:1 | F4:3 -:1 | E4:3 -:1 | A4:3 -:1", 32, 0.12, -0.35)
    for b, v in ((0, .9), (16, .5), (32, 1), (48, .6), (62, .35), (63, .5)):
        t.add(bigdrum(v), b, 0.36, 0, "drums")
    t.add(gong(0.8), 0, 0.17, 0.3, "drums")
    t.add(gong(0.7, 110), 32, 0.12, -0.3, "drums")
    return t.mix(-20, 1.1, 2.4)


def world():
    t = Track(76, 64)
    g, e, c = "G2 D3 G3 B3 D4 B3 G3 D3", "E3 B3 E4 G4 B4 G4 E4 B3", "C3 G3 C4 E4 G4 E4 C4 G3"
    d, am, bm = "D3 A3 D4 E4 A4 E4 D4 A3", "A2 E3 A3 C4 E4 C4 A3 E3", "B2 D3 G3 B3 D4 B3 G3 D3"
    for i, a in enumerate([g, e, c, d, g, e, am, d, c, d, bm, e, c, g, d, g]):
        arp(t, a, i * 4, gain=0.23, bright=0.35, bend=5)
    chords(t, "G2 D3 B3|E2 B2 G3|C2 G2 E3|D2 A2 A3|G2 D3 B3|E2 B2 G3|A1 E2 C3|D2 A2 A3|"
              "C2 G2 E3|D2 A2 A3|B1 G2 D3|E2 B2 G3|C2 G2 E3|G2 D3 B3|D2 A2 A3|G2 D3 B3", gain=0.12)
    t.line(flute, "B4:1.5 D5:.5 E5:2 | D5:1 B4:1 A4:2 | G4:1 A4:.5 B4:.5 D5:1 B4:1 | A4:3 -:1 |"
                  "B4:1.5 D5:.5 G5:2! | E5:1 D5:1 B4:2 | A4:1 B4:.5 A4:.5 G4:1 E4:1 | A4:3 -:1", 0, 0.25, 0.25)
    t.line(pluck, "E5:1 G5:1 E5:1 D5:1 | A5:2! E5:1 D5:1 | B4:1 D5:.5 E5:.5 D5:2 | E5:3 -:1 |"
                  "G5:1 E5:1 D5:1 E5:1 | D5:1 B4:1 G4:2 | A4:1 B4:.5 D5:.5 A4:1 B4:1 | G4:3 -:1", 32, 0.33, 0.2, bright=0.55, ring=1.3, bend=16)
    t.line(bowed, "-:4 | -:4 | G4:4 | G4:3 -:1 | E4:4 | D4:4 | D4:4 | D4:3 -:1", 32, 0.10, -0.35)
    for i in range(0, 64, 8):
        t.add(wood(0.5, 820), i + 3, 0.10, 0.45, "drums")
        t.add(bigdrum(0.4, 60), i, 0.17, 0, "drums")
    return t.mix(-21.5, 1.1, 2.0)


def prep():
    t = Track(92, 64)
    am, g, f, em, dm, c = "A2 E3 A3 C4", "G2 D3 G3 D4", "F2 C3 A3 C4", "E2 B2 G3 E4", "D3 A3 D4 A3", "C3 G3 C4 G3"
    for i, a in enumerate([am, am, g, am, f, g, em, am, dm, am, g, c, f, g, em, am]):
        n = a.split()
        arp(t, " ".join([n[0], "-", n[2], n[1], n[3], n[2], n[1], n[2]]), i * 4, gain=0.28, bright=0.3, ring=0.6)
        t.add(bigdrum(0.6, 58), i * 4, 0.24, 0, "drums")
        t.add(tom(0.5), i * 4 + 2.5, 0.13, 0.2, "drums")
        for k in (1, 3):
            t.add(wood(0.55), i * 4 + k, 0.085, 0.45, "drums")
        for k in np.arange(0, 4, 0.5):
            t.add(shaker(0.5 + 0.3 * (k % 1)), i * 4 + k, 0.05, -0.5, "drums")
    chords(t, "A2 E3|A2 E3|G2 D3|A2 E3|F2 C3|G2 D3|E2 B2|A2 E3|D2 A2|A2 E3|G2 D3|C2 G2|F2 C3|G2 D3|E2 B2|A2 E3", gain=0.09)
    t.line(pluck, "A4:1 C5:.5 D5:.5 E5:1 D5:1 | C5:.5 A4:.5 G4:1 A4:2 | G4:1 A4:.5 C5:.5 D5:1 C5:1 | A4:3 -:1 |"
                  "C5:1 D5:.5 E5:.5 G5:1! E5:1 | D5:.5 C5:.5 D5:1 G4:2 | E4:.5 G4:.5 A4:1 G4:1 E4:1 | A4:3 -:1", 0, 0.30, 0.15, bright=0.55, bend=10)
    t.line(flute, "D5:1.5 E5:.5 D5:1 A4:1 | C5:2 A4:2 | G4:1 A4:.5 C5:.5 D5:1 G5:1 | E5:3 -:1 |"
                  "C5:1 A4:1 C5:1 D5:1 | D5:1.5 C5:.5 G4:2 | A4:1 G4:.5 E4:.5 G4:1 B4:1 | A4:3 -:1", 32, 0.20, 0.25)
    return t.mix(-21, 1.0, 1.5)


# ------------------------------------------------------------------ 전투

HITS = {"full": [(0, 1), (1.5, .6), (2, .8), (3, .55), (3.5, .7)],
        "half": [(0, 1), (2.5, .6)],
        "roll": [(0, 1), (1, .7), (2, .8), (2.5, .7), (3, .85), (3.25, .7), (3.5, .9), (3.75, .95)]}


def drums(t, bar, kind="full", v=1.0):
    b = bar * 4
    for k, a in HITS[kind]:
        t.add(bigdrum(a * v), b + k, 0.42, 0, "drums", 0.004)
    if kind != "half":
        for k in np.arange(0.5, 4, 1.0):
            t.add(tom(0.65 * v, 130 + 20 * (k % 2)), b + k, 0.17, 0.3 - 0.2 * (k % 3), "drums", 0.004)
        for k in (1, 3):
            t.add(rim(0.8 * v), b + k, 0.14, -0.3, "drums", 0.004)
    for k in np.arange(0, 4, 0.5):
        t.add(shaker(0.6), b + k, 0.06, 0.5, "drums", 0.004)


def ostinato(t, bar, root, pat, gain=0.26):
    f = hz(root)
    ratio = {"1": 1.0, "5": 1.5, "8": 2.0}
    for i, p in enumerate(pat.split()):
        if p != "-":
            v = 0.95 if i in (0, 3, 6) else 0.65
            t.add(spic(f * ratio[p], 0.5 * t.spb, v), bar * 4 + i * 0.5, gain, -0.25, "low", 0.003)
            t.add(spic(f * ratio[p] * 2, 0.5 * t.spb, v * 0.7), bar * 4 + i * 0.5, gain * 0.5, 0.3, "low", 0.003)


def battle():
    t = Track(132, 128)
    roots = ("E2 E2 G2 A2 E2 E2 D2 E2  E2 G2 A2 D2 E2 G2 D2 E2 "
             "C2 D2 E2 E2 C2 D2 B1 B1  E2 G2 A2 D2 C2 D2 E2 E2").split()
    for i, r in enumerate(roots):
        ostinato(t, i, r, "1 1 8 1 1 8 1 5" if i % 4 != 3 else "1 1 8 1 5 5 8 8")
        drums(t, i, "half" if 16 <= i < 20 else "roll" if i % 8 == 7 else "full")
    a = ("E5:1.5! D5:.5 B4:1 D5:1 | E5:1 G5:1 E5:2 | D5:1.5 B4:.5 A4:1 B4:1 | A4:1 G4:.5 A4:.5 E4:2 |"
         "E5:1.5! D5:.5 B4:1 D5:1 | E5:1 G5:1 A5:2! | G5:1 E5:.5 D5:.5 B4:1 D5:1 | E5:3 -:1")
    t.line(bowed, a, 0, 0.30, 0.1)
    t.line(bowed, "E5:1.5! D5:.5 B4:1 D5:1 | G5:1 B5:1 G5:2 | E5:1.5 D5:.5 E5:1 A5:1 | A5:1 G5:.5 E5:.5 D5:2 |"
                  "E5:1.5! D5:.5 B4:1 D5:1 | G5:1 A5:1 B5:2! | A5:1 G5:.5 E5:.5 D5:1 B4:1 | E5:3 -:1", 32, 0.25, 0.2)
    t.line(brass, "E4:3! D4:1 | G4:3 -:1 | A4:2 G4:2 | D4:3 -:1 | E4:3! D4:1 | G4:2 A4:2 | D4:2 G4:2 | E4:3 -:1", 32, 0.24, -0.2)
    t.line(flute, "G5:2 E5:1 G5:1 | A5:2! G5:1 D5:1 | E5:1.5 D5:.5 B4:2 | B4:1 D5:1 E5:2 |"
                  "G5:2 E5:1 G5:1 | A5:1.5! B5:.5 A5:1 G5:1 | B5:3! A5:1 | B5:2 -:2", 64, 0.30, 0.2)
    t.line(brass, "E4:1.5! E4:.5 G4:1 A4:1 | B4:3! A4:.5 G4:.5 | A4:1.5 A4:.5 B4:1 D5:1 | A4:3 -:1 |"
                  "G4:1.5 G4:.5 A4:1 B4:1 | A4:1.5 B4:.5 D5:2! | E5:3! D5:.5 B4:.5 | E5:2 -:2", 96, 0.30, 0.0)
    t.line(bowed, "B4:4 | D5:4 | E5:4 | D5:3 -:1 | G5:4 | A5:4 | B5:4 | B5:2 -:2", 96, 0.15, 0.35)
    for b, v in ((0, .9), (32, 1), (64, .7), (96, 1)):
        t.add(cymbal(v), b, 0.15, 0.35, "drums")
    t.add(gong(0.9, 82), 0, 0.15, -0.3, "drums")
    t.add(gong(0.9, 82), 96, 0.15, -0.3, "drums")
    return t.mix(-18.5, 0.9, 1.5)


def decisive():
    t = Track(144, 128)
    roots = ("D2 D2 F2 C2 D2 D2 Bb1 C2  D2 F2 G2 C2 Bb1 C2 D2 D2 "
             "Bb1 Bb1 C2 C2 D2 D2 A1 A1  D2 F2 G2 C2 Bb1 C2 D2 D2").split()
    for i, r in enumerate(roots):
        ostinato(t, i, r, "1 8 1 1 8 1 5 8" if i % 2 == 0 else "1 8 1 1 8 1 8 5", 0.29)
        drums(t, i, "roll" if i % 4 == 3 else "full")
        t.add(bigdrum(0.9, 44, 1.5), i * 4, 0.25, 0, "drums")
    t.line(brass, "D4:1.5! D4:.5 F4:1 G4:1 | A4:3! G4:1 | C5:1.5 A4:.5 G4:1 F4:1 | G4:3 -:1 |"
                  "D4:1.5! D4:.5 F4:1 G4:1 | A4:2 D5:2! | D5:1.5 C5:.5 A4:1 F4:1 | G4:2 C5:2", 0, 0.32, -0.1)
    t.line(brass, "D4:2! A4:2 | F4:2 C5:2 | D5:2 G4:2 | E4:3 -:1 | D4:2 F4:2 | G4:2 E4:2 | A4:2 F4:2 | D4:3 -:1", 32, 0.24, -0.2)
    t.line(bowed, "A5:2! F5:1 A5:1 | C6:3 A5:1 | G5:1.5 A5:.5 G5:1 D5:1 | E5:3 -:1 |"
                  "F5:2 D5:1 F5:1 | G5:2 A5:1 G5:1 | F5:1 D5:1 C5:1 A4:1 | D5:3 -:1", 32, 0.27, 0.25)
    t.line(flute, "D5:1 F5:1 D5:1 C5:1 | D5:2 F5:2 | G5:1.5! F5:.5 E5:1 C5:1 | G5:3 -:1 |"
                  "A5:1.5! G5:.5 F5:1 D5:1 | F5:1 G5:1 A5:2 | E5:1 G5:1 A5:1 C6:1 | A5:3 -:1", 64, 0.27, 0.2)
    t.line(bowed, "D5:4 | F5:4 | E5:4 | E5:3 -:1 | D5:4 | F5:4 | E5:4 | E5:3 -:1", 64, 0.15, -0.3)
    for fn, g, p in ((brass, 0.31, -0.15), (bowed, 0.22, 0.25)):
        t.line(fn, "D5:2! C5:1 A4:1 | F5:3! C5:1 | G4:1.5 A4:.5 C5:1 D5:1 | E5:2 C5:2 |"
                   "D5:1.5! F5:.5 D5:1 C5:1 | G4:1 C5:1 E5:2! | D5:4! | D5:2 -:2", 96, g, p)
    for b in (0, 32, 64, 96):
        t.add(cymbal(1), b, 0.16, 0.35, "drums")
        t.add(gong(0.9, 73), b, 0.16, -0.3, "drums")
    return t.mix(-18, 0.9, 1.6)


def crisis():
    t = Track(100, 96)
    roots = "A1 A1 Bb1 A1 F2 G2 Bb1 A1  A1 C2 D2 A1 F2 G2 E2 E2  D2 D2 C2 A1 Bb1 Bb1 A1 A1".split()
    for i, r in enumerate(roots):
        ostinato(t, i, r, "1 - 1 1 - 1 1 -" if i < 8 else "1 1 1 8 1 1 8 1", 0.28)
        drums(t, i, "half" if i < 8 else ("roll" if i % 8 == 7 else "full"), 0.85)
        t.add(pad(hz(r) * 2, 4 * t.spb), i * 4, 0.14, -0.4, "pad")
        t.add(pad(hz(r) * 3, 4 * t.spb), i * 4, 0.10, 0.4, "pad")
    t.line(bowed, "A4:3! C5:1 | E5:2 D5:1 C5:1 | D5:1.5 C5:.5 Bb4:2 | A4:3 -:1 |"
                  "C5:2 A4:1 C5:1 | D5:1.5! E5:.5 D5:2 | D5:1 C5:1 Bb4:1 G4:1 | A4:3 -:1", 0, 0.31, 0.1)
    t.line(flute, "E5:1.5! D5:.5 C5:1 E5:1 | G5:2! E5:2 | D5:1 F5:1 E5:1 D5:1 | E5:3 -:1 |"
                  "A5:1.5! G5:.5 F5:1 C5:1 | D5:2 G5:2 | E5:1 D5:1 B4:1 D5:1 | E5:3 -:1", 32, 0.28, 0.25)
    t.line(brass, "A3:3! C4:1 | E4:3 -:1 | D4:3 C4:1 | A3:3 -:1 | C4:3! D4:1 | D4:3 -:1 | E4:4 | E4:3 -:1", 32, 0.20, -0.25)
    t.line(bowed, "F5:2! E5:1 D5:1 | A5:3! F5:1 | E5:1.5 D5:.5 C5:1 G4:1 | A4:3 -:1 |"
                  "D5:1.5! C5:.5 Bb4:2 | F5:1 D5:1 Bb4:2 | A4:2 C5:1 G4:1 | A4:3 -:1", 64, 0.31, 0.15)
    t.add(gong(1, 73, 6), 0, 0.18, 0.3, "drums")
    t.add(gong(0.8, 73, 6), 64, 0.15, -0.2, "drums")
    t.add(cymbal(0.8), 32, 0.12, 0.35, "drums")
    return t.mix(-19.5, 1.1, 2.2)


# ------------------------------------------------------------------ 끝맺음

def ending():
    t = Track(72, 64)
    d, bm, g = "D3 A3 D4 F#4 A4 F#4 D4 A3", "B2 F#3 B3 D4 F#4 D4 B3 F#3", "G2 D3 G3 B3 D4 B3 G3 D3"
    a, fs, em = "A2 E3 A3 B3 E4 B3 A3 E3", "F#2 A2 D3 F#3 A3 F#3 D3 A2", "E3 B3 E4 G4 B4 G4 E4 B3"
    for i, c in enumerate([d, bm, g, a, d, bm, em, a, g, a, fs, bm, g, a, d, d]):
        arp(t, c, i * 4, gain=0.24, bright=0.45, bend=6)
    chords(t, "D2 A2 F#3 A3|B1 F#2 D3 F#3|G1 D2 B2 D3|A1 E2 A2 E3|D2 A2 F#3 A3|B1 F#2 D3 F#3|E2 B2 G3 B3|A1 E2 A2 E3|"
              "G1 D2 B2 D3|A1 E2 A2 E3|F#1 D2 A2 D3|B1 F#2 D3 F#3|G1 D2 B2 D3|A1 E2 A2 E3|D2 A2 F#3 A3|D2 A2 D3 A3", gain=0.16)
    t.line(flute, "F#4:1.5 A4:.5 B4:2 | D5:1.5 B4:.5 F#4:2 | B4:1 D5:1 E5:1 D5:1 | B4:1 A4:2 -:1 |"
                  "F#4:1.5 A4:.5 D5:2 | F#5:1.5! E5:.5 D5:2 | E5:1 D5:.5 B4:.5 D5:1 B4:1 | A4:3 -:1", 0, 0.27, 0.2)
    for fn, g_, p in ((bowed, 0.25, 0.15), (flute, 0.13, -0.3)):
        t.line(fn, "B4:1 D5:1 G5:2! | F#5:1 E5:1 E5:2 | D5:1 F#5:1 A5:2! | F#5:1.5 E5:.5 D5:2 |"
                   "B4:1 D5:1 E5:1 G5:1 | E5:2 D5:1 E5:1 | D5:4! | D5:3 -:1", 32, g_, p)
    t.line(brass, "G3:4 | A3:4 | A3:4 | B3:4 | G3:4 | A3:4 | D4:4 | D4:3 -:1", 32, 0.13, 0.0)
    for b, v in ((0, .7), (16, .5), (32, 1), (40, .6), (48, .8), (56, 1)):
        t.add(bigdrum(v), b, 0.33, 0, "drums")
    t.add(gong(0.8, 98), 32, 0.14, 0.3, "drums")
    t.add(cymbal(0.6, 2.4), 32, 0.08, -0.3, "drums")
    return t.mix(-19.5, 1.1, 2.4)


def victory():
    t = Track(120, 11, False, 2.5)
    for k, v in ((0, .9), (.5, .6), (1, .8), (1.5, .7), (2, 1), (4, 1), (6, 1)):
        t.add(bigdrum(v), k, 0.42, 0, "drums", 0)
    for nt, p in (("D4:.5! D4:.5 F#4:.5 A4:.5 D5:2! B4:1 D5:1 E5:1 F#5:4!", -0.15),
                  ("A3:.5 A3:.5 D4:.5 F#4:.5 A4:2 G4:1 B4:1 A4:1 A4:4", 0.2),
                  ("D3:2 D3:2 G3:2 A3:1 D3:4", 0.0)):
        t.line(brass, nt, 0, 0.27, p)
    t.line(bowed, "-:2 A5:2 B5:2 A5:1 A5:4", 0, 0.14, 0.3)
    t.add(cymbal(1, 2.4), 2, 0.16, 0.35, "drums")
    t.add(cymbal(1, 2.8), 7, 0.18, -0.3, "drums")
    t.add(gong(1, 98), 7, 0.22, 0.3, "drums")
    t.add(bigdrum(1, 48, 1.6), 7, 0.5, 0, "drums", 0)
    return t.mix(-17.5, 1.0, 2.0)


def defeat():
    t = Track(60, 8, False, 2.5)
    t.line(bowed, "A4:1.5! G4:.5 F4:1 E4:1 D4:3.5", 0, 0.33, 0.1)
    t.line(bowed, "F4:2 D4:1 C4:1 A3:3.5", 0, 0.2, -0.3)
    for b, c in ((0, "D2 A2 F3"), (2, "Bb1 F2 D3"), (4, "D2 A2 D3")):
        for n in c.split():
            t.add(pad(hz(n), 2 * t.spb + (1.5 if b == 4 else 0)), b, 0.2, 0, "pad")
    t.add(bigdrum(1, 44, 1.8), 0, 0.45, 0, "drums")
    t.add(bigdrum(0.7, 44, 1.8), 4, 0.45, 0, "drums")
    t.add(gong(1, 65, 6), 4, 0.25, 0, "drums")
    return t.mix(-19, 1.2, 2.6)


TRACKS = {"title": title, "world": world, "prep": prep, "battle": battle, "decisive": decisive, "crisis": crisis,
          "ending": ending, "victory": victory, "defeat": defeat}
