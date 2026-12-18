"""Round head icons for the overhead marker: crop each assets/portraits/<id>.png around the face given in
tools/fx/faces.json, mask to a soft circle, write assets/portraits/face/<id>.png (128x128).
Usage: python make_faces.py <project> [id ...]   (no ids = all in faces.json).  Also writes a check sheet."""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image

root = Path(sys.argv[1])
spec = {k: v for k, v in json.loads((root / "tools/fx/faces.json").read_text(encoding="utf-8")).items() if not k.startswith("_")}
ids = sys.argv[2:] or list(spec)
out = root / "assets/portraits/face"
out.mkdir(parents=True, exist_ok=True)
S = 128
yy, xx = (np.mgrid[0:S, 0:S] + 0.5) / S - 0.5
r = np.sqrt(xx * xx + yy * yy)
mask = np.clip((0.5 - r) / 0.03, 0, 1)
done = []
for pid in ids:
    cx, cy, side = spec[pid]
    im = Image.open(root / f"assets/portraits/{pid}.png").convert("RGBA")
    w, h = im.size
    half = side * w / 2
    box = (int(cx * w - half), int(cy * h - half), int(cx * w + half), int(cy * h + half))
    crop = Image.new("RGBA", (box[2] - box[0], box[3] - box[1]), (236, 224, 200, 255))
    crop.alpha_composite(im.crop(box))
    a = np.asarray(crop.resize((S, S), Image.LANCZOS)).astype(float) / 255
    rgb = a[..., :3] * a[..., 3:4] + np.array([236, 224, 200]) / 255 * (1 - a[..., 3:4])   # paper behind faded edges
    Image.fromarray((np.dstack([rgb, mask]) * 255).astype(np.uint8), "RGBA").save(out / f"{pid}.png")
    done.append(pid)
sheet = Image.new("RGBA", (S * 8, S * ((len(done) + 7) // 8)), (90, 85, 75, 255))
for i, pid in enumerate(done):
    sheet.alpha_composite(Image.open(out / f"{pid}.png"), ((i % 8) * S, (i // 8) * S))
sheet.save(root / "tools/fx/faces_check.png")
print("faces", len(done))
