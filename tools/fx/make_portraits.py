"""Turn the chosen NovelAI portraits (tools/nai/portraits/<id>_<take>.png) into game portraits:
assets/portraits/<id>.png, 520x760, the rice-paper edges faded to transparent with a ragged brush edge
so the bust sits on the battle screen like a painted card.  Usage: python make_portraits.py <project> id=take ..."""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

root = Path(sys.argv[1])
src, out = root / "tools/nai/portraits", root / "assets/portraits"
out.mkdir(parents=True, exist_ok=True)
W, H = 520, 760
rng = np.random.default_rng(3)
yy, xx = np.mgrid[0:H, 0:W] / np.array([H, W])[:, None, None]
for arg in sys.argv[2:]:
    pid, take = arg.split("=")
    im = Image.open(src / f"{pid}_{take}.png").convert("RGB").resize((W, H), Image.LANCZOS)
    a = np.asarray(im).astype(float) / 255
    # ragged edge: distance to the card edge, perturbed by low-frequency noise
    n = np.asarray(Image.fromarray((rng.random((24, 16)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255
    d = np.minimum.reduce([xx, 1 - xx, yy * 1.6, (1 - yy) * 0.9]) + (n - 0.5) * 0.05
    alpha = np.clip((d - 0.015) / 0.08, 0, 1)
    rgba = np.dstack([a, alpha])
    Image.fromarray((rgba * 255).astype(np.uint8), "RGBA").save(out / f"{pid}.png")
    print("wrote", pid)
