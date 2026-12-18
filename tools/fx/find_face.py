"""Rough face finder for the ink portraits (no ML): skin-toned pixels (pinker and darker than the paper)
near the top centre, largest blob → centre and size.  Used for the round icons; check sheets by eye."""
import numpy as np
PRY, DK = 0.16, 90
from PIL import Image

def find(path):
    im = Image.open(path).convert("RGBA")
    W, H = 104, 152
    a = np.asarray(im.resize((W, H), Image.BILINEAR)).astype(float)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    y = 0.299 * r + 0.587 * g + 0.114 * b
    cr = 128 + 0.5 * r - 0.4187 * g - 0.0813 * b
    cb = 128 - 0.1687 * r - 0.3313 * g + 0.5 * b
    skin = (cr > 141) & (cr < 178) & (y > 95) & (y < 218) & (cb < 122) & (al > 200)
    yy, xx = np.mgrid[0:H, 0:W]
    prior = np.exp(-((xx / W - 0.5) / 0.18) ** 2 - ((yy / H - 0.27) / PRY) ** 2)
    def boxf(m, k):
        c = np.cumsum(np.cumsum(np.pad(m.astype(float), ((k, k), (k, k))), 0), 1)
        return (c[2 * k:, 2 * k:] - c[:-2 * k, 2 * k:] - c[2 * k:, :-2 * k] + c[:-2 * k, :-2 * k])[:H, :W] / (2 * k) ** 2
    k = 8
    box = boxf(skin, k)
    dark = boxf(y < DK, 6)            # eyes, brows, beard, hair: a face is skin with ink marks in it
    score = box * prior * (0.15 + np.minimum(dark, 0.35))
    py, px = np.unravel_index(np.argmax(score), score.shape)
    if box[py, px] < 0.12:
        return None
    # blob extent around the peak → size
    m = skin & (np.abs(xx - px) < 22) & (np.abs(yy - py) < 26)
    ys, xs = np.nonzero(m)
    cx, cy = xs.mean() / W, ys.mean() / H
    span = max(np.percentile(xs, 95) - np.percentile(xs, 5), (np.percentile(ys, 95) - np.percentile(ys, 5)) * 0.8) / W
    side = float(np.clip(span * 1.35, 0.3, 0.5))
    return float(cx), float(cy - 0.02), side
