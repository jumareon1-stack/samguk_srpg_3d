class_name ScenarioModel
extends RefCounted
## 시나리오 에디터의 데이터·검사 (UI 없음 — tests/editor_scenario_test.gd 가 직접 쓴다).
## 캠페인 data/campaign/<id>.json: chapters[{id,title,year,season,battle,battle_title,intro,win,lose}].
## 단계 형식·의미는 scripts/world_map.gd _step() 과 같다 (한 단계 = 한 종류로 다룬다).

const PARTS := ["intro", "win", "lose"]
const PART_NAMES := {"intro": "도입", "win": "승리", "lose": "패배"}
## Order = which key decides the step's type when one step carries several.
const STEP_TYPES := ["narrate", "say", "focus", "march", "control", "mark", "year", "wait", "scene", "comic", "theater", "join"]
## 행군에 나오는 병사 그림 (assets/world/2d/march)
const MARCH_TROOPS := {"spear": "창병", "halberd": "극병", "heavy": "중보병", "bow": "궁병", "cavalry": "기병", "tiger_cav": "호표기",
	"xiliang_cav": "서량 철기", "baima": "백마의종", "peasant": "황건·민병", "civilian": "백성"}
const STEP_NAMES := {"narrate": "해설", "say": "대사", "focus": "카메라", "march": "행군", "control": "판도",
	"mark": "표식", "year": "연표", "wait": "대기", "scene": "삽화", "comic": "만화", "theater": "전역도", "join": "합류"}
const SEASONS := ["", "spring", "summer", "autumn", "winter"]
const SEASON_NAMES := {"": "(없음)", "spring": "봄", "summer": "여름", "autumn": "가을", "winter": "겨울"}
const MARK_ICONS := ["battle", "fire", "flag"]
const MARK_NAMES := {"battle": "戰 전투", "fire": "火 불", "flag": "旗 깃발"}

var path := ""
var data: Dictionary = {}
var geo: Dictionary = {}
var places: Dictionary = {}          # id -> place
var place_ids: Array = []            # in file order
var routes: Array = []
var adj: Dictionary = {}
var factions: Dictionary = {}
var maps: Dictionary = {}            # battle map id -> name
var generals: Array = []             # roster names (sorted, unique)
var _saved := ""


# ------------------------------------------------------------------ load / save

func load_refs(world_dir := "res://data/world/", maps_dir := "res://data/maps/", generals_path := "res://data/generals.json") -> String:
	var g: Variant = EdCommon.read_json(world_dir + "geo.json")
	var p: Variant = EdCommon.read_json(world_dir + "places.json")
	var r: Variant = EdCommon.read_json(world_dir + "routes.json")
	var f: Variant = EdCommon.read_json(world_dir + "factions.json")
	if not (g is Dictionary and p is Array and r is Array and f is Dictionary):
		return "월드 데이터를 읽지 못했습니다"
	geo = g
	routes = r
	factions = f
	places.clear()
	place_ids.clear()
	for x in p:
		places[String(x["id"])] = x
		place_ids.append(String(x["id"]))
	adj.clear()
	for i in routes.size():
		var rt: Dictionary = routes[i]
		for pair in [[String(rt["a"]), String(rt["b"])], [String(rt["b"]), String(rt["a"])]]:
			if not adj.has(pair[0]):
				adj[pair[0]] = []
			(adj[pair[0]] as Array).append(pair[1])
	maps = WorldModel.scan_maps(maps_dir)
	generals.clear()
	var gl: Variant = EdCommon.read_json(generals_path)
	if gl is Array:
		var seen := {}
		for x in gl:
			var n := String((x as Dictionary).get("name", ""))
			if n != "" and not seen.has(n):
				seen[n] = true
				generals.append(n)
		generals.sort()
	return ""


static func list_campaigns(dir := "res://data/campaign/") -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(dir + f)
	out.sort()
	return out


## 새 시나리오 파일의 내용. 지금 시나리오를 베끼거나(copy), 시작 장수·판도만 이어받아 빈 장 하나로 시작한다.
func new_campaign(id: String, title: String, copy: bool) -> Dictionary:
	var d := data.duplicate(true)
	d["id"] = id
	d["title"] = title
	d.erase("_doc")
	if not copy:
		d["chapters"] = [{"id": "ch01", "title": "새 장", "year": 184, "season": "spring", "intro": [{"narrate": "…"}], "win": [], "lose": []}]
	return d


func load_campaign(p: String) -> String:
	var d: Variant = EdCommon.read_json(p)
	if not d is Dictionary:
		return "캠페인을 읽지 못했습니다: " + p
	path = p
	data = d
	if not data.has("chapters"):
		data["chapters"] = []
	mark_saved()
	return ""


