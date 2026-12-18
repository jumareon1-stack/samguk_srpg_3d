class_name SkillModel
extends RefCounted
## 스킬·특성·아이템 에디터의 데이터 모델 (UI 없음 — tests/editor_skill_test.gd 가 직접 쓴다).
##   trait   : data/traits.json traits[]            (form 은 traits.json _schema 로 만든다)
##   ability : data/troop_types.json _abilities{}    (병종 능력 — 병종이 쓰는 id 는 지우기 전에 확인)
##   tactic  : data/tactics.json tactics[]           (TacticDB 가 읽는다)
##   item    : data/items.json items[]               (장비: slot weapon/armor/accessory · grade 일반/양품/명품 · fits · price)
##   skill   : data/skills.json skills[]             (패시브 effect[] / 액티브 target·shape·effects[] · learn 조건 — SkillDB)
## 참조 검사용으로 general_traits.json(특성 사용)과 generals.json(주인 힌트)을 읽기만 한다.

const KINDS := ["trait", "ability", "tactic", "item", "skill"]
const KIND_NAME := {"trait": "특성", "ability": "병종 능력", "tactic": "전술", "item": "장비", "skill": "스킬"}
const TRAIT_KINDS := {"generic": "범용 (등급 하/중/상/극)", "unique": "고유 (상위 장수 하나, Lv15 각성)", "item": "장비 특성 (명품 장비가 붙임)"}
const ITEM_SLOTS := {"weapon": "무기", "armor": "방어구", "accessory": "보물 (말·서책·인수)"}
const ITEM_GRADES := {"": "없음 (명품 고유 장비)", "일반": "일반", "양품": "양품", "명품": "명품"}
const SKILL_TYPES := {"passive": "패시브 (늘 켜짐·확률 발동)", "active": "액티브 (원하는 때 쓰기)"}
const SKILL_TARGETS := {"enemy": "적 부대", "ally": "아군 부대", "self": "자신", "cell": "칸"}
const SKILL_SHAPES := {"single": "한 부대", "radius": "둘레 (반경)", "line": "직선 (길이)", "cone": "부채꼴 (길이)"}
const SKILL_EFFECTS := {"damage": "피해", "status": "상태", "area_status": "둘레 상태", "knockback": "밀어내기", "pull": "끌어오기",
	"heal": "회복", "cleanse": "상태 해제", "morale": "사기", "self_status": "자신 상태", "self_heal": "자신 회복", "self_damage": "자신 HP 깎기"}
const LEARN_KEYS := {"lv": "장수 레벨 하한", "stat": "능력치 하한 {war: 70}", "apt": "병종 적성 하한 {cavalry: \"A\"}", "unique": "이 장수만 (장수 id)"}
const OPS := ["mul", "add", "set", "flag", "chance"]
const OP_NAME := {"mul": "곱(mul)", "add": "더하기(add)", "set": "지정(set)", "flag": "플래그(flag)", "chance": "확률(chance)"}
const TRAIT_CATS := ["무용", "통솔", "지략", "정치", "매력", "특수"]
const BASIS := {"history": "정사", "novel": "연의", "fiction": "가상"}
const ITEM_KINDS := {"weapon": "무기", "armor": "갑옷", "horse": "명마", "book": "병서·서책", "seal": "인수", "treasure": "보물"}
const RARITY := {"common": "보통", "rare": "희귀", "epic": "영웅", "legendary": "전설"}
const ITEM_BONUS := {"lead": ["통솔", -30, 30, 1], "war": ["무력", -30, 30, 1], "int": ["지력", -30, 30, 1], "pol": ["정치", -30, 30, 1],
	"cha": ["매력", -30, 30, 1], "hp": ["HP 배율+", -0.5, 1.0, 0.01], "atk": ["공격 배율+", -0.5, 1.0, 0.01],
	"def": ["방어+", -0.3, 0.3, 0.01], "move": ["이동+", -2, 3, 1], "range": ["사거리+", -1, 2, 1], "crit": ["필살+", 0.0, 0.5, 0.01],
	"pierce": ["방어 무시+", 0.0, 0.6, 0.01], "evade": ["회피+", 0.0, 0.5, 0.01], "status_resist": ["상태 저항+", 0.0, 1.0, 0.01],
	"skill_power": ["스킬 위력+", 0.0, 1.0, 0.01], "fire_taken": ["불 피해 배율±", -0.9, 2.0, 0.01], "arrow_taken": ["화살 피해 배율±", -1.0, 1.0, 0.01]}
