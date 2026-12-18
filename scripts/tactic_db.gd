class_name TacticDB
extends RefCounted
## 전술 데이터 (data/tactics.json) — battle.gd 가 이름·색·1회 제한·사거리·위력·날씨 배율을 여기서 읽는다.
## 효과의 모양(불길·물바다·돌무더기·용)은 battle_tactics.gd 의 cast 가 그대로 그리고, 숫자만 이 파일을 따른다.

const PATH := "res://data/tactics.json"
static var _by: Dictionary = {}
static var _ids: Array = []


static func load_data() -> void:
	if not _by.is_empty():
		return
	var d: Variant = BattleGrid.read_json(PATH)
	var list: Array = d.get("tactics", []) if d is Dictionary else []
	list = list.duplicate()
	list.sort_custom(func(a, b): return int(a.get("hotkey", 99)) < int(b.get("hotkey", 99)))
	for t in list:
		_by[String(t["id"])] = t
		_ids.append(String(t["id"]))


static func get_t(id: String) -> Dictionary:
	load_data()
	return _by.get(id, {})


## Tactic ids in hotkey order (key 1 = first).
static func ids() -> Array:
	load_data()
	return _ids.duplicate()


static func names() -> Dictionary:
	load_data()
	var o := {}
	for id in _ids:
		o[id] = String(_by[id].get("name", id))
	return o


static func colors() -> Dictionary:
	load_data()
	var o := {}
	for id in _ids:
		o[id] = Color.from_string(String(_by[id].get("color", "#ffcc80bf")), Color(1, 0.8, 0.5, 0.75))
	return o


## Ids usable once per battle (uses_per_battle == 1).
static func once() -> Array:
	load_data()
	return _ids.filter(func(id): return int(_by[id].get("uses_per_battle", 0)) == 1)


## [min, max] Manhattan range before the high-ground bonus.
static func range_of(id: String) -> Vector2i:
	var r: Array = get_t(id).get("range", [1, 2])
	return Vector2i(int(r[0]), int(r[1]))


static func high_ground(id: String) -> bool:
	return bool(get_t(id).get("high_ground", true))


## Power multiplier `key` of tactic id (falls back to `def` when the data lacks it).
static func power(id: String, key: String, def: float) -> float:
	return float(get_t(id).get("power", {}).get(key, def))


static func min_damage(id: String, def: int) -> int:
	var t := get_t(id)
	return int(t.get("min_damage", def)) if not t.is_empty() else def


## Weather multiplier from the data; null when the tactic is unknown (caller falls back).
static func weather_mult(id: String, weather: String) -> Variant:
	var t := get_t(id)
	if t.is_empty():
		return null
	return float(t.get("weather", {}).get(weather, 1.0))
