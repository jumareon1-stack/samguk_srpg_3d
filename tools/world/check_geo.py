# -*- coding: utf-8 -*-
"""data/world/{geo,places,routes,factions}.json 검사 + 디버그 그림.

검사:
  - 스키마(필수 키·타입·값 범위, id 중복, kind 값)
  - 강·산맥·도·지명의 경위도가 투영 틀(약간의 여유 포함) 안에 있는지
  - routes 의 a/b 가 places 에 있는지, 자기 자신 연결·중복 길이 없는지, 길 그래프가 하나로 이어지는지
  - battle_maps 의 id 가 data/maps/<id>.json 으로 존재하는지
  - places.province 가 그 도(州) 다각형 안에 실제로 들어가는지(경고)
  - 강 양안 관계(양양 남안·번성 북안, 강릉 북안, 적벽 남안, 오림 북안, 낙양은 낙수 북쪽 …)
그림: --out <png> (기본: 스크래치 폴더) 전체 지도 + 중원·형주·촉 확대 그림.
사용: python tools/world/check_geo.py [--out path.png] [--no-png]
"""
import json, math, sys
from collections import defaultdict, deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
W_DIR = ROOT / "data/world"
DEFAULT_OUT = "geo_debug.png"

errors, warnings = [], []


def err(m):
    errors.append(m)


def warn(m):
    warnings.append(m)


def load(name):
    return json.loads((W_DIR / name).read_text(encoding="utf-8"))


geo = load("geo.json")
places = load("places.json")
routes = load("routes.json")
factions = load("factions.json")

PJ = geo.get("projection", {})
LON0, LAT0, SX, SY = PJ.get("lon0"), PJ.get("lat0"), PJ.get("sx"), PJ.get("sy")
W, H = geo.get("size", [0, 0])


def proj(lon, lat):
    return (lon - LON0) * SX, (LAT0 - lat) * SY


def is_pt(p):
    return isinstance(p, list) and len(p) == 2 and all(isinstance(v, (int, float)) for v in p)


def check_pts(where, pts, min_n=2, margin=4.0):
    if not isinstance(pts, list) or len(pts) < min_n:
        err(f"{where}: 점이 {min_n}개 미만")
        return
    for p in pts:
        if not is_pt(p):
            err(f"{where}: 잘못된 점 {p!r}")
            return
    lo_lon, hi_lon = LON0 - margin, LON0 + W / SX + margin
    lo_lat, hi_lat = LAT0 - H / SY - margin, LAT0 + margin
    bad = [p for p in pts if not (lo_lon <= p[0] <= hi_lon and lo_lat <= p[1] <= hi_lat)]
    if bad:
        err(f"{where}: 틀 밖의 점 {bad[:3]}")


# ---------------- geo schema ----------------
for k in ("lon0", "lat0", "sx", "sy"):
    if not isinstance(PJ.get(k), (int, float)):
        err(f"projection.{k} 없음")
if not (isinstance(W, (int, float)) and isinstance(H, (int, float)) and W > 0 and H > 0):
    err("size 잘못됨")
check_pts("coast", geo.get("coast"), 50, margin=5)
for i, isl in enumerate(geo.get("islands", [])):
    check_pts(f"islands[{i}] {isl.get('name')}", isl.get("pts"), 3, margin=5)
    if not isl.get("name"):
        err(f"islands[{i}]: name 없음")
ids = set()
for sect, need in (("rivers", ("id", "name", "hanja", "rank", "pts")), ("ranges", ("id", "name", "hanja", "height", "width", "pts"))):
    for i, o in enumerate(geo.get(sect, [])):
        for k in need:
            if k not in o:
                err(f"{sect}[{i}]: '{k}' 없음")
        if o.get("id") in ids:
            err(f"{sect}: id 중복 {o.get('id')}")
        ids.add(o.get("id"))
        check_pts(f"{sect}.{o.get('id')}", o.get("pts"), 2)
        if sect == "rivers" and o.get("rank") not in (1, 2, 3):
            err(f"rivers.{o.get('id')}: rank 는 1..3")
        if sect == "ranges":
            if not (0 <= o.get("height", -1) <= 1):
                err(f"ranges.{o.get('id')}: height 0..1 밖")
            if not (0 < o.get("width", 0) <= 3):
                err(f"ranges.{o.get('id')}: width 이상")
