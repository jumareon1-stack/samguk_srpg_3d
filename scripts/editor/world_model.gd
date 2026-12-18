class_name WorldModel
extends RefCounted
## 월드 에디터의 데이터·검사 (UI 없음 — tests/editor_world_test.gd 가 직접 쓴다).
## data/world/{geo,places,routes,factions}.json 을 읽고, 바뀐 파일만 EdCommon.write_json 으로 저장한다.

const FILES := ["geo", "places", "routes", "factions"]
const KINDS := ["capital", "city", "town", "pass", "battlefield", "port", "ford"]
const KIND_NAMES := {"capital": "도읍", "city": "성(치소)", "town": "현", "pass": "관문", "battlefield": "싸움터",
	"port": "항구", "ford": "나루"}
const ROUTE_KINDS := ["road", "mountain", "river", "sea"]
const ROUTE_NAMES := {"road": "관도", "mountain": "산길·잔도", "river": "물길", "sea": "바닷길"}
## Keys whose numbers are whole numbers in the files (JSON parsing turns every number into a float).
const INT_KEYS := ["size", "sx", "sy", "rank", "color", "year"]

var dir := "res://data/world/"
var maps_dir := "res://data/maps/"
var geo: Dictionary = {}
var places: Array = []
var routes: Array = []
var factions: Dictionary = {}
var map_names: Dictionary = {}          # battle map id -> display name
var _saved: Dictionary = {}             # file -> text as last loaded / saved (dirty check)


# ------------------------------------------------------------------ load / save

func load_all(world_dir := "res://data/world/", maps := "res://data/maps/") -> String:
	dir = world_dir if world_dir.ends_with("/") else world_dir + "/"
	maps_dir = maps if maps.ends_with("/") else maps + "/"
	var g: Variant = EdCommon.read_json(dir + "geo.json")
	var p: Variant = EdCommon.read_json(dir + "places.json")
	var r: Variant = EdCommon.read_json(dir + "routes.json")
	var f: Variant = EdCommon.read_json(dir + "factions.json")
	if not (g is Dictionary and p is Array and r is Array and f is Dictionary):
		return "월드 데이터를 읽지 못했습니다: " + dir
	geo = g
	places = p
	routes = r
	factions = f
	map_names = scan_maps(maps_dir)
	mark_saved()
	return ""


static func scan_maps(path: String) -> Dictionary:
	var out := {}
	var names := DirAccess.get_files_at(path)
	var ids: Array = []
	for n in names:
		if n.ends_with(".json"):
			ids.append(n.get_basename())
	ids.sort()
	for id in ids:
		var m: Variant = EdCommon.read_json(path + String(id) + ".json")
		out[id] = String((m as Dictionary).get("name", id)) if m is Dictionary else String(id)
	return out


func data_of(file: String) -> Variant:
	match file:
		"geo": return geo
		"places": return places
		"routes": return routes
		"factions": return factions
	return null


func _text(file: String) -> String:
	return JSON.stringify(normalize(data_of(file)))


func mark_saved() -> void:
	for f in FILES:
		_saved[f] = _text(f)


func dirty_files() -> Array:
	var out: Array = []
	for f in FILES:
		if _text(f) != String(_saved.get(f, "")):
			out.append(f)
	return out


func is_dirty() -> bool:
	return not dirty_files().is_empty()


## Validate, then write every changed file. Returns "" or the error text (nothing is written on error).
func save(to_dir := "") -> String:
	var errs := validate()
	if not errs.is_empty():
		return "검사 오류 %d건 — 저장하지 않음: %s" % [errs.size(), errs[0]]
	var d := dir if to_dir == "" else (to_dir if to_dir.ends_with("/") else to_dir + "/")
	var files := dirty_files() if to_dir == "" else FILES
	for f in files:
		var e := EdCommon.write_json(d + f + ".json", normalize(data_of(f)))
		if e != "":
			return "%s.json: %s" % [f, e]
	mark_saved()
	return ""


## Whole-number floats back to ints for INT_KEYS (recursively), so saved files keep "184" not "184.0".
static func normalize(v: Variant, as_int := false) -> Variant:
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = normalize(v[k], as_int or INT_KEYS.has(String(k)))
		return out
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(normalize(x, as_int))
		return out
	if as_int and v is float and is_equal_approx(v, roundf(v)):
		return int(roundf(v))
	return v


# ------------------------------------------------------------------ undo snapshots

func snapshot() -> Dictionary:
	return {"geo": geo, "places": places, "routes": routes, "factions": factions}.duplicate(true)


func restore(s: Dictionary) -> void:
	geo = s["geo"]
	places = s["places"]
	routes = s["routes"]
	factions = s["factions"]


