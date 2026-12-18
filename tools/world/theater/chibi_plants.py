"""적벽 전역도에서 선으로 그렸던 나무와 갈대를 지우고 붓그림 조각으로 다시 심는다.
    python tools/world/theater/chibi_plants.py <다듬기 전 chibi.png> <출력 png>"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import compose as c

old = Image.open(sys.argv[1]).convert("RGB"); O = np.asarray(old).astype(float)
tone = O[200:420, 1150:1450].mean((0, 1)) / c.PM                       # 다듬은 그림의 종이 색에 맞춘다
s = c.Sheet(9)
for a in (("big", -45, -30, 450), ("peak", 280, -35, 280), ("west", -60, 165, 210)): s.mount(*a)
m = Image.new("L", old.size, 0); d = ImageDraw.Draw(m)
d.polygon([(-40, -40), (1080, -40), (1110, 610), (985, 705), (840, 735), (700, 768), (560, 800), (400, 822), (-40, 822)], fill=255)
d.polygon([(1480, 150), (2060, 130), (2060, 268), (1860, 350), (1480, 355)], fill=255)
m = np.asarray(m.filter(ImageFilter.GaussianBlur(13))).astype(float)[..., None] / 255
s.im = Image.fromarray(np.clip(O * (1 - m) + np.asarray(s.im) * tone * m, 0, 255).astype("uint8"))
c.PAPER = Image.fromarray(np.clip(np.asarray(c.PAPER) * tone, 0, 255).astype("uint8"))
s.road([(450, 240), (380, 215), (310, 175), (235, 150), (130, 145), (-10, 131)])
s.wood(330, 185, 165, 92)
s.reeds(120, 345, 110, 34, dry=False); s.reeds(250, 360, 60, 24, dry=False); s.reeds(830, 130, 60, 30, dry=False); s.reeds(960, 90, 60, 20, dry=False)
s.im.save(sys.argv[2])