for sect in ("lakes", "highlands", "deserts"):
    for i, o in enumerate(geo.get(sect, [])):
        if not o.get("name"):
            err(f"{sect}[{i}]: name 없음")
        check_pts(f"{sect}.{o.get('name')}", o.get("pts"), 3)
        if sect == "highlands" and not (0 <= o.get("height", -1) <= 1):
            err(f"highlands.{o.get('name')}: height 0..1 밖")
prov_ids = set()
for i, pv in enumerate(geo.get("provinces", [])):
    for k in ("id", "name", "hanja", "label", "pts"):
        if k not in pv:
            err(f"provinces[{i}]: '{k}' 없음")
    if pv.get("id") in prov_ids:
        err(f"provinces: id 중복 {pv.get('id')}")
    prov_ids.add(pv.get("id"))
    check_pts(f"provinces.{pv.get('id')}", pv.get("pts"), 3, margin=5)
if len(prov_ids) != 13:
    err(f"provinces: 13주가 아님 ({len(prov_ids)})")


def pip(x, y, poly):
    inside = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y):
            if x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
                inside = not inside
    return inside


for pv in geo.get("provinces", []):
    if is_pt(pv.get("label")) and not pip(pv["label"][0], pv["label"][1], pv["pts"]):
        err(f"provinces.{pv['id']}: label 이 다각형 밖")

# ---------------- places ----------------
KINDS = {"capital", "city", "town", "pass", "ford", "battlefield", "port"}
place = {}
for i, p in enumerate(places):
    for k in ("id", "name", "hanja", "kind", "lon", "lat", "province", "note"):
        if k not in p:
            err(f"places[{i}] {p.get('id')}: '{k}' 없음")
    pid = p.get("id", "")
    if pid in place:
        err(f"places: id 중복 {pid}")
    if not pid or pid != pid.lower() or " " in pid:
        err(f"places: id 형식 {pid!r}")
    if p.get("kind") not in KINDS:
        err(f"places.{pid}: kind {p.get('kind')!r}")
    if p.get("province") not in prov_ids:
        err(f"places.{pid}: province {p.get('province')!r} 없음")
    check_pts(f"places.{pid}", [[p.get("lon"), p.get("lat")]], 1, margin=1.5)
    place[pid] = p

# province containment (warning: borders are approximate)
pv_by = {pv["id"]: pv for pv in geo.get("provinces", [])}
for pid, p in place.items():
    pv = pv_by.get(p.get("province"))
    if pv and not pip(p["lon"], p["lat"], pv["pts"]):
        inn = [q["id"] for q in geo["provinces"] if pip(p["lon"], p["lat"], q["pts"])]
        warn(f"places.{pid}: {p['province']} 다각형 밖 (실제 위치: {inn or '어느 주도 아님'})")

# battle maps
maps_dir = ROOT / "data/maps"
bm_used = set()
for pid, p in place.items():
    for m in p.get("battle_maps", []):
        bm_used.add(m)
        if not (maps_dir / f"{m}.json").exists():
            err(f"places.{pid}: battle_maps '{m}' → data/maps/{m}.json 없음")

# close places (labels collide)
ps = list(place.values())
for i in range(len(ps)):
    for j in range(i + 1, len(ps)):
        ax, ay = proj(ps[i]["lon"], ps[i]["lat"])
        bx, by = proj(ps[j]["lon"], ps[j]["lat"])
        if math.hypot(ax - bx, ay - by) < 3.0:
            warn(f"지명이 너무 가까움(<3 지도단위): {ps[i]['id']} – {ps[j]['id']}")

# ---------------- routes ----------------
RKINDS = {"road", "mountain", "river", "sea"}
adj = defaultdict(set)
seen = set()
for i, r in enumerate(routes):
    a, b = r.get("a"), r.get("b")
    if a not in place:
        err(f"routes[{i}]: a '{a}' 없는 지명")
    if b not in place:
        err(f"routes[{i}]: b '{b}' 없는 지명")
    if a == b:
        err(f"routes[{i}]: 자기 자신 연결 {a}")
    if r.get("kind") not in RKINDS:
        err(f"routes[{i}] {a}-{b}: kind {r.get('kind')!r}")
    key = tuple(sorted((a, b)))
    if key in seen:
        err(f"routes: 중복 {a}-{b}")
    seen.add(key)
    if "via" in r:
        check_pts(f"routes[{i}] {a}-{b} via", r["via"], 1)
    adj[a].add(b)
    adj[b].add(a)