# ------------------------------------------------------------------ geometry

func proj(lon: float, lat: float) -> Vector2:
	return MapProj.proj(geo, lon, lat)


func unproj(m: Vector2) -> Vector2:
	return MapProj.unproj(geo, m)


static func r2(x: float) -> float:
	return roundf(x * 100.0) / 100.0   # exact as the decimal literal (snappedf leaves 112.63000000000001)


func provinces() -> Array:
	return geo.get("provinces", [])


func province_ids() -> Array:
	var out: Array = []
	for p in provinces():
		out.append(String(p["id"]))
	return out


func province_name(id: String) -> String:
	for p in provinces():
		if String(p["id"]) == id:
			return String(p["name"])
	return "외지" if id == "foreign" else id


## Province id under a lon/lat point ("foreign" outside every polygon).
func province_at(lon: float, lat: float) -> String:
	var pt := Vector2(lon, lat)
	for p in provinces():
		var poly := PackedVector2Array()
		for q in p["pts"]:
			poly.append(Vector2(float(q[0]), float(q[1])))
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(pt, poly):
			return String(p["id"])
	return "foreign"


# ------------------------------------------------------------------ places

static func valid_id(id: String) -> bool:
	var re := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	return re.search(id) != null


func place_index(id: String) -> int:
	for i in places.size():
		if String(places[i]["id"]) == id:
			return i
	return -1


func place(id: String) -> Dictionary:
	var i := place_index(id)
	return places[i] if i >= 0 else {}


func unique_place_id(base := "place") -> String:
	var n := 1
	while place_index("%s_%d" % [base, n]) >= 0:
		n += 1
	return "%s_%d" % [base, n]


func add_place(lon: float, lat: float, kind := "town") -> Dictionary:
	var p := {"id": unique_place_id(), "name": "새 지명", "hanja": "", "kind": kind, "lon": r2(lon), "lat": r2(lat),
		"province": province_at(lon, lat), "note": ""}
	places.append(p)
	return p


func move_place(id: String, lon: float, lat: float) -> void:
	var p := place(id)
	if not p.is_empty():
		p["lon"] = r2(lon)
		p["lat"] = r2(lat)


func routes_of(id: String) -> Array:
	var out: Array = []
	for i in routes.size():
		if String(routes[i]["a"]) == id or String(routes[i]["b"]) == id:
			out.append(i)
	return out


## Removes the place and every route touching it; returns the number of routes dropped.
func delete_place(id: String) -> int:
	var i := place_index(id)
	if i < 0:
		return 0
	places.remove_at(i)
	var before := routes.size()
	routes = routes.filter(func(r): return String(r["a"]) != id and String(r["b"]) != id)
	return before - routes.size()


## Change a place id (routes follow). Returns "" or why not.
func rename_place(old_id: String, new_id: String) -> String:
	if old_id == new_id:
		return ""
	if not valid_id(new_id):
		return "id 는 영문 소문자·숫자·_ (snake_case) 만: '%s'" % new_id
	if place_index(new_id) >= 0:
		return "이미 있는 id: " + new_id
	var p := place(old_id)
	if p.is_empty():
		return "없는 지명: " + old_id
	p["id"] = new_id
	for r in routes:
		if String(r["a"]) == old_id:
			r["a"] = new_id
		if String(r["b"]) == old_id:
			r["b"] = new_id
	return ""


## How many references other files (campaigns) hold to a place id — renaming/deleting leaves them dangling.
static func campaign_refs(id: String, campaign_dir := "res://data/campaign/") -> int:
	var n := 0
	for f in DirAccess.get_files_at(campaign_dir):
		if f.ends_with(".json"):
			n += FileAccess.get_file_as_string(campaign_dir + f).count("\"%s\"" % id)
	return n


# ------------------------------------------------------------------ routes

func route_index(a: String, b: String) -> int:
	for i in routes.size():
		var r: Dictionary = routes[i]
		if (String(r["a"]) == a and String(r["b"]) == b) or (String(r["a"]) == b and String(r["b"]) == a):
			return i
	return -1


func add_route(a: String, b: String, kind := "road") -> String:
	if a == b:
		return "같은 지명끼리는 이을 수 없습니다"
	if place_index(a) < 0 or place_index(b) < 0:
		return "없는 지명: %s" % (a if place_index(a) < 0 else b)
	if route_index(a, b) >= 0:
		return "이미 이어진 길입니다: %s — %s" % [a, b]
	if not ROUTE_KINDS.has(kind):
		return "모르는 길 종류: " + kind
	routes.append({"a": a, "b": b, "kind": kind})
	return ""


