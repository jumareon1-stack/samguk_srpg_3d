class_name WorldCanvas
extends Control
## 월드·시나리오 에디터가 같이 쓰는 2D 지도 캔버스: geo.json(해안·섬·호수·강·산맥·주 경계·지역 이름),
## 지명(종류별 색), 길(종류별 선)을 그린다. 휠 = 확대/축소, 가운데/오른쪽 끌기 = 이동.
## 왼쪽 누름/끌기/놓기와 오른쪽 클릭(끌지 않은)은 신호로 넘긴다 — 도구 동작은 에디터가 정한다.

signal pressed(button: int, mp: Vector2, shift: bool)    # mp = map units
signal dragged(mp: Vector2)
signal released(mp: Vector2)

const INK := Color(0.16, 0.13, 0.1)
const PAPER := Color(0.93, 0.9, 0.82)
const WATER := Color(0.25, 0.4, 0.55)
const KIND_COLORS := {"capital": Color(0.7, 0.12, 0.08), "city": Color(0.18, 0.14, 0.1), "town": Color(0.45, 0.42, 0.38),
	"pass": Color(0.5, 0.32, 0.12), "battlefield": Color(0.78, 0.3, 0.1), "port": Color(0.15, 0.35, 0.65),
	"ford": Color(0.1, 0.5, 0.5)}
const KIND_RADIUS := {"capital": 7.0, "city": 5.5, "town": 3.5, "pass": 5.0, "battlefield": 4.5, "port": 4.5, "ford": 4.0}
const ROUTE_STYLE := {"road": [Color(0.45, 0.3, 0.15), 1.6, 0.0], "mountain": [Color(0.4, 0.25, 0.12), 1.6, 5.0],
	"river": [Color(0.2, 0.42, 0.62), 1.6, 4.0], "sea": [Color(0.3, 0.5, 0.7), 1.2, 2.5]}

var geo: Dictionary = {}
var places: Array = []
var routes: Array = []
var factions: Dictionary = {}
var layers := {"coast": true, "rivers": true, "lakes": true, "ranges": true, "terrain": true, "provinces": true,
	"regions": true, "routes": true, "places": true, "labels": true}
var scale_px := 1.0                  # screen px per map unit
var origin := Vector2.ZERO           # screen position of map (0, 0)
var control_map: Dictionary = {}     # place -> faction (preview colouring)
var sel_place := ""
var sel_route := -1
var sel_province := -1
var edit_vertices := false           # draw the selected province's handles
var pending := ""                    # connect tool: first place picked
var hover_place := ""
var highlight: Dictionary = {}       # place id -> true (search hits)
var overlay: Callable                # func(canvas) drawn last
var _pos: Dictionary = {}            # place id -> map pos
var _pan_btn := 0
var _pan_moved := 0.0
var _left_down := false
var _fitted := false


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(func():
		if not _fitted and size.x > 10:
			fit()
		queue_redraw())


func set_data(g: Dictionary, p: Array, r: Array, f: Dictionary) -> void:
	geo = g
	places = p
	routes = r
	factions = f
	refresh()


func refresh() -> void:
	_pos.clear()
	for p in places:
		_pos[String(p["id"])] = proj(float(p["lon"]), float(p["lat"]))
	queue_redraw()


# ------------------------------------------------------------------ coordinates

func proj(lon: float, lat: float) -> Vector2:
	return MapProj.proj(geo, lon, lat)


func unproj(m: Vector2) -> Vector2:
	return MapProj.unproj(geo, m)


func map_size() -> Vector2:
	return MapProj.size(geo)


func to_screen(m: Vector2) -> Vector2:
	return origin + m * scale_px


func to_map(s: Vector2) -> Vector2:
	return (s - origin) / scale_px


func place_pos(id: String) -> Vector2:
	return _pos.get(id, map_size() * 0.5)


func has_place(id: String) -> bool:
	return _pos.has(id)