if place:
    start = next(iter(place))
    comp, dq = {start}, deque([start])
    while dq:
        u = dq.popleft()
        for v in adj[u]:
            if v not in comp:
                comp.add(v)
                dq.append(v)
    lost = sorted(set(place) - comp)
    if lost:
        err(f"길 그래프가 끊김: {len(lost)}곳 도달 불가 {lost}")
for pid in place:
    if not adj[pid]:
        err(f"places.{pid}: 이어진 길이 없음")

# ---------------- factions ----------------
for fid, f in factions.items():
    for k in ("name", "hanja", "color", "leader"):
        if k not in f:
            err(f"factions.{fid}: '{k}' 없음")
    c = f.get("color")
    if not (isinstance(c, list) and len(c) == 3 and all(isinstance(v, int) and 0 <= v <= 255 for v in c)):
        err(f"factions.{fid}: color [r,g,b] 0..255 아님")
cols = [(k, f["color"]) for k, f in factions.items() if isinstance(f.get("color"), list)]
for i in range(len(cols)):
    for j in range(i + 1, len(cols)):
        d = math.dist(cols[i][1], cols[j][1])
        if d < 40:
            warn(f"세력 색이 비슷함: {cols[i][0]} {cols[j][0]} (거리 {d:.0f})")

# ---------------- river banks ----------------
rivers = {r["id"]: r for r in geo.get("rivers", [])}
lakes = {l["name"]: l for l in geo.get("lakes", [])}


def nearest_on(line, x, y):
    best = (1e18, None)
    for (ax, ay), (bx, by) in zip(line, line[1:]):
        vx, vy = bx - ax, by - ay
        L = vx * vx + vy * vy or 1e-12
        t = max(0, min(1, ((x - ax) * vx + (y - ay) * vy) / L))
        px, py = ax + t * vx, ay + t * vy
        d = (x - px) ** 2 + (y - py) ** 2
        if d < best[0]:
            best = (d, (px, py))
    return best[1], math.sqrt(best[0])


# (place, river, side): side N/S/E/W = place lies on that side of the river near it
BANKS = [
    ("xiangyang", "hanshui", "S"), ("fancheng", "hanshui", "N"), ("hanzhong", "hanshui", "N"), ("dingjunshan", "hanshui", "S"),
    ("jiangling", "changjiang", "N"), ("gongan", "changjiang", "S"), ("chibi", "changjiang", "S"), ("wulin", "changjiang", "N"),
    ("lukou", "changjiang", "S"), ("baqiu", "changjiang", "S"), ("chaisang", "changjiang", "S"), ("jianye", "changjiang", "S"),
    ("guangling", "changjiang", "N"), ("jingkou", "changjiang", "S"), ("ruxu", "changjiang", "N"), ("dongkou", "changjiang", "W"),
    ("niuzhu", "changjiang", "E"), ("jiangxia", "changjiang", "N"), ("xiakou", "changjiang", "S"), ("yiling", "changjiang", "N"),
    ("baidi", "changjiang", "N"),
    ("luoyang", "luoshui", "N"), ("luoyang", "huanghe", "S"), ("hulao", "huanghe", "S"), ("baima", "huanghe", "S"),
    ("liyang", "huanghe", "N"), ("puyang", "huanghe", "S"), ("henei", "huanghe", "N"), ("wuchao", "huanghe", "S"),
    ("guandu", "huanghe", "S"), ("ye", "huanghe", "N"), ("hedong", "huanghe", "N"), ("hongnong", "huanghe", "S"),
    ("tongguan", "huanghe", "S"), ("jiuyuan", "huanghe", "N"),
    ("changan", "weishui", "S"), ("wuzhangyuan", "weishui", "S"), ("chencang", "weishui", "N"),
    ("shouchun", "huaishui", "S"), ("chengdu", "minjiang", "E"), ("panyu", "xijiang", "N"),
    ("xiangping", "liaoshui", "E"), ("wuling", "yuanshui", "N"),
]
for pid, rid, side in BANKS:
    if pid not in place or rid not in rivers:
        continue
    p = place[pid]
    (nx, ny), d = nearest_on(rivers[rid]["pts"], p["lon"], p["lat"])
    dx, dy = p["lon"] - nx, p["lat"] - ny
    got = {"N": dy > 0, "S": dy < 0, "E": dx > 0, "W": dx < 0}[side]
    if not got:
        err(f"강 양안: {p['name']}({pid}) 은 {rivers[rid]['name']}의 {side}쪽이어야 함 (가장 가까운 점 {nx:.2f},{ny:.2f})")
    elif d > 0.6:
        warn(f"강 양안: {p['name']} 이 {rivers[rid]['name']}에서 {d:.2f}° 떨어짐")