func delete_route(i: int) -> void:
	if i >= 0 and i < routes.size():
		routes.remove_at(i)


# ------------------------------------------------------------------ provinces

func move_vertex(pi: int, vi: int, lon: float, lat: float) -> void:
	provinces()[pi]["pts"][vi] = [r2(lon), r2(lat)]


## Insert after vertex vi (on edge vi → vi+1).
func insert_vertex(pi: int, vi: int, lon: float, lat: float) -> void:
	(provinces()[pi]["pts"] as Array).insert(vi + 1, [r2(lon), r2(lat)])


func delete_vertex(pi: int, vi: int) -> String:
	var pts: Array = provinces()[pi]["pts"]
	if pts.size() <= 3:
		return "다각형은 꼭짓점이 3개 이상이어야 합니다"
	pts.remove_at(vi)
	return ""


func set_label(pi: int, lon: float, lat: float) -> void:
	provinces()[pi]["label"] = [r2(lon), r2(lat)]


# ------------------------------------------------------------------ factions

func add_faction() -> String:
	var n := 1
	while factions.has("faction_%d" % n):
		n += 1
	var id := "faction_%d" % n
	factions[id] = {"name": "새 세력", "hanja": "", "color": [128, 128, 128], "leader": ""}
	return id


func rename_faction(old_id: String, new_id: String) -> String:
	if old_id == new_id:
		return ""
	if not valid_id(new_id):
		return "id 는 영문 소문자·숫자·_ (snake_case) 만: '%s'" % new_id
	if factions.has(new_id):
		return "이미 있는 세력 id: " + new_id
	if not factions.has(old_id):
		return "없는 세력: " + old_id
	# keep order: rebuild the dictionary
	var out := {}
	for k in factions:
		out[new_id if k == old_id else k] = factions[k]
	factions = out
	return ""


func faction_color(id: String) -> Color:
	var c: Array = (factions.get(id, {}) as Dictionary).get("color", [100, 100, 100])
	return Color8(int(c[0]), int(c[1]), int(c[2]))


# ------------------------------------------------------------------ validation

func validate() -> Array[String]:
	var errs: Array[String] = []
	var ids := {}
	var provs := province_ids()
	for p in places:
		var id := String(p.get("id", ""))
		if not valid_id(id):
			errs.append("지명 id 형식 오류: '%s'" % id)
		if ids.has(id):
			errs.append("지명 id 중복: " + id)
		ids[id] = true
		if String(p.get("name", "")).strip_edges() == "":
			errs.append("지명 이름이 비었음: " + id)
		if not KINDS.has(String(p.get("kind", ""))):
			errs.append("지명 종류 오류: %s (%s)" % [id, p.get("kind", "")])
		var pr := String(p.get("province", ""))
		if pr != "foreign" and not provs.has(pr):
			errs.append("없는 주: %s → %s" % [id, pr])
		for m in p.get("battle_maps", []):
			if not map_names.has(String(m)):
				errs.append("없는 전투맵: %s → %s" % [id, m])
	var pairs := {}
	for r in routes:
		var a := String(r.get("a", ""))
		var b := String(r.get("b", ""))
		if not ids.has(a) or not ids.has(b):
			errs.append("길이 없는 지명을 가리킴: %s — %s" % [a, b])
		if a == b:
			errs.append("제자리 길: " + a)
		var key := "%s|%s" % ([a, b] if a < b else [b, a])
		if pairs.has(key):
			errs.append("길 중복: %s — %s" % [a, b])
		pairs[key] = true
		if not ROUTE_KINDS.has(String(r.get("kind", ""))):
			errs.append("길 종류 오류: %s — %s (%s)" % [a, b, r.get("kind", "")])
	var pids := {}
	for p in provinces():
		if pids.has(p["id"]):
			errs.append("주 id 중복: %s" % p["id"])
		pids[p["id"]] = true
		if (p.get("pts", []) as Array).size() < 3:
			errs.append("주 경계 꼭짓점 부족: %s" % p["id"])
	for k in factions:
		if not valid_id(String(k)):
			errs.append("세력 id 형식 오류: '%s'" % k)
		var c: Variant = (factions[k] as Dictionary).get("color", [])
		if not (c is Array and (c as Array).size() == 3):
			errs.append("세력 색 오류: %s" % k)
		else:
			for x in c:
				if float(x) < 0 or float(x) > 255:
					errs.append("세력 색 범위 오류: %s" % k)
					break
		if String((factions[k] as Dictionary).get("name", "")).strip_edges() == "":
			errs.append("세력 이름이 비었음: %s" % k)
	return errs