const ELEMENTS := {"fire": "불", "water": "물", "earth": "땅", "thunder": "벼락", "morale": "사기", "dragon": "용"}
const TARGETS := {"cell": "칸", "enemy": "적 부대", "self": "자기 칸", "line": "직선"}
const AREAS := {"cell": "한 칸", "cross": "십자", "diamond2": "맨해튼 2", "line": "직선", "row3": "가로 3칸", "chain": "젖은 칸 연쇄"}
const LEAVES := {"": "없음", "fire": "불길", "flood": "물바다→진흙", "rubble": "돌무더기", "scorch": "그을음"}
const WEATHERS := ["clear", "rain", "typhoon", "snow", "heat", "fog", "sandstorm"]
const PARAM_TYPES := ["float", "int", "list", "dict", "str", "bool"]

var paths := {
	"trait": "res://data/traits.json",
	"ability": "res://data/troop_types.json",
	"tactic": "res://data/tactics.json",
	"item": "res://data/items.json",
	"skill": "res://data/skills.json",
	"gtraits": "res://data/general_traits.json",
	"generals": "res://data/generals.json",
}
var files := {}           # kind -> parsed file (trait/ability/tactic/item)
var gtraits: Array = []
var gen_names := {}       # id -> name
var dirty := {}
var history := EdCommon.History.new()     # {kind, id, rec, index} — rec null = 없던 레코드
var load_error := ""
var _orig := {}


func load_all(override := {}) -> bool:
	paths.merge(override, true)
	load_error = ""
	files.clear()
	for k in KINDS:
		var v: Variant = EdJson.read(paths[k])
		if not (v is Dictionary):
			if k in ["tactic", "item", "skill"] and not FileAccess.file_exists(paths[k]):
				v = {"_doc": "", k + "s": []}
			else:
				load_error += "%s 읽기 실패; " % paths[k]
				continue
		files[k] = v
	var g: Variant = EdJson.read(paths["gtraits"])
	gtraits = g if g is Array else []
	gen_names.clear()
	var gg: Variant = EdJson.read(paths["generals"])
	if gg is Array:
		for x in gg:
			gen_names[String(x["id"])] = String(x.get("name", ""))
	for x in gtraits:
		if not gen_names.has(String(x["id"])):
			gen_names[String(x["id"])] = String(x.get("name", ""))
	dirty.clear()
	history.clear()
	_orig.clear()
	return load_error == ""


# ------------------------------------------------------------------ 저장소 형태

func _list(kind: String) -> Array:
	match kind:
		"trait":
			return files["trait"]["traits"]
		"tactic":
			return files["tactic"]["tactics"]
		"item":
			return files["item"]["items"]
		"skill":
			return files["skill"]["skills"]
	return []


func _abil() -> Dictionary:
	return files["ability"]["_abilities"]


func ids(kind: String) -> Array[String]:
	var out: Array[String] = []
	if kind == "ability":
		for k in _abil():
			out.append(String(k))
	else:
		for x in _list(kind):
			out.append(String(x.get("id", "")))
	return out


func _index(kind: String, id: String) -> int:
	var l := _list(kind)
	for i in l.size():
		if String(l[i].get("id", "")) == id:
			return i
	return -1


func has(kind: String, id: String) -> bool:
	return _abil().has(id) if kind == "ability" else _index(kind, id) >= 0


func name_of(kind: String, id: String) -> String:
	var r := get_rec(kind, id)
	return String(r.get("name", ""))


## Deep copy. For abilities the id is put in as "id" (not stored in the file).
func get_rec(kind: String, id: String) -> Dictionary:
	if kind == "ability":
		if not _abil().has(id):
			return {}
		var r: Dictionary = {"id": id}
		r.merge((_abil()[id] as Dictionary).duplicate(true))
		return r
	var i := _index(kind, id)
	return (_list(kind)[i] as Dictionary).duplicate(true) if i >= 0 else {}