func pts_of(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in arr:
		out.append(to_screen(proj(float(q[0]), float(q[1]))))
	return out


func fit() -> void:
	if size.x < 10:
		return
	_fitted = true
	var ms := map_size()
	scale_px = minf(size.x / ms.x, size.y / ms.y) * 0.98
	origin = (size - ms * scale_px) * 0.5
	queue_redraw()


## Centre the view on a map point at a given screen scale (keeps the scale if z <= 0).
func center_on(m: Vector2, z := 0.0) -> void:
	if z > 0.0:
		scale_px = z
	origin = size * 0.5 - m * scale_px
	queue_redraw()


# ------------------------------------------------------------------ hit tests (screen px)

func place_at(s: Vector2, r := 9.0) -> String:
	var best := ""
	var bd := r
	for id in _pos:
		var d := to_screen(_pos[id]).distance_to(s)
		if d <= bd:
			bd = d
			best = id
	return best


func route_screen_pts(r: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array([to_screen(place_pos(String(r["a"])))])
	out.append_array(pts_of(r.get("via", [])))
	out.append(to_screen(place_pos(String(r["b"]))))
	return out


func route_at(s: Vector2, tol := 5.0) -> int:
	var best := -1
	var bd := tol
	for i in routes.size():
		var pts := route_screen_pts(routes[i])
		for k in pts.size() - 1:
			var d := s.distance_to(Geometry2D.get_closest_point_to_segment(s, pts[k], pts[k + 1]))
			if d <= bd:
				bd = d
				best = i
	return best


func province_at(s: Vector2) -> int:
	var provs: Array = geo.get("provinces", [])
	for i in provs.size():
		var poly := pts_of(provs[i]["pts"])
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(s, poly):
			return i
	return -1


func vertex_at(pi: int, s: Vector2, r := 7.0) -> int:
	var pts := pts_of(geo["provinces"][pi]["pts"])
	for i in pts.size():
		if pts[i].distance_to(s) <= r:
			return i
	return -1


## Edge vi → vi+1 (wrapping) nearest to s within tol, or -1.
func edge_at(pi: int, s: Vector2, tol := 6.0) -> int:
	var pts := pts_of(geo["provinces"][pi]["pts"])
	var best := -1
	var bd := tol
	for i in pts.size():
		var d := s.distance_to(Geometry2D.get_closest_point_to_segment(s, pts[i], pts[(i + 1) % pts.size()]))
		if d <= bd:
			bd = d
			best = i
	return best


func label_at(pi: int, s: Vector2, r := 9.0) -> bool:
	var lb: Array = geo["provinces"][pi].get("label", [])
	return lb.size() == 2 and to_screen(proj(float(lb[0]), float(lb[1]))).distance_to(s) <= r


# ------------------------------------------------------------------ input

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f := 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
			var m := to_map(mb.position)
			scale_px = clampf(scale_px * f, 0.2, 40.0)
			origin = mb.position - m * scale_px
			queue_redraw()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_pan_btn = mb.button_index
				_pan_moved = 0.0
			else:
				if mb.button_index == MOUSE_BUTTON_RIGHT and _pan_moved < 4.0:
					pressed.emit(MOUSE_BUTTON_RIGHT, to_map(mb.position), mb.shift_pressed)
				_pan_btn = 0
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			_left_down = mb.pressed
			if mb.pressed:
				pressed.emit(MOUSE_BUTTON_LEFT, to_map(mb.position), mb.shift_pressed)
			else:
				released.emit(to_map(mb.position))
			accept_event()
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _pan_btn != 0:
			_pan_moved += mm.relative.length()
			if _pan_moved >= 4.0:
				origin += mm.relative
				queue_redraw()
			return
		if _left_down:
			dragged.emit(to_map(mm.position))
			return
		var h := place_at(mm.position)
		if h != hover_place:
			hover_place = h
			tooltip_text = _tip(h)
			queue_redraw()


func _tip(id: String) -> String:
	if id == "":
		return ""
	for p in places:
		if String(p["id"]) == id:
			return "%s %s (%s)\n%s" % [p.get("name", ""), p.get("hanja", ""), id, p.get("note", "")]
	return id


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.84, 0.86))
	var ms := map_size()
	draw_rect(Rect2(origin, ms * scale_px), Color(0.86, 0.88, 0.88))
	if geo.is_empty():
		return
	var z := scale_px
	if layers["terrain"]:
		for h in geo.get("highlands", []):
			_poly_outline(pts_of(h["pts"]), Color(0.55, 0.45, 0.3, 0.5), 1.0, 3.0)
		for d in geo.get("deserts", []):
			_poly_outline(pts_of(d["pts"]), Color(0.75, 0.6, 0.3, 0.7), 1.0, 2.0)
	if layers["coast"]:
		var coast := pts_of(geo.get("coast", []))
		if coast.size() >= 2:
			draw_polyline(coast, WATER, 1.8, true)
		for isl in geo.get("islands", []):
			var ip := pts_of(isl["pts"])
			if ip.size() >= 2:
				ip.append(ip[0])
				draw_polyline(ip, WATER, 1.4, true)
	if layers["lakes"]:
		for lk in geo.get("lakes", []):
			var lp := pts_of(lk["pts"])
			if lp.size() >= 3 and not Geometry2D.triangulate_polygon(lp).is_empty():
				draw_colored_polygon(lp, Color(0.55, 0.7, 0.8, 0.8))
			if lp.size() >= 2:
				lp.append(lp[0])
				draw_polyline(lp, WATER, 1.0, true)
	if layers["rivers"]:
		for rv in geo.get("rivers", []):
			var rp := pts_of(rv["pts"])
			var rank := int(rv.get("rank", 2))
			if rp.size() >= 2:
				draw_polyline(rp, Color(0.3, 0.5, 0.68, 0.9), [0.0, 2.6, 1.7, 1.0][clampi(rank, 1, 3)], true)
	if layers["ranges"]:
		for rg in geo.get("ranges", []):
			var gp := pts_of(rg["pts"])
			if gp.size() >= 2:
				draw_polyline(gp, Color(0.45, 0.36, 0.25, 0.55), clampf(float(rg.get("width", 0.5)) * 6.0 * z / 1.0, 1.5, 10.0), true)
	if layers["provinces"]:
		var provs: Array = geo.get("provinces", [])
		for i in provs.size():
			var pr: Dictionary = provs[i]
			var sel := i == sel_province
			var pp := pts_of(pr["pts"])
			if sel and pp.size() >= 3 and not Geometry2D.triangulate_polygon(pp).is_empty():
				draw_colored_polygon(pp, Color(0.8, 0.25, 0.15, 0.12))
			_poly_outline(pp, Color(0.62, 0.2, 0.14, 0.95 if sel else 0.55), 2.2 if sel else 1.2, 6.0)
			var lb: Array = pr.get("label", [])
			if lb.size() == 2:
				var ls := to_screen(proj(float(lb[0]), float(lb[1])))
				_text(font, ls, String(pr.get("name", "")), 20, Color(0.62, 0.2, 0.14, 0.75), true)
	if layers["regions"]:
		for rg in geo.get("regions", []):
			var lb: Array = rg.get("label", [])
			if lb.size() == 2:
				_text(font, to_screen(proj(float(lb[0]), float(lb[1]))), String(rg.get("name", "")), 16, Color(0.35, 0.33, 0.3, 0.7), true)
	if layers["routes"]:
		for i in routes.size():
			var r: Dictionary = routes[i]
			var st: Array = ROUTE_STYLE.get(String(r.get("kind", "road")), ROUTE_STYLE["road"])
			var pts := route_screen_pts(r)
			var col: Color = st[0]
			var w: float = st[1]
			if i == sel_route:
				draw_polyline(pts, Color(0.9, 0.15, 0.1, 0.5), w + 6.0, true)
			if float(st[2]) > 0.0:
				for k in pts.size() - 1:
					draw_dashed_line(pts[k], pts[k + 1], col, w, float(st[2]), true, true)
			else:
				draw_polyline(pts, col, w, true)
	if layers["places"]:
		var show_minor := z >= 1.6
		for p in places:
			var id := String(p["id"])
			var s := to_screen(_pos.get(id, Vector2.ZERO))
			if s.x < -50 or s.y < -50 or s.x > size.x + 50 or s.y > size.y + 50:
				continue
			var kind := String(p.get("kind", "town"))
			var col: Color = KIND_COLORS.get(kind, INK)
			var rad: float = KIND_RADIUS.get(kind, 4.0)
			if control_map.has(id):
				draw_circle(s, rad + 4.0, _fac_color(String(control_map[id])))
			if highlight.has(id):
				draw_circle(s, rad + 7.0, Color(1.0, 0.85, 0.1, 0.7))
			if id == sel_place or id == pending:
				draw_circle(s, rad + 6.0, Color(0.9, 0.1, 0.05), false, 2.5, true)
			if kind == "pass":
				draw_colored_polygon(PackedVector2Array([s + Vector2(0, -rad - 1), s + Vector2(rad, rad), s + Vector2(-rad, rad)]), col)
			elif kind == "capital" or kind == "city":
				draw_rect(Rect2(s - Vector2.ONE * rad, Vector2.ONE * rad * 2.0), col)
				draw_rect(Rect2(s - Vector2.ONE * rad, Vector2.ONE * rad * 2.0), PAPER, false, 1.0)
			else:
				draw_circle(s, rad, col)
				draw_circle(s, rad, PAPER, false, 1.0, true)
			var major := kind == "capital" or kind == "city"
			if layers["labels"] and (major or show_minor or id == sel_place or id == hover_place or highlight.has(id)):
				_text(font, s + Vector2(rad + 3, 5), String(p.get("name", id)), 14 if major else 12, INK, false)
	if edit_vertices and sel_province >= 0 and sel_province < (geo.get("provinces", []) as Array).size():
		var pr: Dictionary = geo["provinces"][sel_province]
		for v in pts_of(pr["pts"]):
			draw_rect(Rect2(v - Vector2(4, 4), Vector2(8, 8)), Color(1, 1, 1))
			draw_rect(Rect2(v - Vector2(4, 4), Vector2(8, 8)), Color(0.62, 0.2, 0.14), false, 1.5)
		var lb: Array = pr.get("label", [])
		if lb.size() == 2:
			var ls := to_screen(proj(float(lb[0]), float(lb[1])))
			draw_colored_polygon(PackedVector2Array([ls + Vector2(0, -8), ls + Vector2(8, 0), ls + Vector2(0, 8), ls + Vector2(-8, 0)]), Color(0.9, 0.6, 0.1))
	if overlay.is_valid():
		overlay.call(self)


