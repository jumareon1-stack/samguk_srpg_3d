"""한반도·대만·왜(규슈)까지 보이도록 지도 범위를 넓힌다 (geo/places/routes 에 덧붙임, 다시 돌려도 같다).
투영 원점 위도 42 → 44, 크기 1040x966 → 1440x1081 (경도 97~133, 위도 20.5~44)."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
W = ROOT / "data/world"
geo = json.loads((W / "geo.json").read_text(encoding="utf-8"))
geo["projection"] = {"lon0": 97.0, "lat0": 44.0, "sx": 40, "sy": 46}
geo["size"] = [1440, 1081]

# 연해주 → 두만강 → 동해안 → 남해안 → 서해안 → 압록강 어귀 (기존 해안선 첫 점 124.4,40.0 으로 이어진다)
KOREA = [[133.8, 42.8], [133.0, 42.8], [132.4, 43.2], [131.9, 43.1], [131.5, 42.7], [130.9, 42.6], [130.7, 42.3],
         [130.4, 42.0], [129.9, 41.7], [129.7, 41.2], [129.3, 40.8], [128.6, 40.3], [128.0, 40.0], [127.5, 39.8],
         [127.4, 39.4], [127.6, 39.1], [128.1, 38.6], [128.5, 38.2], [128.9, 37.7], [129.3, 37.2], [129.45, 36.5],
         [129.5, 36.0], [129.45, 35.5], [129.1, 35.1], [128.6, 35.0], [128.1, 34.85], [127.6, 34.7], [127.3, 34.5],
         [126.8, 34.4], [126.4, 34.3], [126.3, 34.7], [126.45, 35.1], [126.45, 35.6], [126.6, 36.0], [126.4, 36.5],
         [126.5, 37.0], [126.6, 37.45], [126.2, 37.75], [125.7, 37.85], [125.2, 37.9], [125.1, 38.3], [124.8, 38.55],
         [125.2, 39.0], [125.0, 39.5], [124.6, 39.8]]
if geo["coast"][0] == [124.4, 40.0]:
    geo["coast"] = KOREA + geo["coast"]

ISLANDS = [
    {"name": "제주", "hanja": "州胡", "pts": [[126.15, 33.3], [126.5, 33.2], [126.95, 33.4], [126.85, 33.55], [126.5, 33.55], [126.2, 33.45]]},
    {"name": "대마도", "hanja": "對馬", "pts": [[129.2, 34.1], [129.35, 34.3], [129.5, 34.7], [129.38, 34.68], [129.25, 34.4], [129.15, 34.25]]},
    {"name": "규슈", "hanja": "倭", "pts": [[129.7, 33.4], [130.2, 33.9], [130.9, 33.95], [131.9, 33.6], [131.9, 32.9], [131.5, 31.9],
                                         [131.1, 31.4], [130.7, 31.0], [130.2, 31.3], [130.15, 32.0], [130.5, 32.6], [130.2, 32.8], [129.8, 32.7], [129.6, 33.2]]},
    {"name": "혼슈 서단", "hanja": "", "pts": [[130.9, 34.0], [130.95, 34.35], [131.4, 34.45], [131.8, 34.7], [132.4, 35.1], [132.7, 35.45],
                                         [133.8, 35.55], [133.8, 34.45], [132.5, 34.25], [131.9, 33.95], [131.2, 33.95]]},
    {"name": "시코쿠 서단", "hanja": "", "pts": [[132.0, 33.3], [132.6, 33.9], [133.8, 34.2], [133.8, 33.4], [133.0, 32.8], [132.6, 32.75], [132.4, 33.0]]},
]
names = {i["name"] for i in geo["islands"]}
geo["islands"] += [i for i in ISLANDS if i["name"] not in names]

RIVERS = [
    {"id": "yalu", "name": "압록강", "hanja": "鴨綠江", "rank": 2, "pts": [[128.1, 42.0], [127.3, 41.6], [126.5, 41.4], [125.6, 40.9], [124.9, 40.4], [124.4, 40.0]]},
    {"id": "paesu", "name": "패수(대동강)", "hanja": "浿水", "rank": 3, "pts": [[126.9, 39.9], [126.4, 39.4], [125.75, 39.0], [125.3, 38.7]]},
    {"id": "arisu", "name": "아리수(한강)", "hanja": "阿利水", "rank": 3, "pts": [[128.7, 37.4], [127.9, 37.5], [127.3, 37.5], [126.95, 37.53], [126.6, 37.7]]},
    {"id": "nakdong", "name": "낙동강", "hanja": "洛東江", "rank": 3, "pts": [[128.9, 36.9], [128.4, 36.5], [128.3, 35.9], [128.6, 35.5], [128.95, 35.1]]},
    {"id": "tumen", "name": "두만강", "hanja": "豆滿江", "rank": 3, "pts": [[128.6, 42.1], [129.4, 42.4], [130.2, 42.8], [130.7, 42.3]]},
]
ids = {r.get("id") for r in geo["rivers"]}
geo["rivers"] += [r for r in RIVERS if r["id"] not in ids]

RANGES = [
    {"id": "baekdu", "name": "백두산·개마고원", "hanja": "白頭山", "height": 1.0, "width": 1.0, "pts": [[128.6, 42.1], [128.0, 41.6], [127.3, 41.0], [127.0, 40.4]]},
    {"id": "nangnim", "name": "낭림산맥", "hanja": "狼林", "height": 0.7, "width": 0.7, "pts": [[127.0, 40.8], [127.0, 40.0], [127.3, 39.4]]},
    {"id": "taebaek", "name": "태백산맥", "hanja": "太白", "height": 0.65, "width": 0.6, "pts": [[127.6, 39.1], [128.3, 38.4], [128.8, 37.6], [129.0, 36.8], [128.9, 36.2]]},
    {"id": "sobaek", "name": "소백산맥", "hanja": "小白", "height": 0.55, "width": 0.6, "pts": [[128.6, 36.9], [128.0, 36.3], [127.7, 35.6], [127.6, 35.3]]},
    {"id": "kyushu", "name": "규슈 산지", "hanja": "", "height": 0.55, "width": 0.5, "pts": [[130.9, 33.3], [131.1, 32.6], [130.9, 31.9]]},
    {"id": "taiwan", "name": "대만 중앙산맥", "hanja": "", "height": 0.9, "width": 0.5, "pts": [[121.6, 24.9], [121.2, 24.0], [120.9, 23.0], [120.8, 22.3]]},
]
ids = {r.get("id") for r in geo["ranges"]}
geo["ranges"] += [r for r in RANGES if r["id"] not in ids]

# 판도 바깥의 나라·땅 이름 (주 경계 없이 먹 글씨로만)
geo["regions"] = [
    {"name": "부여", "hanja": "夫餘", "label": [126.2, 43.4]},
    {"name": "고구려", "hanja": "高句麗", "label": [126.6, 41.2]},
    {"name": "옥저", "hanja": "沃沮", "label": [128.9, 40.9]},
    {"name": "동예", "hanja": "東濊", "label": [128.3, 38.3]},
    {"name": "마한", "hanja": "馬韓", "label": [126.9, 35.9]},
    {"name": "진한", "hanja": "辰韓", "label": [128.9, 36.4]},
    {"name": "변한", "hanja": "弁韓", "label": [128.1, 35.2]},
    {"name": "왜", "hanja": "倭", "label": [131.0, 32.5]},
    {"name": "이주(대만)", "hanja": "夷洲", "label": [120.9, 23.6]},
    {"name": "선비", "hanja": "鮮卑", "label": [114.0, 43.3]},
]
(W / "geo.json").write_text(json.dumps(geo, ensure_ascii=False, indent=1), encoding="utf-8")

places = json.loads((W / "places.json").read_text(encoding="utf-8"))
NEW = [
    {"id": "lelang", "name": "낙랑", "hanja": "樂浪", "kind": "city", "lon": 125.75, "lat": 39.02, "province": "youzhou", "note": "한의 낙랑군. 공손씨가 다스렸고 남쪽에 대방군을 나눴다"},
    {"id": "daifang", "name": "대방", "hanja": "帶方", "kind": "town", "lon": 125.9, "lat": 38.45, "province": "youzhou", "note": "204년 무렵 공손강이 낙랑 남쪽을 떼어 세운 군"},
    {"id": "guonei", "name": "국내성", "hanja": "國內城", "kind": "city", "lon": 126.18, "lat": 41.13, "province": "foreign", "note": "고구려의 도읍. 산상왕이 환도성을 쌓았다"},
    {"id": "buyeo", "name": "부여", "hanja": "夫餘", "kind": "town", "lon": 126.55, "lat": 43.75, "province": "foreign", "note": "송화강 가의 부여. 공손도와 혼인을 맺었다"},
    {"id": "mokji", "name": "목지국", "hanja": "目支國", "kind": "town", "lon": 127.15, "lat": 36.8, "province": "foreign", "note": "마한 54국의 맹주 진왕이 머문 곳"},
    {"id": "saro", "name": "사로", "hanja": "斯盧", "kind": "town", "lon": 129.21, "lat": 35.84, "province": "foreign", "note": "진한 12국 가운데 하나. 훗날의 신라"},
    {"id": "guya", "name": "구야", "hanja": "狗邪", "kind": "port", "lon": 128.88, "lat": 35.23, "province": "foreign", "note": "변한의 철 나라. 낙랑·왜와 바닷길로 이어진다"},
    {"id": "nuguo", "name": "노국", "hanja": "奴國", "kind": "port", "lon": 130.4, "lat": 33.6, "province": "foreign", "note": "왜의 나라. 57년 광무제에게 금인을 받았다"},
    {"id": "yizhou", "name": "이주", "hanja": "夷洲", "kind": "town", "lon": 120.6, "lat": 23.9, "province": "foreign", "note": "230년 손권이 위온·제갈직을 보내 찾게 한 섬 (대만)"},
]
have = {p["id"] for p in places}
places += [p for p in NEW if p["id"] not in have]
(W / "places.json").write_text(json.dumps(places, ensure_ascii=False, indent=1), encoding="utf-8")

routes = json.loads((W / "routes.json").read_text(encoding="utf-8"))
NR = [("xiangping", "lelang", "road"), ("lelang", "daifang", "road"), ("lelang", "guonei", "mountain"),
      ("guonei", "buyeo", "road"), ("daifang", "mokji", "road"), ("mokji", "guya", "road"), ("guya", "saro", "road"),
      ("guya", "nuguo", "sea"), ("daifang", "guya", "sea"), ("houguan", "yizhou", "sea")]
kinds = {r.get("kind") for r in routes}
pairs = {(r["a"], r["b"]) for r in routes}
for a, b, k in NR:
    if k == "sea" and "sea" not in kinds:
        k = "river" if "river" in kinds else "road"
    if (a, b) not in pairs:
        routes.append({"a": a, "b": b, "kind": k})
(W / "routes.json").write_text(json.dumps(routes, ensure_ascii=False, indent=1), encoding="utf-8")
print("route kinds", kinds, "places", len(places), "routes", len(routes))