func set_rec(kind: String, id: String, rec: Dictionary, record_undo := true) -> void:
	var before := get_rec(kind, id)
	if EdJson.same(before, rec):
		return
	var key := kind + ":" + id
	if not _orig.has(key):
		_orig[key] = before if not before.is_empty() else null
	if record_undo:
		history.push({"kind": kind, "id": id, "rec": before if not before.is_empty() else null, "new_id": String(rec.get("id", id))})
	_write(kind, id, rec)


func _write(kind: String, id: String, rec: Dictionary) -> void:
	var nid := String(rec.get("id", id))
	if kind == "ability":
		var body := rec.duplicate(true)
		body.erase("id")
		var A := _abil()
		if A.has(id):
			if nid != id:   # 이름 바꾸기: 같은 자리에 둔다
				var copy := A.duplicate(true)
				A.clear()
				for k in copy:
					A[nid if k == id else k] = body if k == id else copy[k]
			else:
				EdJson.assign(A[id], body)
		else:
			A[nid] = body
	else:
		var i := _index(kind, id)
		if i >= 0:
			EdJson.assign(_list(kind)[i], rec.duplicate(true))
		else:
			_list(kind).append(rec.duplicate(true))
	dirty[kind] = true


func _remove(kind: String, id: String) -> void:
	if kind == "ability":
		_abil().erase(id)
	else:
		var i := _index(kind, id)
		if i >= 0:
			_list(kind).remove_at(i)
	dirty[kind] = true


## New record with defaults; returns its id.
func add(kind: String, base_id := "") -> String:
	var id := "new_" + kind
	var n := 1
	while has(kind, id):
		n += 1
		id = "new_%s_%d" % [kind, n]
	var rec := blank(kind)
	if base_id != "" and has(kind, base_id):
		rec = get_rec(kind, base_id)
		rec["name"] = String(rec.get("name", "")) + " 사본"
	rec["id"] = id
	history.push({"kind": kind, "id": id, "rec": null, "new_id": id})
	_write(kind, id, rec)
	return id


func blank(kind: String) -> Dictionary:
	match kind:
		"trait":
			return {"id": "", "name": "새 특성", "hanja": "", "category": "특수", "basis": "fiction", "description": "",
				"effect": [{"stat": "atk", "op": "mul", "value": 1.05}], "examples": []}
		"ability":
			return {"id": "", "name": "새 능력", "desc": "", "params": {}}
		"tactic":
			return {"id": "", "name": "새 전술", "hanja": "", "hotkey": 0, "element": "fire", "target": "cell", "range": [1, 2],
				"high_ground": true, "area": "cell", "power": {"center": 1.0}, "min_damage": 10, "uses_per_battle": 0, "cost": 0,
				"hits_allies": false, "weather": {}, "leaves": "", "requires": "", "color": "#ffcc80bf", "description": ""}
		"item":
			return {"id": "", "name": "새 장비", "hanja": "", "kind": "treasure", "slot": "accessory", "rarity": "common", "owner": "", "basis": "fiction",
				"bonus": {}, "traits": [], "abilities": {}, "description": ""}
		"skill":
			return {"id": "", "name": "새 스킬", "hanja": "", "type": "active", "description": "", "target": "enemy", "shape": "single",
				"range": [1, 1], "radius": 0, "cooldown": 3, "uses": 0, "effects": [{"type": "damage", "power": 1.2}], "learn": {"lv": 1}}
	return {}


## Delete (records undo). Callers confirm first when usage() is not empty.
func delete(kind: String, id: String) -> void:
	if not has(kind, id):
		return
	history.push({"kind": kind, "id": id, "rec": get_rec(kind, id), "new_id": "", "index": _pos(kind, id)})
	_remove(kind, id)


func _pos(kind: String, id: String) -> int:
	return ids(kind).find(id)


func revert(kind: String, id: String) -> Dictionary:
	var key := kind + ":" + id
	if _orig.has(key):
		if _orig[key] == null:
			delete(kind, id)
			return {}
		set_rec(kind, id, _orig[key])
	return get_rec(kind, id)


