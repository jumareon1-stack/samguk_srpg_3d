"""음악·효과음을 만들어 assets/audio/ 에 쓴다. numpy 와 FLAC 인코더는 Blender 에 들어 있는 것을 쓴다.
  blender -b --python tools/audio/build.py -- [이름 …]     (이름을 주면 그것만: battle, sfx …)"""
import os
import sys
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import aud
import numpy as np
from inst import SR
import music
import sfx
import soundcraft

OUT = os.path.join(HERE, "..", "..", "assets", "audio")
only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


LOOP_PAD = 1024            # 게임이 반복 끝에서 몇 표본을 앞서 읽으므로 시작 부분을 덧붙인다 (scripts/sfx.gd 와 같은 값)


def wav(path, y, loop=False):
    y = np.atleast_2d(y)
    if loop:
        y = np.hstack([y, y[:, :LOOP_PAD]])
    d = (np.clip(y.T, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(d.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(d.tobytes())


def report(name, y):
    y = np.atleast_2d(y)
    print("AUDIO %-12s %6.2fs peak %5.1f dB rms %6.1f dB" % (name, y.shape[1] / SR, 20 * np.log10(np.abs(y).max()), 10 * np.log10((y ** 2).mean())))


for sub in ("music", "sfx"):
    os.makedirs(os.path.join(OUT, sub), exist_ok=True)
SES = os.path.join(HERE, "session")                          # .gdignore 가 있는 폴더 안이라 게임에는 들어가지 않는다


def flac(path, y):
    aud.Sound.buffer(np.ascontiguousarray(y.T, dtype=np.float32), SR).write(path, SR, 2, aud.FORMAT_S24, aud.CONTAINER_FLAC, aud.CODEC_FLAC)


def read(path):
    return aud.Sound.file(path).data().T.astype(np.float64)


for k, fn in music.TRACKS.items():
    if only and k not in only:
        continue
    t = fn()
    d = os.path.join(SES, k)
    os.makedirs(d, exist_ok=True)
    g = 10 ** (-18 / 20) / np.sqrt((sum(t.stems.values()) ** 2).mean())      # 믹서에 알맞은 크기로 들여보낸다
    g = min(g, 0.95 / max(np.abs(x).max() for x in t.stems.values()))
    files = {}
    for bus, x in t.stems.items():
        files[bus] = os.path.abspath(os.path.join(d, bus + ".flac"))
        flac(files[bus], x * g)
    y = read(soundcraft.mix(d, k, files, t.n, SR, t.loop, t.wet, t.decay))
    if t.loop:
        assert y.shape[1] >= 2 * t.n, (y.shape, t.n)
        lap, m = y[:, t.n:2 * t.n].copy(), int(0.03 * SR)
        w = np.linspace(0, 1, m)                             # 끝을 시작 직전의 소리로 겹쳐 이음매를 없앤다
        lap[:, -m:] = lap[:, -m:] * (1 - w) + y[:, t.n - m:t.n] * w
        y = lap
    y = y * min(10 ** (t.level / 20) / np.sqrt((y ** 2).mean()), 0.89 / np.abs(y).max())
    report(k, y)
    if t.loop:
        print("AUDIO   seam %.4f  typical step %.4f" % (np.abs(y[:, 0] - y[:, -1]).max(), np.abs(np.diff(y)).mean() * 3))
    wav(os.path.join(OUT, "music", k + ".wav"), y, t.loop)
if not only or "sfx" in only:
    S = sfx.build()
    for k, y in S.items():
        report(k, y)
        wav(os.path.join(OUT, "sfx", k + ".wav"), y, k.startswith("amb_"))
print("AUDIO DONE")
