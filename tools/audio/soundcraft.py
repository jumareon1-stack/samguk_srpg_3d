"""SoundCraft(명령줄)로 악기 줄을 섞고 마스터링한다.
세션은 tools/audio/session/<곡>/<곡>.scraft 로 남는다 — SoundCraft 로 열어 들으며 고칠 수 있다."""
import json
import os
import subprocess

CLI = os.path.expandvars(r"%LOCALAPPDATA%\Programs\ArtCraft\SoundCraft\soundcraft-cli.exe")
REV = {"pluck": 24, "wind": 34, "string": 30, "brass": 26, "pad": 36, "low": 9, "drums": 15}       # 잔향 섞기 %


def eq(hpf=0, low=0, lf=110, mud=0, mf=300, pres=0, pf=3200, air=0, lpf=0):
    p = {"low_shelf_freq": lf, "low_shelf_gain": low, "low_mid_freq": mf, "low_mid_gain": mud,
         "high_mid_freq": pf, "high_mid_gain": pres, "high_shelf_freq": 9000, "high_shelf_gain": air}
    if hpf:
        p.update(hpf_on=1, hpf_freq=hpf)
    if lpf:
        p.update(lpf_on=1, lpf_freq=lpf)
    return p


# 줄마다 자리를 나눈다: 북은 바닥, 저현은 그 위, 가락은 2~4 kHz 를 비워 받는다
EQ = {"drums": eq(hpf=35, low=-4.5, lf=85, mud=-1.5, mf=330, pres=3, pf=3200),
      "low": eq(hpf=50, low=-2.5, lf=100, mud=3, mf=230, pres=2, pf=1500, lpf=6500),
      "pad": eq(hpf=60, mud=-3, mf=300, pres=-2, pf=2800, lpf=6000),
      "pluck": eq(hpf=75, mud=-1.5, mf=280, pres=1.5, pf=3600, air=1.5),
      "wind": eq(hpf=180, mud=-1, mf=450, pres=0.5, pf=2600, air=1),
      "string": eq(hpf=150, mud=-1.5, mf=420, pres=-1.5, pf=3400, lpf=11000),
      "brass": eq(hpf=90, mud=-2, mf=380, pres=1, pf=2200, lpf=9000)}
COMP = {"drums": (-16, 3, 12, 120), "low": (-20, 3, 6, 90), "pluck": (-20, 2, 15, 140),
        "wind": (-20, 2.2, 20, 180), "string": (-20, 2.2, 20, 180), "brass": (-20, 2.5, 15, 150)}


def mix(folder, name, stems, n, sr, loop, wet, decay):
    """stems: {줄: 파일}. 돌려주는 값은 내보낸 wav 경로 (loop 면 두 바퀴 전체).
    --start 로 중간부터 내보내면 잔향·압축이 새로 시작해 이음매가 튄다. 그래서 전체를 내보내고 build.py 가 자른다."""
    cmds = [("session.new", {"name": name, "sample_rate": sr, "bit_depth": 24})]
    for bus, path in stems.items():
        cmds.append(("track.new", {"kind": "audio", "format": "stereo", "name": bus}))
        for at in ([0, n] if loop else [0]):                   # 두 번 이어 놓고 둘째 바퀴만 쓰면 잔향까지 이어진다
            cmds.append(("file.import_audio", {"path": path, "track": bus, "at": at, "new_tracks": False}))
        cmds.append(("mix.insert", {"track": bus, "slot": 0, "plugin": "eq_7band", "params": EQ[bus]}))
        if bus in COMP:
            th, ra, at, re = COMP[bus]
            cmds.append(("mix.insert", {"track": bus, "slot": 1, "plugin": "compressor",
                                        "params": {"threshold": th, "ratio": ra, "attack": at, "release": re}}))
        cmds.append(("mix.insert", {"track": bus, "slot": 2, "plugin": "plate_reverb",
                                    "params": {"mix": min(60, REV[bus] * wet), "decay": decay, "pre_delay": 22, "damping": 6000, "low_cut": 180}}))
    cmds.append(("track.new", {"kind": "master", "format": "stereo", "name": "Final"}))
    cmds.append(("mix.insert", {"track": "Final", "slot": 0, "plugin": "eq_7band", "params": eq(hpf=30, mud=-1, mf=280, air=1)}))
    cmds.append(("mix.insert", {"track": "Final", "slot": 1, "plugin": "compressor",
                                "params": {"threshold": -16, "ratio": 1.8, "attack": 30, "release": 250, "sc_hpf_on": 1, "sc_hpf_freq": 110}}))
    cmds.append(("mix.insert", {"track": "Final", "slot": 2, "plugin": "maximizer", "params": {"threshold": -3, "ceiling": -1.2, "release": 120}}))
    script = os.path.join(folder, name + ".txt")
    with open(script, "w", encoding="utf-8", newline="\n") as f:
        for c, p in cmds:
            f.write("%s %s\n" % (c, json.dumps(p, ensure_ascii=False)))
    out = os.path.join(folder, name + "_mix.wav")
    a = [CLI, "script", script, "--save", os.path.join(folder, name + ".scraft"), "--bounce", out]
    r = subprocess.run(a, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode or not os.path.exists(out):
        raise RuntimeError("soundcraft: " + (r.stderr or r.stdout)[-1500:])
    return out