## Undo the last model change. Returns {kind, id} to show, or {}.
func undo() -> Dictionary:
	if not history.can_undo():
		return {}
	var ent: Dictionary = history._past.pop_back()
	var kind := String(ent["kind"])
	var cur_id := String(ent.get("new_id", ent["id"]))
	if ent["rec"] == null:                       # 추가를 되돌림
		_remove(kind, cur_id)
		return {"kind": kind, "id": ""}
	var rec: Dictionary = ent["rec"]
	if cur_id == "":                             # 삭제를 되돌림 — 원래 자리로
		_write(kind, String(rec["id"]), rec)
		_move_to(kind, String(rec["id"]), int(ent.get("index", -1)))
	elif cur_id != String(ent["id"]):           # id 바꾸기를 되돌림
		_write(kind, cur_id, rec)
	else:
		_write(kind, cur_id, rec)
	return {"kind": kind, "id": String(rec["id"])}


func _move_to(kind: String, id: String, idx: int) -> void:
	if idx < 0:
		return
	if kind == "ability":
		var A := _abil()
		var copy := A.duplicate(true)
		var keys := copy.keys()
		keys.erase(id)
		keys.insert(mini(idx, keys.size()), id)
		A.clear()
		for k in keys:
			A[k] = copy[k]
	else:
		var l := _list(kind)
		var i := _index(kind, id)
		var r: Variant = l[i]
		l.remove_at(i)
		l.insert(mini(idx, l.size()), r)


# ------------------------------------------------------------------ 참조

func schema() -> Dictionary:
	return files["trait"].get("_schema", {})


func classes() -> Dictionary:
	return files["ability"].get("_classes", {})


func troop_ids() -> Array[String]:
	var out: Array[String] = []
	for k in files["ability"]:
		if not String(k).begins_with("_"):
			out.append(String(k))
	return out


## Where an id is used: ["장수 조운", "병종 호표기 2단계", "아이템 적토마", ...]
func usage(kind: String, id: String) -> Array[String]:
	var out: Array[String] = []
	match kind:
		"trait":
			for g in gtraits:
				if (g.get("traits", []) as Array).has(id) or String(g.get("unique", "")) == id:
					out.append("장수 %s%s" % [g.get("name", g["id"]), " (고유)" if String(g.get("unique", "")) == id else ""])
			for it in _list("item"):
				if (it.get("traits", []) as Array).has(id):
					out.append("아이템 %s" % it.get("name", it["id"]))
		"ability":
			var T: Dictionary = files["ability"]
			for tid in troop_ids():
				var t: Dictionary = T[tid]
				if t.get("abilities", {}).has(id):
					out.append("병종 %s" % t.get("name", tid))
				var lv := 0
				for L in t.get("levels", []):
					lv += 1
					if lv > 1 and L.get("abilities", {}).has(id):
						out.append("병종 %s %d단계" % [t.get("name", tid), lv])
			for it in _list("item"):
				if it.get("abilities", {}).has(id):
					out.append("아이템 %s" % it.get("name", it["id"]))
		"skill":
			var r := get_rec("skill", id)
			var ow := String(r.get("owner", r.get("learn", {}).get("unique", "")))
			if ow != "":
				out.append("장수 %s (고유)" % gen_names.get(ow, ow))
		"tactic":
			for sk in _list("skill"):
				if String(sk.get("tactic", "")) == id:
					out.append("스킬 %s" % sk.get("name", sk["id"]))
		"item":
			pass
	return out


func trait_usage_counts() -> Dictionary:
	var c := {}
	for g in gtraits:
		for t in g.get("traits", []):
			c[t] = int(c.get(t, 0)) + 1
		if String(g.get("unique", "")) != "":
			c[String(g["unique"])] = int(c.get(String(g["unique"]), 0)) + 1
	return c


# ------------------------------------------------------------------ 검사

const ID_RE := "^[a-z][a-z0-9_]*$"


