class_name MapModel
extends RefCounted
## 전투 맵 편집기의 데이터 모델 (UI 없음 — 테스트에서 그대로 쓴다).
## data = 맵 json 전체 Dictionary. 편집은 그 안을 직접 바꾸므로 모르는 키도 그대로 남는다.
## 지형: field.legend {글자: [지형, 높이]} + field.rows (글자 문자열 한 줄 = 한 행). 같은 지형이라도 높이가
## 다르면 다른 글자다. 칠할 때 (지형, 높이) 쌍에 맞는 글자를 찾고, 없으면 새 글자를 범례에 더한다.

const MAP_DIR := "res://data/maps/"
const TERRAIN_PATH := "res://data/terrain_types.json"
const KINDS_PATH := "res://data/structure_kinds.json"
const TROOP_PATH := "res://data/troop_types.json"
const BACKDROP_DIR := "res://data/backdrops/"
const TOOLS_DIR := "res://tools/"
## 새 범례 글자 후보 (JSON에서 이스케이프가 필요 없는 글자만)
const LEGEND_POOL := "gGhHMmFfwWrReEcCsSdDpPkKtTlLaAbBnNoOqQuUvVxXyYzZiIjJ0123456789!#$%&*+-./:;<=>?@^_|~(),[]{}`'"
const SIDES := ["player", "enemy"]
const WIN_TYPES := ["boss", "rout", "defeat", "reach", "survive"]
const LOSE_TYPES := ["dead", "enemy_reach"]
const COND_NAME := {"boss": "두목 격파", "rout": "적 전멸", "defeat": "지정 장수 격파", "reach": "지점 도달",
	"survive": "N턴 버티기", "dead": "지정 장수 사망", "enemy_reach": "적이 지점 도달"}
const WEATHERS := ["clear", "rain", "snow", "fog", "night", "typhoon", "sandstorm", "heat"]
const PHASES := ["dawn", "day", "dusk", "night"]
const EDGES := ["N", "E", "S", "W"]
const STYLES := ["xiliang", "shu", "jingzhou", "jiangdong"]
const HEIGHT_EPS := 0.001

static var terrain_types: Dictionary = {}
static var structure_kinds: Dictionary = {}
static var troop_types: Dictionary = {}

var data: Dictionary = {}


static func load_catalogs(force := false) -> void:
	if terrain_types.is_empty() or force:
		terrain_types = _strip(EdCommon.read_json(TERRAIN_PATH))
		structure_kinds = _strip(EdCommon.read_json(KINDS_PATH))
		troop_types = _strip(EdCommon.read_json(TROOP_PATH))