func _text() -> String:
	return JSON.stringify(WorldModel.normalize(data))


func mark_saved() -> void:
	_saved = _text()


func is_dirty() -> bool:
	return _text() != _saved


func save(to_path := "") -> String:
	var errs := validate()
	if not errs.is_empty():
		return "검사 오류 %d건 — 저장하지 않음: %s" % [errs.size(), errs[0]]
	var e := EdCommon.write_json(path if to_path == "" else to_path, WorldModel.normalize(data))
	if e != "":
		return e
	mark_saved()
	return ""


func snapshot() -> Dictionary:
	return data.duplicate(true)


func restore(s: Dictionary) -> void:
	data = s


# ------------------------------------------------------------------ chapters

func chapters() -> Array:
	return data["chapters"]


func unique_chapter_id() -> String:
	var used := {}
	for c in chapters():
		used[String(c.get("id", ""))] = true
	var n := chapters().size() + 1
	while used.has("ch%02d" % n):
		n += 1
	return "ch%02d" % n


func add_chapter(at := -1) -> int:
	var prev: Dictionary = chapters()[chapters().size() - 1] if not chapters().is_empty() else {}
	var c := {"id": unique_chapter_id(), "title": "새 장", "year": int(prev.get("year", 184)), "season": "spring",
		"intro": [{"narrate": "…"}], "win": [], "lose": []}
	var i := chapters().size() if at < 0 or at > chapters().size() else at
	chapters().insert(i, c)
	return i


func duplicate_chapter(i: int) -> int:
	var c: Dictionary = (chapters()[i] as Dictionary).duplicate(true)
	c["id"] = unique_chapter_id()
	c["title"] = String(c.get("title", "")) + " (사본)"
	chapters().insert(i + 1, c)
	return i + 1


func delete_chapter(i: int) -> void:
	chapters().remove_at(i)


func move_chapter(i: int, d: int) -> int:
	var j := i + d
	if j < 0 or j >= chapters().size():
		return i
	var c: Variant = chapters()[i]
	chapters().remove_at(i)
	chapters().insert(j, c)
	return j


# ------------------------------------------------------------------ steps

func steps(ci: int, part: String) -> Array:
	var c: Dictionary = chapters()[ci]
	if not c.has(part):
		c[part] = []
	return c[part]


static func step_type(st: Dictionary) -> String:
	for t in STEP_TYPES:
		if st.has(t):
			return t
	return ""


## 전역도가 있는 전투 id
static func theaters() -> Array:
	var d := DirAccess.open(TheaterView.DIR)
	return Array(d.get_files()).filter(func(f): return f.ends_with(".json")).map(func(f): return f.get_basename()) if d else []


func default_step(t: String, ci := -1) -> Dictionary:
	var first_place := String(place_ids[0]) if not place_ids.is_empty() else ""
	var first_fac := String(factions.keys()[0]) if not factions.is_empty() else ""
	var c: Dictionary = chapters()[ci] if ci >= 0 and ci < chapters().size() else {}
	match t:
		"narrate": return {"narrate": "해설을 쓰세요."}
		"say": return {"say": "대사를 쓰세요.", "who": generals[0] if not generals.is_empty() else ""}
		"focus": return {"focus": first_place, "zoom": 2.5}
		"march": return {"march": {"faction": first_fac, "label": "", "path": [first_place, first_place]}}
		"control": return {"control": {first_place: first_fac}}
		"mark": return {"mark": {"place": first_place, "icon": "battle"}}
		"year": return {"year": int(c.get("year", 184)), "season": String(c.get("season", "spring"))}
		"wait": return {"wait": 0.5}
		"scene": return {"scene": "", "lines": ["나레이션을 쓰세요."]}
		"comic":
			var all := EdAssets.comics()
			return {"comic": all[0] if not all.is_empty() else "res://assets/story/폴더"}
		"theater":
			var b := String(c.get("battle", ""))
			return {"theater": b if TheaterView.exists(b) else (theaters()[0] if not theaters().is_empty() else "")}
		"join": return {"join": [], "items": []}
	return {}


func add_step(ci: int, part: String, at: int, t: String) -> int:
	var s := steps(ci, part)
	var i := s.size() if at < 0 or at > s.size() else at
	s.insert(i, default_step(t, ci))
	return i


func delete_step(ci: int, part: String, si: int) -> void:
	steps(ci, part).remove_at(si)


func duplicate_step(ci: int, part: String, si: int) -> int:
	var s := steps(ci, part)
	s.insert(si + 1, (s[si] as Dictionary).duplicate(true))
	return si + 1


func move_step(ci: int, part: String, si: int, d: int) -> int:
	var s := steps(ci, part)
	var j := si + d
	if j < 0 or j >= s.size():
		return si
	var x: Variant = s[si]
	s.remove_at(si)
	s.insert(j, x)
	return j