func validate(kind: String, rec: Dictionary, old_id := "") -> Array:
	var e := []
	var id := String(rec.get("id", ""))
	var re := RegEx.new()
	re.compile(ID_RE)
	if re.search(id) == null:
		e.append(["ID", "영문 소문자·숫자·_ (%s)" % id])
	elif id != old_id and has(kind, id):
		e.append(["ID", "이미 있는 id '%s'" % id])
	elif old_id != "" and id != old_id and not usage(kind, old_id).is_empty():
		e.append(["ID", "사용 중(%d곳)이라 id 를 바꿀 수 없음" % usage(kind, old_id).size()])
	if String(rec.get("name", "")).strip_edges() == "":
		e.append(["이름", "비어 있음"])
	match kind:
		"trait":
			_v_trait(e, rec)
			_v_examples(e, rec)
		"ability":
			_v_ability(e, rec)
		"tactic":
			_v_tactic(e, rec)
		"item":
			_v_item(e, rec)
		"skill":
			_v_skill(e, rec)
	return e


func stat_known(stat: String) -> bool:
	var S: Dictionary = schema()
	if S.get("stats", {}).has(stat) or S.get("flags", {}).has(stat):
		return true
	for k in S.get("stats", {}):
		if String(k).ends_with("*") and stat.begins_with(String(k).trim_suffix("*")):
			return true
	return false


func _v_trait(e: Array, rec: Dictionary) -> void:
	if String(rec.get("category", "")).strip_edges() == "":
		e.append(["분류", "비어 있음"])
	var tk := String(rec.get("kind", "generic"))
	if not TRAIT_KINDS.has(tk):
		e.append(["종류", "generic/unique/item (%s)" % tk])
	var ow := String(rec.get("owner", ""))
	if ow != "" and not gen_names.has(ow):
		e.append(["주인", "없는 장수 '%s'" % ow])
	_v_effects(e, rec.get("effect", []), "효과")
	if rec.has("awaken"):
		_v_effects(e, rec["awaken"], "각성 효과")


## Checks an effect list [{stat, op, value, when, params}] (traits, passive skills, awaken).
func _v_effects(e: Array, eff: Variant, label: String) -> void:
	var S: Dictionary = schema()
	if not (eff is Array):
		e.append([label, "목록이어야 함"])
		return
	var n := 0
	for ef in eff:
		n += 1
		var f := "%s %d" % [label, n]
		if not (ef is Dictionary):
			e.append([f, "{stat, op, value}"])
			continue
		var stat := String(ef.get("stat", ""))
		var op := String(ef.get("op", ""))
		var v: Variant = ef.get("value")
		if not stat_known(stat):
			e.append([f, "알 수 없는 stat '%s'" % stat])
		if not OPS.has(op):
			e.append([f, "op 는 mul/add/set/flag/chance"])
		if not ef.has("value"):
			e.append([f, "value 없음"])
		elif op == "mul" and not (typeof(v) in [TYPE_INT, TYPE_FLOAT] and float(v) >= 0.0 and float(v) <= 5.0):
			e.append([f, "mul 값은 0~5 숫자"])
		elif op in ["add", "chance"] and not (typeof(v) in [TYPE_INT, TYPE_FLOAT]):
			e.append([f, "%s 값은 숫자" % op])
		elif op == "chance" and (float(v) < 0.0 or float(v) > 1.0):
			e.append([f, "chance 값은 0~1"])
		elif op == "flag" and not (typeof(v) == TYPE_BOOL or v is Array or typeof(v) in [TYPE_INT, TYPE_FLOAT]):
			e.append([f, "flag 값은 true/false, 날씨 목록 또는 숫자"])
		var w: Variant = ef.get("when", {})
		if not (w is Dictionary):
			e.append([f + " 조건", "{}"])
			continue
		for k in w:
			if not S.get("when", {}).has(k):
				e.append([f + " 조건", "알 수 없는 조건 '%s'" % k])
			elif k in ["troop_class", "target_class"]:
				for c in (w[k] if w[k] is Array else [w[k]]):
					if not classes().has(String(c)):
						e.append([f + " 조건", "없는 병과 '%s'" % c])
			elif k == "troop_id":
				for c in (w[k] if w[k] is Array else [w[k]]):
					if not troop_ids().has(String(c)):
						e.append([f + " 조건", "없는 병종 '%s'" % c])
			elif k == "status":
				for c in (w[k] if w[k] is Array else [w[k]]):
					if not S.get("statuses", {}).has(String(c)):
						e.append([f + " 조건", "없는 상태 '%s'" % c])
			elif k in ["hp_below", "ally_adjacent_hp_below"] and not (typeof(w[k]) in [TYPE_INT, TYPE_FLOAT] and float(w[k]) > 0.0 and float(w[k]) <= 1.0):
				e.append([f + " 조건", "%s 는 0~1" % k])