static func _strip(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			if not String(k).begins_with("_"):
				out[k] = v[k]
	return out


func _init() -> void:
	load_catalogs()


# ------------------------------------------------------------------ files

static func list_maps() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(MAP_DIR):
		if f.ends_with(".json"):
			out.append(f.get_basename())
	out.sort()
	return out


static func list_backdrops() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(BACKDROP_DIR):
		if f.ends_with(".json"):
			out.append(f.get_basename())
	out.sort()
	return out


static func map_path(name: String) -> String:
	return MAP_DIR + name + ".json"


## "" = 쓸 수 있는 파일 이름 (영문 소문자·숫자·밑줄, 1~48자)
static func check_file_name(n: String) -> String:
	if n.is_empty():
		return "파일 이름이 비었다"
	if n.length() > 48:
		return "파일 이름이 너무 길다 (48자 이하)"
	var re := RegEx.create_from_string("^[a-z0-9_]+$")
	if re.search(n) == null:
		return "파일 이름은 영문 소문자·숫자·밑줄(_)만 쓸 수 있다"
	return ""


## tools/*.py 중 이 맵 json을 만들어 내는 생성기 (없으면 ""). 생성기를 다시 돌리면 편집이 덮어써진다.
static func generator_for(name: String) -> String:
	if not DirAccess.dir_exists_absolute(TOOLS_DIR):
		return ""
	var needle := name + ".json"
	for f in DirAccess.get_files_at(TOOLS_DIR):
		if f.ends_with(".py"):
			var txt := FileAccess.get_file_as_string(TOOLS_DIR + f)
			if txt.contains("\"" + needle + "\"") or txt.contains("'" + needle + "'") or txt.contains("/" + needle):
				return "tools/" + f
	return ""


## JSON에서 읽은 수는 모두 float다. 정수인 값은 int로 되돌려(셀 좌표 등) 저장 때 "14.0"이 되지 않게 한다.
static func normalize(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floorf(f) and absf(f) < 1e15:
				return int(f)
			return f
		TYPE_DICTIONARY:
			var d: Dictionary = v
			for k in d.keys():
				d[k] = normalize(d[k])
			return d
		TYPE_ARRAY:
			var a: Array = v
			for i in a.size():
				a[i] = normalize(a[i])
			return a
	return v


## "" = 성공
func load_file(path: String) -> String:
	var v: Variant = EdCommon.read_json(path)
	if not v is Dictionary:
		return "맵 파일을 읽지 못했다: %s" % path
	data = normalize(v)
	return ""


static func create(cols: int, rows: int, terrain := "grass", map_title := "새 전투") -> MapModel:
	var m := MapModel.new()
	var row := "g".repeat(cols)
	var rws: Array = []
	for r in rows:
		rws.append(row)
	m.data = {
		"_doc": "",
		"name": map_title,
		"cols": cols,
		"rows": rows,
		"tile_size": 1,
		"origin": [0, 0, 0],
		"backdrop": "",
		"objective": "",
		"rules": {},
		"camera": {"focus": [cols / 2, rows / 2], "zoom": 24},
		"field": {"legend": {"g": [terrain, 0]}, "rows": rws},
		"structures": [],
		"units": [],
	}
	return m


func to_text() -> String:
	return JSON.stringify(data, " ", false)


## mark_edited: 생성기로 만든 맵이면 "_edited": true를 남긴다. "" = 성공.
func save_file(path: String, mark_edited := false) -> String:
	if mark_edited:
		data["_edited"] = true
	return EdCommon.write_json(path, data)


# ------------------------------------------------------------------ grid

func cols() -> int:
	return int(data.get("cols", 0))


func rows() -> int:
	return int(data.get("rows", 0))


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols() and c.y < rows()


func field() -> Dictionary:
	if not data.get("field") is Dictionary:
		data["field"] = {"legend": {}, "rows": []}
	return data["field"]


func legend() -> Dictionary:
	var f := field()
	if not f.get("legend") is Dictionary:
		f["legend"] = {}
	return f["legend"]


func grid_rows() -> Array:
	var f := field()
	if not f.get("rows") is Array:
		f["rows"] = []
	return f["rows"]


func cell_char(c: Vector2i) -> String:
	var rs := grid_rows()
	if c.y < 0 or c.y >= rs.size():
		return ""
	var s := String(rs[c.y])
	return s[c.x] if c.x >= 0 and c.x < s.length() else ""


## [지형, 높이] (범례에 없으면 ["", 0])
func cell_terrain(c: Vector2i) -> Array:
	var lg: Variant = legend().get(cell_char(c))
	if lg is Array and lg.size() >= 2:
		return [String(lg[0]), float(lg[1])]
	return ["", 0.0]


func set_cell_char(c: Vector2i, ch: String) -> bool:
	if not in_bounds(c) or ch.length() != 1:
		return false
	var rs := grid_rows()
	var s := String(rs[c.y])
	if c.x >= s.length() or s[c.x] == ch:
		return false
	rs[c.y] = s.substr(0, c.x) + ch + s.substr(c.x + 1)
	return true


static func round_h(h: float) -> float:
	return snappedf(h, 0.01)


## 범례에서 (지형, 높이)에 맞는 글자. 없으면 새 글자를 더한다 ("" = 글자가 다 떨어짐).
func char_for(terrain: String, h: float) -> String:
	h = round_h(h)
	var lg := legend()
	for k in lg:
		var e: Variant = lg[k]
		if e is Array and e.size() >= 2 and String(e[0]) == terrain and absf(float(e[1]) - h) < HEIGHT_EPS:
			return String(k)
	for i in LEGEND_POOL.length():
		var ch := LEGEND_POOL[i]
		if not lg.has(ch):
			lg[ch] = [terrain, normalize(h)]
			return ch
	return ""


## 정사각 붓 (size 1/3/5…, 가운데 c)
func brush_cells(c: Vector2i, size: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := size / 2
	for dy in range(-r, size - r):
		for dx in range(-r, size - r):
			var p := c + Vector2i(dx, dy)
			if in_bounds(p):
				out.append(p)
	return out


func paint(c: Vector2i, terrain: String, h: float, size := 1) -> bool:
	var ch := char_for(terrain, h)
	if ch == "":
		return false
	var changed := false
	for p in brush_cells(c, size):
		changed = set_cell_char(p, ch) or changed
	return changed


func fill_rect(a: Vector2i, b: Vector2i, terrain: String, h: float) -> bool:
	var ch := char_for(terrain, h)
	if ch == "":
		return false
	var changed := false
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			changed = set_cell_char(Vector2i(x, y), ch) or changed
	return changed


## 높이 올리기/내리기: 같은 지형, 높이 + delta
func raise(c: Vector2i, delta: float, size := 1) -> bool:
	var changed := false
	for p in brush_cells(c, size):
		var t := cell_terrain(p)
		if String(t[0]) == "":
			continue
		var ch := char_for(String(t[0]), clampf(float(t[1]) + delta, -1.0, 5.0))
		if ch != "":
			changed = set_cell_char(p, ch) or changed
	return changed


## 어디에도 쓰이지 않는 범례 글자 (정리용)
func unused_legend() -> Array:
	var used := {}
	for s in grid_rows():
		for i in String(s).length():
			used[String(s)[i]] = true
	var out := []
	for k in legend():
		if not used.has(k):
			out.append(k)
	return out


func has_heights() -> bool:
	for k in legend():
		var e: Variant = legend()[k]
		if e is Array and e.size() >= 2 and absf(float(e[1])) > HEIGHT_EPS:
			return true
	return false


## 지형 + 구조물을 합친 통행 가능 여부 (BattleGrid.load_map과 같은 규칙)
func passable(c: Vector2i) -> bool:
	if not in_bounds(c):
		return false
	var t := cell_terrain(c)
	var tt: Dictionary = terrain_types.get(t[0], {})
	var ok := bool(tt.get("pass", true))
	for i in structures_at(c):
		var k := kind_of(structures()[i])
		if k.get("blocks", false):
			ok = false
		if k.get("bridge", false) or k.get("passage", false):
			ok = true
	return ok


# ------------------------------------------------------------------ structures

func structures() -> Array:
	if not data.get("structures") is Array:
		data["structures"] = []
	return data["structures"]


func kind_of(s: Dictionary) -> Dictionary:
	return structure_kinds.get(String(s.get("kind", "")), {})


static func cell_of(v: Variant) -> Vector2i:
	if v is Array and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-1, -1)


func footprint(s: Dictionary) -> Vector2i:
	return BattleGrid.footprint(kind_of(s), s)


func structure_rect(s: Dictionary) -> Rect2i:
	return Rect2i(cell_of(s.get("cell")), footprint(s))


## 이 칸을 덮는 구조물 번호들 (뒤에 놓인 것이 마지막)
func structures_at(c: Vector2i) -> Array[int]:
	var out: Array[int] = []
	var ss := structures()
	for i in ss.size():
		if ss[i] is Dictionary and structure_rect(ss[i]).has_point(c):
			out.append(i)
	return out


func structure_at(c: Vector2i) -> int:
	var a := structures_at(c)
	return a[-1] if not a.is_empty() else -1


func add_structure(kind: String, c: Vector2i, rot := 0, edge := "S") -> int:
	if not structure_kinds.has(kind) or not in_bounds(c):
		return -1
	var s := {"kind": kind, "cell": [c.x, c.y]}
	var k: Dictionary = structure_kinds[kind]
	if k.get("edge", false):
		s["edge"] = edge if edge in EDGES else "S"
	elif rot % 360 != 0:
		s["rot"] = rot % 360
	structures().append(s)
	return structures().size() - 1


func move_structure(i: int, c: Vector2i) -> bool:
	var s: Dictionary = structures()[i]
	if cell_of(s.get("cell")) == c:
		return false
	s["cell"] = [c.x, c.y]
	return true


## edge 종류는 N→E→S→W, 그 밖에는 90도씩
func rotate_structure(i: int) -> void:
	var s: Dictionary = structures()[i]
	if kind_of(s).get("edge", false):
		var e := EDGES.find(String(s.get("edge", "S")))
		s["edge"] = EDGES[(e + 1) % 4]
	else:
		var r := (int(round(float(s.get("rot", 0)))) + 90) % 360
		if r == 0:
			s.erase("rot")
		else:
			s["rot"] = r


func delete_structure(i: int) -> void:
	structures().remove_at(i)


# ------------------------------------------------------------------ units

func units() -> Array:
	if not data.get("units") is Array:
		data["units"] = []
	return data["units"]


func unit_index(id: String) -> int:
	var us := units()
	for i in us.size():
		if us[i] is Dictionary and String(us[i].get("id", "")) == id:
			return i
	return -1


## 이 칸의 유닛 (숨은 유닛보다 보이는 유닛 먼저; 없으면 -1)
func unit_at(c: Vector2i) -> int:
	var us := units()
	var hidden := -1
	for i in range(us.size() - 1, -1, -1):
		if us[i] is Dictionary and cell_of(us[i].get("tile")) == c:
			if not us[i].get("hidden", false):
				return i
			if hidden < 0:
				hidden = i
	return hidden


func new_unit_id(side: String) -> String:
	var prefix := "p" if side == "player" else "e"
	var n := 1
	while unit_index("%s%d" % [prefix, n]) >= 0:
		n += 1
	return "%s%d" % [prefix, n]


func add_unit(c: Vector2i, side: String, troop := "") -> int:
	if not in_bounds(c):
		return -1
	var u := {"id": new_unit_id(side), "name": "아군" if side == "player" else "적병", "side": side,
		"glb": "", "tile": [c.x, c.y], "yaw": 3.1416 if side == "player" else 0,
		"move": 4 if side == "player" else 3, "hp": 100, "atk": 25}
	if troop != "":
		u["troop"] = troop
	if side == "enemy" and troop == "":
		u["glb"] = "unit_yellowturban.glb"
	units().append(u)
	return units().size() - 1


func move_unit(i: int, c: Vector2i) -> bool:
	var u: Dictionary = units()[i]
	if cell_of(u.get("tile")) == c:
		return false
	u["tile"] = [c.x, c.y]
	return true


func delete_unit(i: int) -> void:
	var id := String(units()[i].get("id", "")) if units()[i] is Dictionary else ""
	units().remove_at(i)
	if id != "" and unit_index(id) < 0:
		set_unit_group(id, -1)


## id를 바꾸고 규칙(win/lose ids, commander)의 참조도 함께 바꾼다. "" = 성공
func rename_unit(i: int, new_id: String) -> String:
	new_id = new_id.strip_edges()
	var u: Dictionary = units()[i]
	var old := String(u.get("id", ""))
	if new_id == old:
		return ""
	if new_id == "":
		return "id가 비었다"
	if unit_index(new_id) >= 0:
		return "id '%s'가 이미 있다" % new_id
	u["id"] = new_id
	var R := rules()
	for key in ["win", "lose"]:
		if R.get(key) is Array:
			for cond in R[key]:
				if cond is Dictionary and cond.get("ids") is Array:
					var ids: Array = cond["ids"]
					for j in ids.size():
						if String(ids[j]) == old:
							ids[j] = new_id
	if String(R.get("commander", "")) == old:
		R["commander"] = new_id
	# 적군 AI: 그룹의 유닛·표적, 호위 대상
	if R.get("ai") is Dictionary:
		for g in ai_groups():
			if g.get("units") is Array:
				var us2: Array = g["units"]
				for j in us2.size():
					if String(us2[j]) == old:
						us2[j] = new_id
			for k in ["target", "waypoint"]:
				if g.get(k) is String and String(g[k]) == old:
					g[k] = new_id
	for u2 in units():
		if u2 is Dictionary and u2.get("ai") is Dictionary and String(u2["ai"].get("of", "")) == old:
			u2["ai"]["of"] = new_id
	return ""


# ------------------------------------------------------------------ enemy AI (rules.ai, scripts/enemy_ai.gd)

const AI_ORDERS := ["army", "advance", "guard", "ambush", "flank", "reinforce", "pursue", "hold", "retreat", "siege", "delay", "block"]
const AI_STANCES := ["attack", "defend", "hold_line", "delay", "retreat"]
const AI_ROLES := ["", "leader", "skirmisher", "bodyguard", "sniper", "healer", "support"]
const AI_TRIGGERS := ["", "turn", "player_in_rect", "player_near", "group_hp_below", "army_hp_below", "unit_dead", "attacked", "gate_broken", "wind"]
const AI_TRIGGER_NAME := {"": "(없음)", "turn": "N턴부터", "player_in_rect": "아군이 영역에", "player_near": "아군이 N칸 안에",
	"group_hp_below": "그룹 HP 비율 아래", "army_hp_below": "군단 HP 비율 아래", "unit_dead": "장수 전사", "attacked": "공격받음",
	"gate_broken": "성문 파괴", "wind": "동남풍이 분다"}


func ai() -> Dictionary:
	var R := rules()
	if not R.get("ai") is Dictionary:
		R["ai"] = {}
	return R["ai"]


func ai_groups() -> Array:
	var A := ai()
	if not A.get("groups") is Array:
		A["groups"] = []
	return A["groups"]


## 빈 그룹을 하나 더한다 (id는 겹치지 않게). 새 그룹의 번호
func add_ai_group(order := "army") -> int:
	var gs := ai_groups()
	var n := gs.size() + 1
	var used := {}
	for g in gs:
		if g is Dictionary:
			used[String(g.get("id", ""))] = true
	while used.has("g%d" % n):
		n += 1
	gs.append({"id": "g%d" % n, "name": "", "units": [], "order": order})
	return gs.size() - 1


func delete_ai_group(i: int) -> void:
	ai_groups().remove_at(i)
	if ai_groups().is_empty():
		ai().erase("groups")
	if ai().is_empty():
		rules().erase("ai")


## 그 유닛이 든 그룹 번호 (-1 = 없음)
func group_of_unit(id: String) -> int:
	if not rules().get("ai") is Dictionary or not ai().get("groups") is Array:
		return -1
	var gs: Array = ai()["groups"]
	for i in gs.size():
		if gs[i] is Dictionary and gs[i].get("units") is Array and gs[i]["units"].has(id):
			return i
	return -1


## 유닛을 그룹 gi로 옮긴다 (-1 = 어느 그룹에도 넣지 않음 → 전투에서 근처 부대와 자동으로 묶인다)
func set_unit_group(id: String, gi: int) -> void:
	if not rules().get("ai") is Dictionary or not ai().get("groups") is Array:
		if gi < 0:
			return
	var gs := ai_groups()
	for g in gs:
		if g is Dictionary and g.get("units") is Array:
			g["units"].erase(id)
	if gi >= 0 and gi < gs.size():
		if not gs[gi].get("units") is Array:
			gs[gi]["units"] = []
		gs[gi]["units"].append(id)


## 캔버스에 그릴 AI 영역: [{gi, key: target|waypoint|trigger, rect: Rect2i}]
func ai_rects() -> Array:
	var out := []
	if not rules().get("ai") is Dictionary or not ai().get("groups") is Array:
		return out
	var gs: Array = ai()["groups"]
	for i in gs.size():
		var g: Variant = gs[i]
		if not g is Dictionary:
			continue
		for k in ["target", "waypoint"]:
			var r := _ai_area(g.get(k))
			if r.size.x > 0:
				out.append({"gi": i, "key": k, "rect": r})
		if g.get("trigger") is Dictionary and g["trigger"].get("player_in_rect") is Array:
			var r2 := _ai_area(g["trigger"]["player_in_rect"])
			if r2.size.x > 0:
				out.append({"gi": i, "key": "trigger", "rect": r2})
	return out


static func _ai_area(v: Variant) -> Rect2i:
	if v is Array and v.size() == 4:
		return rect_of(v)
	if v is Array and v.size() == 2:
		return Rect2i(int(v[0]), int(v[1]), 1, 1)
	return Rect2i()


## 그룹의 첫 발동 조건 [종류, 값]
static func ai_trigger(g: Dictionary) -> Array:
	var t: Variant = g.get("trigger")
	if t is Dictionary and not t.is_empty():
		var k := String(t.keys()[0])
		return [k, t[k]]
	return ["", null]


func _validate_ai(out: Array, ids: Dictionary, none: Vector2i) -> void:
	var Rl := rules()
	if not Rl.has("ai"):
		return
	if not Rl["ai"] is Dictionary:
		out.append(_issue(true, "rules.ai는 사전이어야 한다", none))
		return
	var A: Dictionary = Rl["ai"]
	if A.get("army") is Dictionary and A["army"].has("stance") and not String(A["army"]["stance"]) in AI_STANCES:
		out.append(_issue(true, "AI 군단: 모르는 태세 '%s'" % A["army"]["stance"], none))
	if not A.has("groups"):
		return
	if not A["groups"] is Array:
		out.append(_issue(true, "rules.ai.groups는 목록이어야 한다", none))
		return
	var gids := {}
	var seen := {}
	for g in A["groups"]:
		if g is Dictionary:
			gids[String(g.get("id", ""))] = true
	for j in A["groups"].size():
		var g: Variant = A["groups"][j]
		if not g is Dictionary:
			out.append(_issue(true, "AI 그룹 %d 형식이 잘못됐다" % (j + 1), none))
			continue
		var tag := "AI 그룹 %s" % g.get("id", j + 1)
		if String(g.get("order", "army")) not in AI_ORDERS:
			out.append(_issue(true, "%s: 모르는 명령 '%s'" % [tag, g.get("order")], none))
		for id in (g.get("units", []) if g.get("units") is Array else []):
			var u_i := unit_index(String(id))
			if u_i < 0:
				out.append(_issue(true, "%s: 없는 유닛 id '%s'" % [tag, id], none))
			elif String(units()[u_i].get("side", "")) != "enemy":
				out.append(_issue(false, "%s: '%s'는 적군이 아니다" % [tag, id], cell_of(units()[u_i].get("tile"))))
			if seen.has(String(id)):
				out.append(_issue(false, "%s: '%s'가 여러 그룹에 있다" % [tag, id], none))
			seen[String(id)] = true
		var t: Variant = g.get("target")
		if t is String and not ids.has(t) and not gids.has(t):
			out.append(_issue(false, "%s: 표적 '%s'(유닛·그룹 id)가 없다" % [tag, t], none))
		for k in ["target", "waypoint"]:
			var r := _ai_area(g.get(k))
			if r.size.x > 0 and not Rect2i(0, 0, cols(), rows()).encloses(r):
				out.append(_issue(true, "%s: %s 영역이 맵 밖" % [tag, k], r.position))


# ------------------------------------------------------------------ rules

func rules() -> Dictionary:
	if not data.get("rules") is Dictionary:
		data["rules"] = {}
	return data["rules"]


func conditions(key: String) -> Array:
	var R := rules()
	if not R.get(key) is Array:
		R[key] = []
	return R[key]


## 기본값이 맞도록 조건의 키를 정리한다 (type 바꿀 때)
func set_condition_type(cond: Dictionary, t: String) -> void:
	cond["type"] = t
	var need_ids := t in ["defeat", "reach", "dead"]
	var need_rect := t in ["reach", "enemy_reach"]
	if need_ids and not cond.get("ids") is Array:
		cond["ids"] = []
	if not need_ids:
		cond.erase("ids")
	if need_rect and not cond.get("rect") is Array:
		var cx := cols() / 2
		var cy := rows() / 2
		cond["rect"] = [maxi(cx - 2, 0), maxi(cy - 2, 0), mini(cx + 2, cols() - 1), mini(cy + 2, rows() - 1)]
	if not need_rect:
		cond.erase("rect")
	if t == "survive":
		if not cond.has("turns"):
			cond["turns"] = 8
	else:
		cond.erase("turns")


## 규칙의 사각 영역들: [{key: "win"/"lose", index, rect: Rect2i}]
func rect_conditions() -> Array:
	var out := []
	var R := rules()
	for key in ["win", "lose"]:
		if R.get(key) is Array:
			var a: Array = R[key]
			for i in a.size():
				if a[i] is Dictionary and a[i].get("rect") is Array and a[i]["rect"].size() == 4:
					out.append({"key": key, "index": i, "rect": rect_of(a[i]["rect"])})
	return out


static func rect_of(r: Array) -> Rect2i:
	var c0 := mini(int(r[0]), int(r[2]))
	var r0 := mini(int(r[1]), int(r[3]))
	return Rect2i(c0, r0, absi(int(r[2]) - int(r[0])) + 1, absi(int(r[3]) - int(r[1])) + 1)


static func rect_to_array(r: Rect2i) -> Array:
	return [r.position.x, r.position.y, r.end.x - 1, r.end.y - 1]


# ------------------------------------------------------------------ validation

## [{err: bool, msg: String, cell: Vector2i (-1,-1 = 없음)}]
## Naval troops with the swim ability stand on river/sea cells (TroopRules.move_cost swim rule): not an error there.
func _swims(u: Dictionary, c: Vector2i) -> bool:
	if structure_at(c) >= 0:
		return false
	var sw: Dictionary = TroopRules.troop(String(u.get("troop", ""))).get("abilities", {}).get("swim", {})
	return sw.get("costs", {}).has(cell_terrain(c)[0])


func validate() -> Array:
	var out := []
	var none := Vector2i(-1, -1)
	var C := cols()
	var R := rows()
	if C <= 0 or R <= 0:
		out.append(_issue(true, "cols/rows가 올바르지 않다", none))
		return out
	if String(data.get("name", "")).strip_edges() == "":
		out.append(_issue(false, "맵 이름(name)이 비었다", none))
	# terrain
	var lg := legend()
	for k in lg:
		var e: Variant = lg[k]
		if not (e is Array and e.size() >= 2):
			out.append(_issue(true, "범례 '%s' 형식이 잘못됐다" % k, none))
		elif not terrain_types.has(String(e[0])):
			out.append(_issue(true, "범례 '%s': 없는 지형 '%s'" % [k, e[0]], none))
	var rs := grid_rows()
	if rs.size() != R:
		out.append(_issue(true, "지형 행 수 %d ≠ rows %d" % [rs.size(), R], none))
	var bad_chars := 0
	for y in mini(rs.size(), R):
		var s := String(rs[y])
		if s.length() != C:
			out.append(_issue(true, "%d행 길이 %d ≠ cols %d" % [y, s.length(), C], Vector2i(0, y)))
		for x in s.length():
			if not lg.has(s[x]):
				bad_chars += 1
				if bad_chars <= 5:
					out.append(_issue(true, "범례에 없는 글자 '%s'" % s[x], Vector2i(x, y)))
	# backdrop
	var bd := String(data.get("backdrop", ""))
	if bd != "" and not FileAccess.file_exists(BACKDROP_DIR + bd + ".json"):
		out.append(_issue(true, "배경 '%s' 파일이 없다" % bd, none))
	# structures
	var ss := structures()
	for i in ss.size():
		var s: Variant = ss[i]
		if not s is Dictionary:
			out.append(_issue(true, "구조물 #%d 형식이 잘못됐다" % i, none))
			continue
		var kn := String(s.get("kind", ""))
		var c := cell_of(s.get("cell"))
		if not structure_kinds.has(kn):
			out.append(_issue(true, "구조물 #%d: 없는 종류 '%s'" % [i, kn], c))
			continue
		var rect := structure_rect(s)
		if not Rect2i(0, 0, C, R).encloses(rect):
			out.append(_issue(true, "구조물 #%d %s: 맵 밖으로 나간다" % [i, structure_kinds[kn]["name"]], c))
		if structure_kinds[kn].get("edge", false) and not String(s.get("edge", "")) in EDGES:
			out.append(_issue(true, "구조물 #%d %s: edge(N/E/S/W)가 없다" % [i, structure_kinds[kn]["name"]], c))
		if structure_kinds[kn].get("oneway", false) and not String(s.get("exit", "S")) in EDGES:
			out.append(_issue(true, "구조물 #%d: exit가 잘못됐다" % i, c))
	# units
	var ids := {}
	var at := {}
	var us := units()
	for i in us.size():
		var u: Variant = us[i]
		if not u is Dictionary:
			out.append(_issue(true, "유닛 #%d 형식이 잘못됐다" % i, none))
			continue
		var id := String(u.get("id", ""))
		var c := cell_of(u.get("tile"))
		var who := "%s(%s)" % [u.get("name", "?"), id]
		if id == "":
			out.append(_issue(true, "유닛 #%d: id가 비었다" % i, c))
		elif ids.has(id):
			out.append(_issue(true, "유닛 id '%s'가 겹친다" % id, c))
		ids[id] = true
		if not String(u.get("side", "")) in SIDES:
			out.append(_issue(true, "%s: side는 player/enemy" % who, c))
		for key in ["move", "hp", "atk"]:
			if not (u.get(key) is int or u.get(key) is float):
				out.append(_issue(true, "%s: %s 값이 없다" % [who, key], c))
		if u.has("range") and not (u["range"] is int or u["range"] is float):
			out.append(_issue(true, "%s: range가 수가 아니다" % who, c))
		if u.has("troop") and not troop_types.has(String(u["troop"])):
			out.append(_issue(true, "%s: 없는 병종 '%s'" % [who, u["troop"]], c))
		if u.has("level") and not int(u["level"]) in [1, 2, 3]:
			out.append(_issue(true, "%s: level은 1~3" % who, c))
		if not in_bounds(c):
			out.append(_issue(true, "%s: 맵 밖에 있다" % who, c))
			continue
		var hidden := bool(u.get("hidden", false))
		# 숨은 유닛(복병)은 나중에 나타나므로 같은 칸이어도 경고만
		var bucket: Dictionary = at.get_or_add(c, {"shown": "", "hidden": ""})
		var slot := "hidden" if hidden else "shown"
		if String(bucket["shown"]) != "":
			out.append(_issue(not hidden, "%s: %s와 같은 칸" % [who, bucket["shown"]], c))
		elif String(bucket["hidden"]) != "":
			out.append(_issue(false, "%s: 복병 %s와 같은 칸" % [who, bucket["hidden"]], c))
		if String(bucket[slot]) == "":
			bucket[slot] = who
		if not passable(c) and not _swims(u, c):
			var sidx := structure_at(c)
			var what := String(kind_of(ss[sidx]).get("name", "")) if sidx >= 0 and kind_of(ss[sidx]).get("blocks", false) else String(terrain_types.get(cell_terrain(c)[0], {}).get("name", "지형"))
			out.append(_issue(true, "%s: 지나갈 수 없는 칸(%s) 위에 있다" % [who, what], c))
	# rules
	var Rl := rules()
	for key in ["win", "lose"]:
		if not Rl.has(key):
			continue
		if not Rl[key] is Array:
			out.append(_issue(true, "rules.%s는 목록이어야 한다" % key, none))
			continue
		var types: Array = WIN_TYPES if key == "win" else LOSE_TYPES
		var tag := "승리" if key == "win" else "패배"
		var a: Array = Rl[key]
		for j in a.size():
			var cond: Variant = a[j]
			if not cond is Dictionary:
				out.append(_issue(true, "%s 조건 %d 형식이 잘못됐다" % [tag, j + 1], none))
				continue
			var t := String(cond.get("type", ""))
			if not t in types:
				out.append(_issue(true, "%s 조건 %d: 모르는 종류 '%s'" % [tag, j + 1, t], none))
				continue
			if t in ["defeat", "dead"] and (not cond.get("ids") is Array or cond["ids"].is_empty()):
				out.append(_issue(true, "%s 조건 %d(%s): 장수 id가 없다" % [tag, j + 1, COND_NAME[t]], none))
			if cond.get("ids") is Array:
				for id in cond["ids"]:
					if not ids.has(String(id)):
						out.append(_issue(true, "%s 조건 %d: 없는 유닛 id '%s'" % [tag, j + 1, id], none))
			if t in ["reach", "enemy_reach"]:
				var r: Variant = cond.get("rect")
				if not (r is Array and r.size() == 4):
					out.append(_issue(true, "%s 조건 %d: 영역(rect)이 없다" % [tag, j + 1], none))
				else:
					var rr := rect_of(r)
					if not Rect2i(0, 0, C, R).encloses(rr):
						out.append(_issue(true, "%s 조건 %d: 영역이 맵 밖으로 나간다" % [tag, j + 1], rr.position))
			if t == "survive" and int(cond.get("turns", 0)) <= 0:
				out.append(_issue(true, "%s 조건 %d: 버틸 턴 수가 없다" % [tag, j + 1], none))
	_validate_ai(out, ids, none)
	if not Rl.has("lose") and Rl.has("commander") and not ids.has(String(Rl["commander"])):
		out.append(_issue(true, "commander '%s' 유닛이 없다" % Rl["commander"], none))
	if Rl.has("turn_limit") and int(Rl["turn_limit"]) < 0:
		out.append(_issue(true, "turn_limit은 0 이상", none))
	if Rl.has("weather") and not String(Rl["weather"]) in WEATHERS:
		out.append(_issue(true, "모르는 날씨 '%s'" % Rl["weather"], none))
	if Rl.get("time") is Dictionary and Rl["time"].has("start") and not String(Rl["time"]["start"]) in PHASES:
		out.append(_issue(true, "모르는 시간대 '%s'" % Rl["time"]["start"], none))
	var has_player := false
	var has_enemy := false
	for u in us:
		if u is Dictionary:
			has_player = has_player or u.get("side") == "player"
			has_enemy = has_enemy or u.get("side") == "enemy"
	if not has_player:
		out.append(_issue(false, "아군 유닛이 없다", none))
	if not has_enemy:
		out.append(_issue(false, "적군 유닛이 없다", none))
	return out


static func _issue(err: bool, msg: String, cell: Vector2i) -> Dictionary:
	return {"err": err, "msg": msg, "cell": cell}


static func error_count(issues: Array) -> int:
	var n := 0
	for it in issues:
		if it["err"]:
			n += 1
	return n