if "hefei" in place and "소호" in lakes:
    lk = lakes["소호"]["pts"]
    if place["hefei"]["lat"] <= max(q[1] for q in lk):
        err("합비는 소호 북쪽이어야 함")


def seg_x(p1, p2, p3, p4):
    def o(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    return (o(p1, p2, p3) * o(p1, p2, p4) < 0) and (o(p3, p4, p1) * o(p3, p4, p2) < 0)


# land places must not sit in the sea: west/north of the coast polyline
coast = geo.get("coast", [])
sea_poly = coast + [[coast[-1][0], 10.0], [135.0, 10.0], [135.0, coast[0][1]]] if coast else []
for pid, p in place.items():
    if sea_poly and pip(p["lon"], p["lat"], sea_poly):
        err(f"places.{pid}: 바다 위에 있음")
# routes (land) crossing the coast
for r in routes:
    if r.get("kind") == "sea" or r.get("a") not in place or r.get("b") not in place:
        continue
    pa, pb = place[r["a"]], place[r["b"]]
    line = [[pa["lon"], pa["lat"]]] + r.get("via", []) + [[pb["lon"], pb["lat"]]]
    for q in line[1:-1]:
        if sea_poly and pip(q[0], q[1], sea_poly):
            err(f"routes {r['a']}-{r['b']}: via 점이 바다 위 {q}")


# ---------------- report ----------------
def summary():
    return (f"coast {len(coast)}점 · islands {len(geo.get('islands', []))} · rivers {len(rivers)} · lakes {len(lakes)} · "
            f"ranges {len(geo.get('ranges', []))} · highlands {len(geo.get('highlands', []))} · deserts {len(geo.get('deserts', []))} · "
            f"provinces {len(prov_ids)} · places {len(place)} · routes {len(routes)} · factions {len(factions)} · "
            f"battle_maps {len(bm_used)}")


# ---------------- debug render ----------------
def render(out):
    from PIL import Image, ImageDraw, ImageFont
    font_path = "C:/Windows/Fonts/batang.ttc" if Path("C:/Windows/Fonts/batang.ttc").exists() else "C:/Windows/Fonts/malgun.ttf"

    def draw_view(k, box=None, label_size=18):
        """box = (lon_min, lat_min, lon_max, lat_max) or None for the whole frame"""
        if box:
            ox, oy = proj(box[0], box[3])
            w = int((box[2] - box[0]) * SX * k)
            h = int((box[3] - box[1]) * SY * k)
        else:
            ox, oy, w, h = 0, 0, int(W * k), int(H * k)

        def P(lon, lat):
            x, y = proj(lon, lat)
            return ((x - ox) * k, (y - oy) * k)

        def L(pts):
            return [P(a, b) for a, b in pts]

        im = Image.new("RGB", (w, h), (236, 228, 208))
        d = ImageDraw.Draw(im, "RGBA")
        f = ImageFont.truetype(font_path, label_size)
        fb = ImageFont.truetype(font_path, int(label_size * 2.2))
        sea = coast + [[coast[-1][0], 0.0], [140.0, 0.0], [140.0, coast[0][1]]]
        d.polygon(L(sea), fill=(176, 200, 214))
        for isl in geo.get("islands", []):
            d.polygon(L(isl["pts"]), fill=(236, 228, 208), outline=(60, 60, 60))
        for hl in geo.get("highlands", []):
            d.polygon(L(hl["pts"]), fill=(150, 120, 90, int(40 + 60 * hl["height"])))
        for ds in geo.get("deserts", []):
            d.polygon(L(ds["pts"]), fill=(225, 200, 140, 150))
        for rg in geo.get("ranges", []):
            wd = max(2, int(rg["width"] * SX * k * 0.35))
            d.line(L(rg["pts"]), fill=(110, 80, 50, int(80 + 120 * rg["height"])), width=wd, joint="curve")
            mx, my = L(rg["pts"])[len(rg["pts"]) // 2]
            d.text((mx, my), rg["name"], font=f, fill=(90, 50, 20), anchor="mm")
        for pv in geo.get("provinces", []):
            pp = L(pv["pts"])
            d.line(pp + [pp[0]], fill=(190, 40, 30, 200), width=max(1, int(k)))
            d.text(P(*pv["label"]), pv["name"] + pv["hanja"], font=fb, fill=(190, 40, 30, 110), anchor="mm")
        d.line(L(coast), fill=(30, 50, 70), width=max(2, int(1.2 * k)))
        for lk in geo.get("lakes", []):
            d.polygon(L(lk["pts"]), fill=(120, 160, 200), outline=(30, 60, 110))
        for rv in geo.get("rivers", []):
            wd = {1: 3.0, 2: 2.0, 3: 1.3}[rv["rank"]] * k
            d.line(L(rv["pts"]), fill=(40, 90, 170), width=max(1, int(wd)), joint="curve")
            a, b = L(rv["pts"][:2])
            d.ellipse([a[0] - 3, a[1] - 3, a[0] + 3, a[1] + 3], fill=(40, 90, 170))
            mx, my = L(rv["pts"])[len(rv["pts"]) // 2]
            d.text((mx + 6, my - 6), rv["name"], font=f, fill=(20, 60, 150), anchor="lb")
        rc = {"road": (60, 40, 20, 170), "mountain": (150, 60, 160, 200), "river": (0, 150, 170, 200), "sea": (0, 90, 200, 160)}
        for r in routes:
            if r["a"] not in place or r["b"] not in place:
                continue
            pa, pb = place[r["a"]], place[r["b"]]
            line = [[pa["lon"], pa["lat"]]] + r.get("via", []) + [[pb["lon"], pb["lat"]]]
            d.line(L(line), fill=rc.get(r["kind"], (0, 0, 0)), width=max(1, int(0.7 * k)))
        kc = {"capital": (200, 0, 0), "city": (20, 20, 20), "town": (80, 80, 80), "pass": (150, 60, 160),
              "ford": (0, 120, 160), "battlefield": (220, 100, 0), "port": (0, 90, 200)}
        for p in places:
            x, y = P(p["lon"], p["lat"])
            if not (-50 <= x <= w + 50 and -50 <= y <= h + 50):
                continue
            r = 3 + k
            d.ellipse([x - r, y - r, x + r, y + r], fill=kc[p["kind"]], outline=(255, 255, 255))
            t = p["name"] + ("★" if p.get("battle_maps") else "")
            d.text((x + r + 2, y), t, font=f, fill=(0, 0, 0), anchor="lm", stroke_width=2, stroke_fill=(255, 255, 240))
        # graticule
        for lon in range(int(LON0), int(LON0 + W / SX) + 2):
            x, _ = P(lon, LAT0)
            d.line([(x, 0), (x, h)], fill=(0, 0, 0, 25))
            d.text((x + 2, 2), f"{lon}E", font=f, fill=(0, 0, 0, 120))
        for lat in range(int(LAT0 - H / SY) - 1, int(LAT0) + 1):
            _, y = P(LON0, lat)
            d.line([(0, y), (w, y)], fill=(0, 0, 0, 25))
            d.text((2, y + 2), f"{lat}N", font=f, fill=(0, 0, 0, 120))
        return im

    out = Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    draw_view(2.0, None, 16).save(out)
    stem = out.with_suffix("")
    views = {"center": (110.0, 29.0, 119.5, 37.0), "jing": (110.5, 28.8, 118.8, 33.4), "shu": (102.5, 28.5, 111.5, 35.6),
             "north": (110.0, 35.5, 124.5, 42.0), "south": (104.0, 20.5, 122.5, 29.5)}
    for name, box in views.items():
        draw_view(4.0, box, 20).save(f"{stem}_{name}.png")
    return out


if __name__ == "__main__":
    print(summary())
    for w_ in warnings:
        print("경고:", w_)
    for e in errors:
        print("오류:", e)
    if "--no-png" not in sys.argv:
        out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else DEFAULT_OUT
        print("그림:", render(out))
    print(f"오류 {len(errors)} · 경고 {len(warnings)}")
    sys.exit(1 if errors else 0)