func _v_examples(e: Array, rec: Dictionary) -> void:
	var ex: Variant = rec.get("examples", [])
	if ex is Array:
		for g in ex:
			if not gen_names.has(String(g)):
				e.append(["예시 장수", "없는 장수 '%s'" % g])


## Soft issues: _schema 의 stats/flags 구분과 op 가 어긋남 (런타임은 op 로 판단하므로 막지는 않는다).
func lint_trait(rec: Dictionary) -> Array:
	var w := []
	var S: Dictionary = schema()
	var n := 0
	for ef in rec.get("effect", []):
		n += 1
		if not (ef is Dictionary):
			continue
		var stat := String(ef.get("stat", ""))
		var op := String(ef.get("op", ""))
		if op == "flag" and not S.get("flags", {}).has(stat):
			w.append(["효과 %d" % n, "op flag 인데 %s 는 _schema.stats 에 있음" % stat])
		elif op != "flag" and S.get("flags", {}).has(stat):
			w.append(["효과 %d" % n, "%s 는 _schema.flags 인데 op %s" % [stat, op]])
	return w


func _v_ability(e: Array, rec: Dictionary) -> void:
	var p: Variant = rec.get("params", {})
	if not (p is Dictionary):
		e.append(["파라미터", "{이름: 형식}"])
		return
	for k in p:
		var v: Variant = p[k]
		if String(k).strip_edges() == "":
			e.append(["파라미터", "이름 비어 있음"])
		if v is String and not PARAM_TYPES.has(String(v)):
			e.append(["파라미터 " + String(k), "형식은 %s 또는 기본값 목록" % "/".join(PARAM_TYPES)])


func _v_tactic(e: Array, rec: Dictionary) -> void:
	if not ELEMENTS.has(String(rec.get("element", ""))):
		e.append(["속성", "알 수 없는 속성 '%s'" % rec.get("element", "")])
	if not TARGETS.has(String(rec.get("target", ""))):
		e.append(["대상", "알 수 없는 대상 '%s'" % rec.get("target", "")])
	if not AREAS.has(String(rec.get("area", ""))):
		e.append(["범위", "알 수 없는 범위 '%s'" % rec.get("area", "")])
	if not LEAVES.has(String(rec.get("leaves", ""))):
		e.append(["남김", "알 수 없는 값 '%s'" % rec.get("leaves", "")])
	var rg: Variant = rec.get("range", [])
	if not (rg is Array) or (rg as Array).size() != 2 or int(rg[0]) < 0 or int(rg[1]) < int(rg[0]) or int(rg[1]) > 10:
		e.append(["사거리", "[최소, 최대] 0~10, 최소 ≤ 최대"])
	UnitModel._rng(e, "최소 피해", rec.get("min_damage", 0), 0, 999)
	UnitModel._rng(e, "전투당 횟수", rec.get("uses_per_battle", 0), 0, 9)
	UnitModel._rng(e, "비용", rec.get("cost", 0), 0, 999)
	UnitModel._rng(e, "단축키", rec.get("hotkey", 0), 0, 9)
	var hk := int(rec.get("hotkey", 0))
	if hk > 0:
		for t in _list("tactic"):
			if String(t.get("id", "")) != String(rec.get("id", "")) and int(t.get("hotkey", 0)) == hk:
				e.append(["단축키", "%s 와 겹침" % t.get("name", t.get("id", ""))])
	var pw: Variant = rec.get("power", {})
	if not (pw is Dictionary):
		e.append(["위력", "{칸: 배율}"])
	else:
		for k in pw:
			UnitModel._rng(e, "위력 " + String(k), pw[k], 0.0, 10.0)
	var w: Variant = rec.get("weather", {})
	if not (w is Dictionary):
		e.append(["날씨", "{날씨: 배율}"])
	else:
		for k in w:
			if not WEATHERS.has(String(k)):
				e.append(["날씨", "알 수 없는 날씨 '%s'" % k])
			UnitModel._rng(e, "날씨 " + String(k), w[k], 0.0, 5.0)
	var c := String(rec.get("color", ""))
	if not Color.html_is_valid(c):
		e.append(["색", "#rrggbb 또는 #rrggbbaa"])


