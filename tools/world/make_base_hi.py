"""고해상도 바탕 그림: tools/world/art_base_hi.png (4320x3240) — bake_layers.py --art 로 쓴다.
  1) --tiles DIR 가 있으면: Nano Banana 가 타일별로 다시 그린 그림(DIR/tXY_nb.png, tiles.json 의 상자)을 맞춰 붙인다 —
     타일마다 위치를 위상 상관으로 맞추고, 큰 색면은 원본에서 가져와(저주파 교체) 이음매 없이 섞는다.
  2) 없는 타일은 원본(art_base_nb.png)을 늘려 쓴다.
  3) 끝으로 언샤프 마스크와 한지 결(가는 섬유 무늬)을 얹어 확대해도 흐릿하지 않게.
사용: python tools/world/make_base_hi.py [--tiles DIR]"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
OUTW, OUTH = 4320, 3240


def arg(n):
    return sys.argv[sys.argv.index(n) + 1] if n in sys.argv else None


def blur(a, r):
    return np.stack([np.asarray(Image.fromarray(np.clip(a[..., c], 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32) for c in range(a.shape[2])], -1)


def shift_est(a, b):
    A = np.fft.fft2(a - a.mean()); B = np.fft.fft2(b - b.mean())
    c = A * np.conj(B); c /= np.abs(c) + 1e-6
    r = np.fft.ifft2(c).real
    dy, dx = np.unravel_index(np.argmax(r), r.shape)
    return (dy - r.shape[0] if dy > r.shape[0] // 2 else dy), (dx - r.shape[1] if dx > r.shape[1] // 2 else dx)


def main():
    src = Image.open(HERE / "art_base_nb.png").convert("RGB")
    f = OUTW / src.width
    up = np.asarray(src.resize((OUTW, OUTH), Image.LANCZOS), np.float32)
    out = up
    td = arg("--tiles")
    if td:
        td = Path(td)
        acc = np.zeros_like(up); ws = np.zeros(up.shape[:2], np.float32)
        for t in json.load(open(td / "tiles.json")):
            x0, y0, x1, y1 = [int(round(v * f)) for v in t["box"]]
            ref = up[y0:y1, x0:x1]
            p = td / f"{t['name']}_nb.png"
            if p.exists():
                nb = np.asarray(Image.open(p).convert("RGB").resize((x1 - x0, y1 - y0), Image.LANCZOS), np.float32)
                dy, dx = shift_est(blur(ref, 3).mean(-1), blur(nb, 3).mean(-1))
                if abs(dy) > 40 or abs(dx) > 40:
                    dy = dx = 0
                nb = np.roll(nb, (dy, dx), (0, 1))
                img = nb + (blur(ref, 10) - blur(nb, 10))
                print(t["name"], "nb", dy, dx)
            else:
                img = ref
            h, w = img.shape[:2]
            ov = int(56 * f * 2)
            ramp = np.linspace(0.02, 1, ov, dtype=np.float32)
            wy = np.ones(h, np.float32); wx = np.ones(w, np.float32)
            if y0 > 0: wy[:ov] = np.minimum(wy[:ov], ramp)
            if y1 < OUTH: wy[-ov:] = np.minimum(wy[-ov:], ramp[::-1])
            if x0 > 0: wx[:ov] = np.minimum(wx[:ov], ramp)
            if x1 < OUTW: wx[-ov:] = np.minimum(wx[-ov:], ramp[::-1])
            wm = np.outer(wy, wx)
            acc[y0:y1, x0:x1] += img * wm[..., None]; ws[y0:y1, x0:x1] += wm
        out = acc / np.maximum(ws, 1e-6)[..., None]
    im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    im = im.filter(ImageFilter.UnsharpMask(radius=2.5, percent=70, threshold=2))
    a = np.asarray(im, np.float32)
    # 한지 결: fine fibres (stretched noise at two angles) and a faint mottling
    rng = np.random.default_rng(3)
    n1 = np.asarray(Image.fromarray((rng.random((OUTH // 2, OUTW // 8)) * 255).astype(np.uint8)).resize((OUTW, OUTH), Image.BICUBIC), np.float32) / 255
    n2 = np.asarray(Image.fromarray((rng.random((OUTH // 8, OUTW // 2)) * 255).astype(np.uint8)).resize((OUTW, OUTH), Image.BICUBIC), np.float32) / 255
    n3 = np.asarray(Image.fromarray((rng.random((OUTH // 3, OUTW // 3)) * 255).astype(np.uint8)).resize((OUTW, OUTH), Image.BICUBIC), np.float32) / 255
    g = (n1 - 0.5) * 0.035 + (n2 - 0.5) * 0.025 + (n3 - 0.5) * 0.03
    a = a * (1 + g[..., None])
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(HERE / "art_base_hi.png")
    print("saved", HERE / "art_base_hi.png")


if __name__ == "__main__":
    main()