func _fac_color(f: String) -> Color:
	var c: Array = (factions.get(f, {}) as Dictionary).get("color", [100, 100, 100])
	var col := Color8(int(c[0]), int(c[1]), int(c[2]))
	col.a = 0.85
	return col


func _poly_outline(pts: PackedVector2Array, col: Color, w: float, dash: float) -> void:
	if pts.size() < 2:
		return
	for k in pts.size():
		draw_dashed_line(pts[k], pts[(k + 1) % pts.size()], col, w, dash, true, true)


func _text(font: Font, at: Vector2, t: String, fs: int, col: Color, centered: bool) -> void:
	var p := at
	if centered:
		p -= Vector2(font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, -fs * 0.35)
	draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(PAPER, 0.85))
	draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Helpers for overlays.
func draw_arrow_path(pts: PackedVector2Array, col: Color, w := 3.0) -> void:
	if pts.size() < 2:
		return
	draw_polyline(pts, col, w, true)
	var a := pts[pts.size() - 2]
	var b := pts[pts.size() - 1]
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([b, b - d * 14 + n * 7, b - d * 14 - n * 7]), col)


func route_pts_screen(a: String, b: String) -> PackedVector2Array:
	for r in routes:
		if String(r["a"]) == a and String(r["b"]) == b:
			return route_screen_pts(r)
		if String(r["a"]) == b and String(r["b"]) == a:
			var p := route_screen_pts(r)
			p.reverse()
			return p
	return PackedVector2Array([to_screen(place_pos(a)), to_screen(place_pos(b))])


func label(at: Vector2, t: String, fs := 14, col := INK, centered := true) -> void:
	_text(get_theme_default_font(), at, t, fs, col, centered)