func _v_item(e: Array, rec: Dictionary) -> void:
	if not ITEM_KINDS.has(String(rec.get("kind", ""))):
		e.append(["종류", "알 수 없는 종류 '%s'" % rec.get("kind", "")])
	if not RARITY.has(String(rec.get("rarity", ""))):
		e.append(["등급", "알 수 없는 등급 '%s'" % rec.get("rarity", "")])
	var ow := String(rec.get("owner", ""))
	if ow != "" and not gen_names.has(ow):
		e.append(["주인", "없는 장수 '%s'" % ow])
	if rec.has("slot") and not ITEM_SLOTS.has(String(rec["slot"])):
		e.append(["칸", "weapon/armor/accessory (%s)" % rec["slot"]])
	if not ITEM_GRADES.has(String(rec.get("grade", ""))):
		e.append(["품질", "일반/양품/명품 (%s)" % rec.get("grade", "")])
	var fits: Variant = rec.get("fits", [])
	if not (fits is Array):
		e.append(["맞는 병과", "병과 목록"])
	else:
		for c in fits:
			if not classes().has(String(c)):
				e.append(["맞는 병과", "없는 병과 '%s'" % c])
	UnitModel._rng(e, "값", rec.get("price", 0), 0, 99999)
	var b: Variant = rec.get("bonus", {})
	if not (b is Dictionary):
		e.append(["보너스", "{}"])
	else:
		for k in b:
			if not ITEM_BONUS.has(String(k)):
				e.append(["보너스", "알 수 없는 항목 '%s'" % k])
			else:
				var spec: Array = ITEM_BONUS[k]
				UnitModel._rng(e, "보너스 " + String(spec[0]), b[k], float(spec[1]), float(spec[2]))
	for t in rec.get("traits", []):
		if _index("trait", String(t)) < 0:
			e.append(["특성", "없는 특성 '%s'" % t])
	var ab: Variant = rec.get("abilities", {})
	if not (ab is Dictionary):
		e.append(["능력", "{id: 파라미터}"])
	else:
		for a in ab:
			if not _abil().has(String(a)):
				e.append(["능력", "없는 능력 '%s'" % a])
			elif not (ab[a] is Dictionary):
				e.append(["능력 " + String(a), "파라미터는 {}"])