func place_name(id: String) -> String:
	return String((places.get(id, {}) as Dictionary).get("name", id))


func faction_name(id: String) -> String:
	return String((factions.get(id, {}) as Dictionary).get("name", id))


## One line for the step list.
func summary(st: Dictionary) -> String:
	var t := step_type(st)
	var head := "[%s] " % STEP_NAMES.get(t, "?")
	match t:
		"narrate": return head + String(st["narrate"]).replace("\n", " ")
		"say": return head + "%s: %s" % [st.get("who", ""), String(st["say"]).replace("\n", " ")]
		"focus":
			var f: Variant = st["focus"]
			var where := place_name(String(f)) if f is String else "(%.1f, %.1f)" % [float(f[0]), float(f[1])]
			return head + "%s ×%.1f" % [where, float(st.get("zoom", 2.5))]
		"march":
			var m: Dictionary = st["march"]
			var names: Array = []
			for p in m.get("path", []):
				names.append(place_name(String(p)))
			return head + "%s %s: %s" % [faction_name(String(m.get("faction", ""))), m.get("label", ""), " → ".join(names)]
		"control":
			var parts: Array = []
			for k in st["control"]:
				parts.append("%s=%s" % [place_name(String(k)), faction_name(String(st["control"][k]))])
			return head + ", ".join(parts)
		"mark":
			var m: Dictionary = st["mark"]
			return head + "%s %s" % [place_name(String(m.get("place", ""))), MARK_NAMES.get(String(m.get("icon", "battle")), "")]
		"year": return head + "%d년 %s" % [int(st["year"]), SEASON_NAMES.get(String(st.get("season", "")), "")]
		"wait": return head + "%.1f초" % float(st["wait"])
		"scene": return head + String(st["scene"]).get_base_dir().get_file()
		"comic":
			var pg: Array = st.get("pages", [])
			return head + String(st["comic"]).get_file() + (" %d–%d쪽" % [int(pg[0]), int(pg[1])] if pg.size() == 2 else "")
		"theater": return head + String(maps.get(st["theater"], st["theater"]))
		"join": return head + ", ".join(st["join"])
	return "[?] " + JSON.stringify(st)


# ------------------------------------------------------------------ routes / preview helpers

## Shortest chain of places a → b over routes.json (BFS by hops), as world_map.gd path_ids.
func path_ids(a: String, b: String) -> Array:
	var prev := {a: ""}
	var q: Array = [a]
	while not q.is_empty():
		var c: String = q.pop_front()
		if c == b:
			break
		for n in adj.get(c, []):
			if not prev.has(n):
				prev[n] = c
				q.append(n)
	if not prev.has(b):
		return [a, b]
	var out: Array = []
	var c := b
	while c != "":
		out.push_front(c)
		c = prev[c]
	return out


## Full hop chain for a march path (consecutive duplicates dropped).
func march_chain(path_list: Array) -> Array:
	var out: Array = []
	for i in path_list.size() - 1:
		var hop := path_ids(String(path_list[i]), String(path_list[i + 1]))
		for k in hop.size():
			if out.is_empty() or out[out.size() - 1] != hop[k]:
				out.append(hop[k])
	if out.is_empty() and path_list.size() == 1:
		out.append(String(path_list[0]))
	return out


## 판도 (place -> faction) just after step si of part in chapter ci — as the game would have it
## when jumping to that chapter (earlier chapters' intro + win, then this chapter's steps).
func control_at(ci: int, part: String, si: int) -> Dictionary:
	var ctl := (data.get("start_control", {}) as Dictionary).duplicate()
	var ch := chapters()
	for i in mini(ci, ch.size()):
		for p in ["intro", "win"]:
			for st in (ch[i] as Dictionary).get(p, []):
				if st.has("control"):
					ctl.merge(st["control"], true)
	if ci < 0 or ci >= ch.size():
		return ctl
	var seq: Array = []
	if part != "intro":
		seq.append_array((ch[ci] as Dictionary).get("intro", []))
	var s: Array = (ch[ci] as Dictionary).get(part, [])
	seq.append_array(s.slice(0, si + 1))
	for st in seq:
		if st.has("control"):
			ctl.merge(st["control"], true)
	return ctl


# ------------------------------------------------------------------ validation

