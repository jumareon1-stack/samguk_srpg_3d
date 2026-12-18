class_name RulesModel
extends RefCounted
## 규칙·AI 설정 에디터의 자료: data/rules/*.json 과 data/ai_personality.json 을 읽고 고치고 저장한다.
## 값의 자료형은 원래 파일을 따른다(수·참거짓·글·목록). "_doc" 은 설명으로만 쓰고 그대로 보존한다.

const FILES := [
	["ai", "적 AI 판단", "res://data/rules/ai.json"],
	["personality", "지휘관 성향", "res://data/ai_personality.json"],
	["score", "전투 점수·적응", "res://data/rules/score.json"],
	["morale", "사기·와해", "res://data/rules/morale.json"],
	["capture", "포획·등용", "res://data/rules/capture.json"],
	["difficulty", "난이도", "res://data/rules/difficulty.json"],
	["battlefield", "바람·밀치기", "res://data/rules/battlefield.json"],
	["growth", "성장·특성 등급", "res://data/rules/growth.json"],
]
## 항목을 더하고 뺄 수 있는 사전 {파일: {키: 새 항목의 본}}
const OPEN := {
	"personality": {"generals": {"style": ["balanced"], "risk": 0.0}},
	"growth": {"generals": {"grow": {"war": "A"}}},
}

var paths := {}            # id -> path
var data := {}             # id -> Dictionary (편집 중)
var saved := {}            # id -> Dictionary (파일에 있는 값)
var load_error := ""


func load_all(dir := "") -> bool:
	load_error = ""
	for f in FILES:
		var p: String = f[2] if dir == "" else dir.path_join(String(f[2]).get_file())
		paths[f[0]] = p
		var d: Variant = EdJson.read(p)
		if not d is Dictionary:
			load_error += "%s 을(를) 읽지 못했습니다. " % p
			continue
		data[f[0]] = d
		saved[f[0]] = (d as Dictionary).duplicate(true)
	return load_error == ""


func dirty(id: String) -> bool:
	return not EdJson.same(data.get(id, {}), saved.get(id, {}))


func any_dirty() -> bool:
	for id in data:
		if dirty(id):
			return true
	return false


## 파일 전체 설명.
func about(id: String) -> String:
	var doc: Dictionary = data[id].get("_doc", {})
	return String(doc.get("", doc.get("설명", "")))


## 키 경로의 설명. "levels.easy.name" 은 "levels.<id>.name" 도 찾는다. 없으면 "".
func doc(id: String, path: Array) -> String:
	var d: Dictionary = data[id].get("_doc", {})
	var k := ".".join(PackedStringArray(path.map(func(x): return str(x))))
	if d.has(k):
		return String(d[k])
	if path.size() >= 2:
		var w := path.duplicate()
		w[1] = "<id>"
		k = ".".join(PackedStringArray(w.map(func(x): return str(x))))
		if d.has(k):
			return String(d[k])
		return _piece(String(d.get(str(path[0]), "")), str(path[-1]))
	return ""


## 묶음 설명 "… care 설명: guard 수비, delay 지연; …" 에서 그 키의 조각만.
static func _piece(text: String, key: String) -> String:
	var re := RegEx.new()
	re.compile("(?:^|[\\s,;:/])" + key + "(?:/\\w+)*\\s*=?\\s*([^,;.]*[^,;.\\s\\w/=][^,;]*)")
	var m := re.search(text)
	return m.get_string(1).strip_edges().trim_suffix(".") if m else ""


func value(id: String, path: Array) -> Variant:
	return EdJson.get_at(data[id], path)


func saved_value(id: String, path: Array) -> Variant:
	return EdJson.get_at(saved[id], path)


func changed(id: String, path: Array) -> bool:
	return not EdJson.same(value(id, path), saved_value(id, path))


## 글로 친 값을 넣는다. "" 이면 성공, 아니면 오류 글.
func set_text(id: String, path: Array, text: String) -> String:
	var old: Variant = value(id, path)
	var v: Variant = text
	if not old is String:
		var r := EdJson.try_parse(text)
		if not r[0] or r[1] == null:
			return "값을 읽을 수 없습니다: %s" % text
		v = r[1]
		var num := (old is int or old is float) and (v is int or v is float)
		if not num and typeof(v) != typeof(old):
			return "자료형이 다릅니다: %s" % text
	elif text.strip_edges() == "":
		return "빈 글은 넣을 수 없습니다"
	var err := check(id, path, v)
	if err != "":
		return err
	EdJson.set_at(data[id], path, v)
	return ""


## 값의 뜻에 맞는지 (등급 글자, 성향 id, 위험 범위, 확률 …).
func check(id: String, path: Array, v: Variant) -> String:
	if id == "personality":
		var styles: Dictionary = data[id].get("styles", {})
		if path[-1] == "risk" and (float(v) < -1.0 or float(v) > 1.0):
			return "위험 감수는 -1 ~ 1 입니다"
		if path[-1] == "style":
			for s in (v if v is Array else [v]):
				if not styles.has(str(s)):
					return "없는 성향: %s (있는 것: %s)" % [s, ", ".join(PackedStringArray(styles.keys()))]
	if id == "growth" and path.size() >= 3 and path[-2] == "grow" and not String(v) in ["S", "A", "B", "C", "D"]:
		return "성장 등급은 S·A·B·C·D 입니다"
	if id == "capture" and path[-1] in ["base", "min", "max", "hp_line"] and (float(v) < 0.0 or float(v) > 1.0):
		return "0 ~ 1 사이여야 합니다"
	if id == "difficulty" and path == ["default"] and not data[id]["levels"].has(String(v)):
		return "없는 난이도: %s" % v
	return ""


func can_add(id: String, path: Array) -> bool:
	return path.size() == 1 and (OPEN.get(id, {}) as Dictionary).has(path[0])


func add_entry(id: String, path: Array, key: String, known: Dictionary) -> String:
	var d: Dictionary = value(id, path)
	if key == "" or not known.has(key):
		return "없는 장수 id: %s" % key
	if d.has(key):
		return "이미 있습니다: %s" % key
	d[key] = OPEN[id][path[0]].duplicate(true)
	return ""


func remove_entry(id: String, path: Array) -> void:
	var parent: Variant = value(id, path.slice(0, -1))
	if parent is Dictionary:
		parent.erase(path[-1])


func revert(id: String, path: Array) -> void:
	var v: Variant = saved_value(id, path)
	EdJson.set_at(data[id], path, v.duplicate(true) if v is Dictionary or v is Array else v)


func save(id: String) -> String:
	var e := EdJson.write(paths[id], data[id])
	if e == "":
		saved[id] = (data[id] as Dictionary).duplicate(true)
	return e
