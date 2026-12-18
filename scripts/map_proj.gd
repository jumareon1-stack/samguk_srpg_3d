class_name MapProj
## 경위도 ↔ 세계 지도 단위 (data/world/geo.json 의 projection · size). 월드맵과 지도 편집기가 함께 쓴다.

const DEFAULT := {"lon0": 97.0, "lat0": 42.0, "sx": 40, "sy": 46}


static func proj(geo: Dictionary, lon: float, lat: float) -> Vector2:
	var pj: Dictionary = geo.get("projection", DEFAULT)
	return Vector2((lon - float(pj["lon0"])) * float(pj["sx"]), (float(pj["lat0"]) - lat) * float(pj["sy"]))


static func unproj(geo: Dictionary, m: Vector2) -> Vector2:
	var pj: Dictionary = geo.get("projection", DEFAULT)
	return Vector2(m.x / float(pj["sx"]) + float(pj["lon0"]), float(pj["lat0"]) - m.y / float(pj["sy"]))


static func size(geo: Dictionary) -> Vector2:
	var s: Array = geo.get("size", [1040, 966])
	return Vector2(float(s[0]), float(s[1]))