func validate() -> Array[String]:
	var errs: Array[String] = []
	for k in data.get("start_control", {}):
		if not places.has(String(k)):
			errs.append("시작 판도: 없는 지명 " + String(k))
		if not factions.has(String(data["start_control"][k])):
			errs.append("시작 판도: 없는 세력 %s" % data["start_control"][k])
	var ids := {}
	var ch := chapters()
	for ci in ch.size():
		var c: Dictionary = ch[ci]
		var where := "%d장" % (ci + 1)
		var cid := String(c.get("id", ""))
		if cid == "":
			errs.append(where + ": id 가 비었음")
		elif ids.has(cid):
			errs.append(where + ": 장 id 중복 " + cid)
		ids[cid] = true
		if String(c.get("title", "")).strip_edges() == "":
			errs.append(where + ": 제목이 비었음")
		if c.has("year") and not (c["year"] is float or c["year"] is int):
			errs.append(where + ": 연도가 숫자가 아님")
		if not SEASONS.has(String(c.get("season", ""))):
			errs.append(where + ": 계절 오류 %s" % c.get("season", ""))
		var b := String(c.get("battle", ""))
		if b != "" and not maps.has(b):
			errs.append(where + ": 없는 전투맵 " + b)
		for part in PARTS:
			var s: Array = c.get(part, [])
			for si in s.size():
				for e in validate_step(s[si]):
					errs.append("%s %s %d: %s" % [where, PART_NAMES[part], si + 1, e])
	return errs


func validate_step(st: Variant) -> Array[String]:
	var e: Array[String] = []
	if not st is Dictionary:
		e.append("단계가 객체가 아님")
		return e
	var t := step_type(st)
	match t:
		"":
			e.append("모르는 단계")
		"theater":
			if not TheaterView.exists(String(st["theater"])):
				e.append("전역도가 없음: %s" % st["theater"])
		"narrate":
			if String(st["narrate"]).strip_edges() == "":
				e.append("해설이 비었음")
		"say":
			if String(st["say"]).strip_edges() == "":
				e.append("대사가 비었음")
			if String(st.get("who", "")).strip_edges() == "":
				e.append("말하는 이가 비었음")
		"focus":
			var f: Variant = st["focus"]
			if f is String:
				if not places.has(f):
					e.append("없는 지명 " + String(f))
			elif not (f is Array and (f as Array).size() == 2):
				e.append("focus 는 지명 또는 [경도, 위도]")
		"march":
			var m: Variant = st["march"]
			if not m is Dictionary:
				e.append("march 형식 오류")
			else:
				if not factions.has(String(m.get("faction", ""))):
					e.append("없는 세력 %s" % m.get("faction", ""))
				if not MARCH_TROOPS.has(String(m.get("troop", "spear"))):
					e.append("없는 행군 병사 %s" % m.get("troop"))
				var pth: Array = m.get("path", [])
				if pth.size() < 2:
					e.append("행군 경로는 지명 2곳 이상")
				for p in pth:
					if not places.has(String(p)):
						e.append("없는 지명 %s" % p)
		"control":
			var c: Variant = st["control"]
			if not c is Dictionary or (c as Dictionary).is_empty():
				e.append("판도 변경이 비었음")
			else:
				for k in c:
					if not places.has(String(k)):
						e.append("없는 지명 %s" % k)
					if not factions.has(String(c[k])):
						e.append("없는 세력 %s" % c[k])
		"mark":
			var m: Variant = st["mark"]
			if not m is Dictionary or not places.has(String((m as Dictionary).get("place", ""))):
				e.append("표식: 없는 지명")
			elif not MARK_ICONS.has(String(m.get("icon", "battle"))):
				e.append("표식 모양 오류 %s" % m.get("icon", ""))
		"year":
			if not (st["year"] is float or st["year"] is int):
				e.append("연도가 숫자가 아님")
			if not SEASONS.has(String(st.get("season", ""))):
				e.append("계절 오류")
		"wait":
			if not (st["wait"] is float or st["wait"] is int) or float(st["wait"]) < 0:
				e.append("대기 시간 오류")
		"comic":
			var pg: Variant = st.get("pages", [1, 1])
			if not (pg is Array and pg.size() == 2 and int(pg[0]) >= 1 and int(pg[1]) >= int(pg[0])):
				e.append("만화 쪽 범위는 [첫 쪽, 끝 쪽]")
		"join":
			if not st["join"] is Array:
				e.append("합류는 장수 id 목록")
	return e


## Soft warnings (save still allowed): speakers without a roster entry / portrait.
func warnings() -> Array[String]:
	var w: Array[String] = []
	if generals.is_empty():
		return w
	var ch := chapters()
	for ci in ch.size():
		for part in PARTS:
			var s: Array = (ch[ci] as Dictionary).get(part, [])
			for si in s.size():
				var st: Dictionary = s[si]
				if step_type(st) == "say" and not generals.has(String(st.get("who", ""))):
					w.append("%d장 %s %d: 명부에 없는 이름 '%s' (초상 없음)" % [ci + 1, PART_NAMES[part], si + 1, st.get("who", "")])
	return w
