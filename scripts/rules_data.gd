class_name RulesData
extends RefCounted
## 편집 가능한 규칙 수치 읽기: data/rules/<name>.json (morale, capture, difficulty …).
## 키는 점 경로("hurt.big"), 파일·키가 없으면 코드의 기본값을 쓴다. 편집기가 저장한 뒤 reload() 로 다시 읽는다.
## 각 파일의 "_doc" 은 키 설명(한국어) — 값으로 쓰지 않는다.

const DIR := "res://data/rules/"
static var _cache := {}


static func rules(name: String) -> Dictionary:
	if not _cache.has(name):
		var d: Variant = null
		var p := DIR + name + ".json"
		if FileAccess.file_exists(p):
			d = BattleGrid.read_json(p)
		_cache[name] = d if d is Dictionary else {}
	return _cache[name]


static func reload(name := "") -> void:
	if name == "":
		_cache.clear()
	else:
		_cache.erase(name)


## Value at dotted `path` in data/rules/<name>.json, or `def`.
static func val(name: String, path: String, def: Variant = null) -> Variant:
	var cur: Variant = rules(name)
	for k in path.split("."):
		if cur is Dictionary and (cur as Dictionary).has(k):
			cur = cur[k]
		else:
			return def
	return cur


static func num(name: String, path: String, def: float) -> float:
	var v: Variant = val(name, path, def)
	return float(v) if v is float or v is int else def


static func list(name: String, path: String, def: Array) -> Array:
	var v: Variant = val(name, path, def)
	return v if v is Array else def
