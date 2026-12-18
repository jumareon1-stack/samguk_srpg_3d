"""유비전(data/campaign/liubei.json)에 필요한 지명·길을 places/routes 에 덧붙인다 (다시 돌려도 같다).
- 낙봉파(落鳳坡): 부성 → 낙성 길목. 방통이 쓰러질 뻔한 고개.
- 유비전 전투맵을 그 땅에 잇는다 (battle_maps). data/maps/<name>.json 이 이미 있는 맵만 붙인다 —
  맵이 나중에 생기면 이 스크립트를 다시 돌리면 된다 (없는 맵을 붙이면 world 검사가 깨진다).
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
W = ROOT / "data/world"
MAPS = ROOT / "data/maps"

places = json.loads((W / "places.json").read_text(encoding="utf-8"))
NEW = [
    {"id": "luofeng", "name": "낙봉파", "hanja": "落鳳坡", "kind": "battlefield", "lon": 104.5, "lat": 31.3,
     "province": "yizhou", "note": "부성에서 낙성으로 가는 좁은 고갯길. 연의에서 방통이 장임의 복병에 쓰러진 곳"},
]
have = {p["id"] for p in places}
places += [p for p in NEW if p["id"] not in have]

# place id -> battle maps of the 유비전 (attached only once the map file exists)
BATTLE_MAPS = {
    "zhuo": ["zhuo_yt"], "hulao": ["hulao_liubei"], "xiapi": ["xiapi_defense"], "bowang": ["bowang_fire"],
    "changsha": ["changsha"], "luo": ["luocheng"], "xuchang": ["xuchang_siege"], "ye": ["ye_final"],
    "jianye": ["jianye_final"],
}
attached = []
by_id = {p["id"]: p for p in places}
for pid, maps in BATTLE_MAPS.items():
    p = by_id[pid]
    for m in maps:
        if (MAPS / f"{m}.json").exists() and m not in p.get("battle_maps", []):
            p.setdefault("battle_maps", []).append(m)
            attached.append(f"{pid}:{m}")
(W / "places.json").write_text(json.dumps(places, ensure_ascii=False, indent=1), encoding="utf-8")

routes = json.loads((W / "routes.json").read_text(encoding="utf-8"))
NEW_ROUTES = [("fu", "luofeng", "mountain"), ("luofeng", "luo", "road")]
pairs = {frozenset((r["a"], r["b"])) for r in routes}
for a, b, k in NEW_ROUTES:
    if frozenset((a, b)) not in pairs:
        routes.append({"a": a, "b": b, "kind": k})
(W / "routes.json").write_text(json.dumps(routes, ensure_ascii=False, indent=1), encoding="utf-8")
print("places", len(places), "routes", len(routes), "battle_maps attached", attached)
