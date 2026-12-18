"""Every roster portrait that is not in the game yet, small: tools/nai/portraits/<id>_0.png becomes
assets/portraits/<id>.webp (520x760, faded paper edge) and assets/portraits/face/<id>.webp (128x128 round icon).
Both are written with a lossy import file, so the build grows by about 0.1 MB per general.
Face boxes come from tools/fx/faces.json; missing ones are guessed (find_face) and stored there: check the sheets.
Usage: python make_roster_portraits.py <project> [id ...]   (ids given = redo these)"""
import json, sys, zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
from find_face import find

root = Path(sys.argv[1]).resolve()
src, out = root / "tools/nai/portraits", root / "assets/portraits"
fp = root / "tools/fx/faces.json"
spec = json.loads(fp.read_text(encoding="utf-8"))
W, H, S = 520, 760, 128
yy, xx = np.mgrid[0:H, 0:W] / np.array([H, W])[:, None, None]
fy, fx = (np.mgrid[0:S, 0:S] + 0.5) / S - 0.5
disc = np.clip((0.5 - np.sqrt(fx * fx + fy * fy)) / 0.03, 0, 1)
PAPER = np.array([236, 224, 200]) / 255
IMPORT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"\n\n[params]\n\ncompress/mode=1\ncompress/lossy_quality=0.82\nmipmaps/generate=false\n'

def save(im, p):
    im.save(p, quality=88, method=6, alpha_quality=80)
    imp = Path(str(p) + ".import")
    if not imp.exists():
        imp.write_text(IMPORT % p.relative_to(root).as_posix(), encoding="utf-8", newline="\n")

def make(job):
    n, pid = job
    s = src / f"{pid}_0.png"
    if not s.exists():
        print("no original", pid); return pid, None
    rng = np.random.default_rng(zlib.crc32(pid.encode()))
    a = np.asarray(Image.open(s).convert("RGB").resize((W, H), Image.LANCZOS)).astype(float) / 255
    noise = np.asarray(Image.fromarray((rng.random((24, 16)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255
    d = np.minimum.reduce([xx, 1 - xx, yy * 1.6, (1 - yy) * 0.9]) + (noise - 0.5) * 0.05
    im = Image.fromarray((np.dstack([a, np.clip((d - 0.015) / 0.08, 0, 1)]) * 255).astype(np.uint8), "RGBA")
    save(im, out / f"{pid}.webp")
    box = spec.get(pid)
    if box is None:
        box = [round(v, 3) for v in (find(out / f"{pid}.webp") or (0.5, 0.27, 0.36))]
    cx, cy, side = box
    h = side * W / 2
    crop = np.asarray(im.crop((int(cx * W - h), int(cy * H - h), int(cx * W + h), int(cy * H + h))).resize((S, S), Image.LANCZOS)).astype(float) / 255
    rgb = crop[..., :3] * crop[..., 3:] + PAPER * (1 - crop[..., 3:])
    save(Image.fromarray((np.dstack([rgb, disc]) * 255).astype(np.uint8), "RGBA"), out / f"face/{pid}.webp")
    return pid, box

if __name__ == "__main__":
    ids = sys.argv[2:] or [g["id"] for g in json.loads((root / "data/generals.json").read_text(encoding="utf-8"))
                           if not (out / (g["id"] + ".png")).exists() and not (out / (g["id"] + ".webp")).exists()]
    with ProcessPoolExecutor(8) as ex:
        for pid, box in ex.map(make, enumerate(ids), chunksize=4):
            if box:
                spec[pid] = box
    fp.write_text(json.dumps(spec, ensure_ascii=False, indent=1), encoding="utf-8")
    print("made", len(ids))