func _v_skill(e: Array, rec: Dictionary) -> void:
	var ty := String(rec.get("type", ""))
	if not SKILL_TYPES.has(ty):
		e.append(["종류", "passive/active (%s)" % ty])
	if String(rec.get("description", "")).strip_edges() == "":
		e.append(["설명", "비어 있음"])
	var ow := String(rec.get("owner", ""))
	if ow != "" and not gen_names.has(ow):
		e.append(["주인", "없는 장수 '%s'" % ow])
	var ln: Variant = rec.get("learn", {})
	if not (ln is Dictionary):
		e.append(["배우기", "{lv, stat, apt, unique}"])
	else:
		for k in ln:
			if not LEARN_KEYS.has(String(k)):
				e.append(["배우기", "알 수 없는 조건 '%s'" % k])
		UnitModel._rng(e, "배우기 레벨", ln.get("lv", 1), 1, 30)
		if ln.has("unique") and not gen_names.has(String(ln["unique"])):
			e.append(["배우기", "없는 장수 '%s'" % ln["unique"]])
		for st in (ln.get("stat", {}) as Dictionary if ln.get("stat", {}) is Dictionary else {}):
			if not st in ["lead", "war", "int", "pol", "cha"]:
				e.append(["배우기", "능력치는 lead/war/int/pol/cha (%s)" % st])
	if ty == "passive":
		_v_effects(e, rec.get("effect", []), "효과")
		return
	var tac := String(rec.get("tactic", ""))
	if tac != "":
		if _index("tactic", tac) < 0:
			e.append(["계책", "없는 전술 '%s'" % tac])
		return
	if not SKILL_TARGETS.has(String(rec.get("target", ""))):
		e.append(["대상", "enemy/ally/self/cell (%s)" % rec.get("target", "")])
	if not SKILL_SHAPES.has(String(rec.get("shape", ""))):
		e.append(["모양", "single/radius/line/cone (%s)" % rec.get("shape", "")])
	var rg: Variant = rec.get("range", [])
	if not (rg is Array) or (rg as Array).size() != 2 or int(rg[0]) < 0 or int(rg[1]) < int(rg[0]) or int(rg[1]) > 10:
		e.append(["사거리", "[최소, 최대] 0~10, 최소 ≤ 최대"])
	UnitModel._rng(e, "반경", rec.get("radius", 0), 0, 5)
	UnitModel._rng(e, "길이", rec.get("length", 1), 1, 8)
	UnitModel._rng(e, "재사용 대기", rec.get("cooldown", 0), 0, 20)
	UnitModel._rng(e, "전투당 횟수", rec.get("uses", 0), 0, 9)
	var fx: Variant = rec.get("effects", [])
	if not (fx is Array) or (fx as Array).is_empty():
		e.append(["효과", "하나 이상 {type, …}"])
		return
	var n := 0
	for ef in fx:
		n += 1
		if not (ef is Dictionary) or not SKILL_EFFECTS.has(String(ef.get("type", ""))):
			e.append(["효과 %d" % n, "알 수 없는 type '%s'" % (ef.get("type", "") if ef is Dictionary else ef)])
			continue
		var t := String(ef["type"])
		if t in ["status", "self_status", "area_status"] and not schema().get("statuses", {}).has(String(ef.get("status", ""))):
			e.append(["효과 %d" % n, "없는 상태 '%s'" % ef.get("status", "")])
		if ef.has("chance"):
			UnitModel._rng(e, "효과 %d 확률" % n, ef["chance"], 0.0, 1.0)
		if ef.has("power"):
			UnitModel._rng(e, "효과 %d 위력" % n, ef["power"], 0.0, 5.0)
		if ef.has("turns"):
			UnitModel._rng(e, "효과 %d 라운드" % n, ef["turns"], 1, 9)


func validate_all() -> Dictionary:
	var errs := []
	var warns := []
	for k in KINDS:
		var seen := {}
		for id in ids(k):
			if seen.has(id):
				errs.append([k, id, "ID", "중복"])
			seen[id] = true
			for x in validate(k, get_rec(k, id), id):
				errs.append([k, id, x[0], x[1]])
	for id in ids("trait"):
		for x in lint_trait(get_rec("trait", id)):
			warns.append(["trait", id, x[0], x[1]])
	var cnt := trait_usage_counts()
	for id in ids("trait"):
		if not cnt.has(id) and String(get_rec("trait", id).get("kind", "generic")) != "item":
			warns.append(["trait", id, "사용", "어느 장수도 쓰지 않음"])
	for t in cnt:
		if not has("trait", String(t)):
			errs.append(["trait", String(t), "참조", "general_traits 가 쓰는데 traits.json 에 없음"])
	for id in ids("ability"):
		if usage("ability", id).is_empty():
			warns.append(["ability", id, "사용", "어느 병종도 쓰지 않음"])
	# 병종이 쓰는 능력 id 가 정의돼 있는가
	var T: Dictionary = files["ability"]
	for tid in troop_ids():
		for a in T[tid].get("abilities", {}):
			if not _abil().has(String(a)):
				errs.append(["ability", String(a), "참조", "병종 %s 가 쓰는데 정의 없음" % tid])
	return {"errors": errs, "warnings": warns}


# ------------------------------------------------------------------ 저장

func is_dirty() -> bool:
	return not dirty.is_empty()


func save(to := {}) -> String:
	var err := ""
	for k in dirty.keys():
		var p := String(to.get(k, paths[k]))
		var r := EdJson.write(p, files[k])
		if r != "":
			err += "%s: %s; " % [p.get_file(), r]
		else:
			dirty.erase(k)
	if err == "":
		_orig.clear()
	return err


func save_all_to(to: Dictionary) -> String:
	for k in KINDS:
		dirty[k] = true
	return save(to)
