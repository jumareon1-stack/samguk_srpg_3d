class_name MapCanvas
extends Control
## 전투 맵 편집기의 가운데 2D 캔버스: 위에서 본 칸 그림(지형 색 + 높이 음영), 구조물 발자국,
## 유닛 원, 규칙 영역. 휠 = 확대/축소, 가운데 버튼(또는 선택 도구의 오른쪽 버튼) 끌기 = 이동.
## 도구 동작은 편집기(ed)의 tool_press / tool_drag / tool_release로 넘긴다.

const TERRAIN_COL := {
	"grass": Color(0.62, 0.72, 0.45), "meadow": Color(0.66, 0.76, 0.48), "forest": Color(0.28, 0.48, 0.28),
	"road": Color(0.78, 0.68, 0.5), "river": Color(0.35, 0.55, 0.75), "field": Color(0.8, 0.74, 0.42),
	"camp": Color(0.72, 0.6, 0.48), "village": Color(0.7, 0.66, 0.6), "hill": Color(0.62, 0.6, 0.4),
	"hill_high": Color(0.55, 0.5, 0.35), "mountain": Color(0.3, 0.27, 0.24), "sand": Color(0.88, 0.8, 0.58),
	"dune": Color(0.85, 0.72, 0.48), "snow": Color(0.92, 0.94, 0.96), "snow_forest": Color(0.66, 0.74, 0.72),
	"plaza": Color(0.74, 0.72, 0.68), "marsh": Color(0.45, 0.55, 0.42), "moat": Color(0.28, 0.45, 0.62),
	"sea": Color(0.22, 0.38, 0.6), "tidal_flat": Color(0.55, 0.5, 0.42), "shingle": Color(0.7, 0.68, 0.62),
	"rocky_shore": Color(0.5, 0.5, 0.5), "paddy": Color(0.55, 0.7, 0.55), "reed_bank": Color(0.6, 0.66, 0.42), "dry_reeds": Color(0.82, 0.68, 0.36),
	"scree": Color(0.6, 0.58, 0.54), "thicket": Color(0.2, 0.36, 0.2), "knoll": Color(0.55, 0.68, 0.4),
	"knoll_top": Color(0.5, 0.64, 0.36), "plateau": Color(0.6, 0.66, 0.4), "ramp": Color(0.72, 0.62, 0.45),
	"ash": Color(0.45, 0.43, 0.42), "snow_road": Color(0.84, 0.84, 0.82), "snow_plateau": Color(0.86, 0.9, 0.92),
}
const PLAYER_COL := Color(0.18, 0.38, 0.8)
const ENEMY_COL := Color(0.78, 0.16, 0.12)
const WIN_COL := Color(0.15, 0.65, 0.3)
const LOSE_COL := Color(0.85, 0.2, 0.15)
const AI_COL := Color(0.45, 0.25, 0.7)           # 적군 AI 그룹의 표적·경유지·발동 영역

var ed: Node                       # 편집기 (map_editor.gd)
var zoom := 20.0                   # 한 칸의 화면 픽셀
var offset := Vector2(20, 20)      # 칸 (0,0) 왼쪽 위의 화면 위치
var terrain_tex: ImageTexture
var hover := Vector2i(-1, -1)
var drag_rect := Rect2i()          # 사각 채우기 / 영역 그리기 미리보기
var _panning := false
var _pressed := -1                 # 누르고 있는 마우스 버튼 (도구용)


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_exited.connect(func():
		hover = Vector2i(-1, -1)
		ed.on_hover(hover)
		queue_redraw())


static func terrain_color(t: String, h: float) -> Color:
	var c: Color = TERRAIN_COL.get(t, Color.from_hsv(float(t.hash() % 360) / 360.0, 0.35, 0.7))
	if h > 0.0:
		c = c.lightened(clampf(h * 0.22, 0.0, 0.45))
	elif h < 0.0:
		c = c.darkened(clampf(-h * 0.6, 0.0, 0.4))
	return c


## 지형 그림을 다시 만든다 (지형을 바꾼 뒤)
func rebuild_terrain() -> void:
	var m: MapModel = ed.model
	var C := maxi(m.cols(), 1)
	var R := maxi(m.rows(), 1)
	var img := Image.create(C, R, false, Image.FORMAT_RGB8)
	var lg := m.legend()
	var cache := {}
	var rs := m.grid_rows()
	for y in mini(R, rs.size()):
		var s := String(rs[y])
		for x in mini(C, s.length()):
			var ch := s[x]
			if not cache.has(ch):
				var e: Variant = lg.get(ch)
				cache[ch] = terrain_color(String(e[0]), float(e[1])) if e is Array and e.size() >= 2 else Color.MAGENTA
			img.set_pixel(x, y, cache[ch])
	if terrain_tex and terrain_tex.get_size() == Vector2(C, R):
		terrain_tex.update(img)
	else:
		terrain_tex = ImageTexture.create_from_image(img)
	queue_redraw()


func cell_at(p: Vector2) -> Vector2i:
	var q := (p - offset) / zoom
	return Vector2i(int(floor(q.x)), int(floor(q.y)))


func cell_rect(c: Vector2i, size := Vector2i.ONE) -> Rect2:
	return Rect2(offset + Vector2(c) * zoom, Vector2(size) * zoom)


## 맵 전체가 보이도록
func fit() -> void:
	var m: MapModel = ed.model
	if m.cols() <= 0 or size.x <= 0:
		return
	zoom = clampf(minf((size.x - 24) / m.cols(), (size.y - 24) / m.rows()), 3.0, 64.0)
	offset = (size - Vector2(m.cols(), m.rows()) * zoom) * 0.5
	queue_redraw()


func center_on(c: Vector2i) -> void:
	offset = size * 0.5 - (Vector2(c) + Vector2(0.5, 0.5)) * zoom
	queue_redraw()


func set_zoom(z: float, at: Vector2) -> void:
	z = clampf(z, 3.0, 72.0)
	var cell := (at - offset) / zoom
	zoom = z
	offset = at - cell * zoom
	queue_redraw()


# ------------------------------------------------------------------ input

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(zoom * 1.15, mb.position)
			accept_event()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(zoom / 1.15, mb.position)
			accept_event()
			return
		var pan_btn: bool = mb.button_index == MOUSE_BUTTON_MIDDLE or (mb.button_index == MOUSE_BUTTON_RIGHT and ed.tool == "select")
		if pan_btn:
			_panning = mb.pressed
			accept_event()
			return
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			grab_focus()
			var c := cell_at(mb.position)
			if mb.pressed and _pressed < 0:
				_pressed = mb.button_index
				ed.press_px = mb.position
				ed.tool_press(c, mb.button_index == MOUSE_BUTTON_RIGHT, mb.shift_pressed)
			elif not mb.pressed and mb.button_index == _pressed:
				_pressed = -1
				ed.tool_release(c)
			queue_redraw()
			accept_event()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _panning:
			offset += mm.relative
			queue_redraw()
			ed.minimap_changed()
			return
		var c := cell_at(mm.position)
		if c != hover:
			hover = c
			ed.on_hover(c)
			if _pressed >= 0:
				ed.tool_drag(c)
			queue_redraw()


func is_dragging() -> bool:
	return _pressed >= 0


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.19, 0.17))
	var m: MapModel = ed.model
	if m == null or m.cols() <= 0:
		return
	var full := cell_rect(Vector2i.ZERO, Vector2i(m.cols(), m.rows()))
	var L: Dictionary = ed.layers
	if L.get("terrain", true) and terrain_tex:
		draw_texture_rect(terrain_tex, full, false)
	else:
		draw_rect(full, EdCommon.PAPER)
	if L.get("grid", true) and zoom >= 9.0:
		_draw_grid(m)
	draw_rect(full, Color(0, 0, 0, 0.8), false, 2.0)
	var font := get_theme_default_font()
	if L.get("structures", true):
		_draw_structures(m, font)
	if L.get("rules", true):
		_draw_rules(m, font)
	if L.get("units", true):
		_draw_units(m, font)
	_draw_issues()
	_draw_cursor(m)


func _visible_cells(m: MapModel) -> Rect2i:
	var a := cell_at(Vector2.ZERO)
	var b := cell_at(size) + Vector2i.ONE
	var r := Rect2i(a, b - a)
	return r.intersection(Rect2i(0, 0, m.cols(), m.rows()))


func _draw_grid(m: MapModel) -> void:
	var vr := _visible_cells(m)
	var pts := PackedVector2Array()
	var col := Color(0, 0, 0, 0.13 if zoom < 16 else 0.2)
	for x in range(vr.position.x, vr.end.x + 1):
		pts.append(offset + Vector2(x, vr.position.y) * zoom)
		pts.append(offset + Vector2(x, vr.end.y) * zoom)
	for y in range(vr.position.y, vr.end.y + 1):
		pts.append(offset + Vector2(vr.position.x, y) * zoom)
		pts.append(offset + Vector2(vr.end.x, y) * zoom)
	if not pts.is_empty():
		draw_multiline(pts, col, 1.0)


func _draw_structures(m: MapModel, font: Font) -> void:
	var ss := m.structures()
	var view := Rect2(Vector2.ZERO, size)
	var fs := int(clampf(zoom * 0.42, 9, 14))
	var sel_i := int(ed.sel.get("index", -1)) if ed.sel.get("type") == "struct" else -1
	for i in ss.size():
		var s: Variant = ss[i]
		if not s is Dictionary:
			continue
		var k := m.kind_of(s)
		var r := cell_rect(MapModel.cell_of(s.get("cell")), m.footprint(s))
		if not view.intersects(r):
			continue
		var blocks := bool(k.get("blocks", false))
		var passage := bool(k.get("passage", false)) or bool(k.get("bridge", false))
		var fill := Color(0.2, 0.15, 0.1, 0.55) if blocks else (Color(0.55, 0.42, 0.2, 0.45) if passage else Color(0.3, 0.25, 0.2, 0.25))
		var border := Color(0.08, 0.06, 0.04, 0.9)
		if k.get("edge", false):
			var e := String(s.get("edge", "S"))
			var a := r.position
			var b := r.end
			var seg: Array = {"N": [a, Vector2(b.x, a.y)], "S": [Vector2(a.x, b.y), b],
				"W": [a, Vector2(a.x, b.y)], "E": [Vector2(b.x, a.y), b]}.get(e, [a, b])
			draw_line(seg[0], seg[1], Color(0.25, 0.15, 0.05), maxf(zoom * 0.16, 2.0))
		else:
			var inset := r.grow(-maxf(zoom * 0.06, 0.5))
			draw_rect(inset, fill)
			draw_rect(inset, border, false, 1.0 if zoom < 14 else 1.5)
		if i == sel_i:
			draw_rect(r.grow(2), Color(1, 0.85, 0.1), false, 2.5)
		if zoom >= 18 and not k.get("edge", false):
			var nm := String(s.get("label", k.get("name", s.get("kind", "?"))))
			var maxc := maxi(int(r.size.x / (fs * 0.95)), 1)
			if nm.length() > maxc:
				nm = nm.substr(0, maxc)
			draw_string(font, r.position + Vector2(2, fs + 1), nm, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 2, fs,
				Color(1, 0.97, 0.88) if blocks else Color(0.12, 0.08, 0.04))
		if zoom >= 14 and s.has("rot") and not k.get("edge", false):
			# 회전 표시: 앞쪽(남쪽이 0도) 가장자리에 짧은 선
			var ang := deg_to_rad(float(s["rot"]))
			var ctr := r.get_center()
			draw_line(ctr, ctr + Vector2(sin(ang), cos(ang)) * minf(r.size.x, r.size.y) * 0.45, Color(1, 0.9, 0.5), 2.0)


func _draw_units(m: MapModel, font: Font) -> void:
	var us := m.units()
	var fs := int(clampf(zoom * 0.45, 9, 15))
	var sel_i := int(ed.sel.get("index", -1)) if ed.sel.get("type") == "unit" else -1
	var view := Rect2(Vector2.ZERO, size).grow(zoom)
	for i in us.size():
		var u: Variant = us[i]
		if not u is Dictionary:
			continue
		var c := MapModel.cell_of(u.get("tile"))
		var ctr := cell_rect(c).get_center()
		if not view.has_point(ctr):
			continue
		var col := PLAYER_COL if u.get("side") == "player" else ENEMY_COL
		var hidden := bool(u.get("hidden", false))
		if hidden:
			col.a = 0.45
		var rad := maxf(zoom * 0.36, 2.5)
		if u.get("boss", false):
			draw_circle(ctr, rad + maxf(zoom * 0.1, 1.5), Color(0.95, 0.75, 0.1))
		draw_circle(ctr, rad, col)
		draw_arc(ctr, rad, 0, TAU, 24, Color(0, 0, 0, 0.8), 1.2, true)
		if hidden:
			draw_arc(ctr, rad * 0.6, 0, TAU, 16, Color(1, 1, 1, 0.8), 1.0, true)
		if zoom >= 12:
			# 바라보는 방향 (모형 앞 = +z: yaw 0 = 화면 아래(남), 3.14 = 위(북))
			var yaw := float(u.get("yaw", 0.0))
			var dir := Vector2(sin(yaw), cos(yaw))
			draw_line(ctr, ctr + dir * rad * 1.15, Color(1, 1, 1, 0.9), 2.0)
		if i == sel_i:
			draw_arc(ctr, rad + 4, 0, TAU, 32, Color(1, 0.85, 0.1), 3.0, true)
		if zoom >= 12 and u.get("side") == "enemy":            # 적군 AI 그룹 id
			var gi := m.group_of_unit(String(u.get("id", "")))
			if gi >= 0:
				var gtag := String(m.ai_groups()[gi].get("id", ""))
				draw_string(font, ctr + Vector2(rad * 0.6, -rad * 0.6), gtag, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(fs - 2, 8), AI_COL.darkened(0.3))
		if zoom >= 16:
			var nm := String(u.get("name", u.get("id", "")))
			var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := ctr + Vector2(-w * 0.5, rad + fs + 1)
			draw_rect(Rect2(p + Vector2(-2, -fs), Vector2(w + 4, fs + 4)), Color(1, 0.98, 0.9, 0.78))
			draw_string(font, p, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.08, 0.06))
			if u.get("boss", false):
				draw_string(font, ctr + Vector2(-fs * 0.5, fs * 0.35), "將", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.7))


func _draw_rules(m: MapModel, font: Font) -> void:
	var sel_key := String(ed.sel.get("key", "")) if ed.sel.get("type") == "rule" else ""
	var sel_i := int(ed.sel.get("index", -1))
	for rc in m.rect_conditions():
		var r := cell_rect(rc["rect"].position, rc["rect"].size)
		var col := WIN_COL if rc["key"] == "win" else LOSE_COL
		var fill := col
		fill.a = 0.18
		draw_rect(r, fill)
		var selected: bool = rc["key"] == sel_key and rc["index"] == sel_i
		draw_rect(r, col, false, 3.0 if selected else 2.0)
		var cond: Dictionary = m.rules()[rc["key"]][rc["index"]]
		var t := "%s: %s" % ["승리" if rc["key"] == "win" else "패배", MapModel.COND_NAME.get(String(cond.get("type", "")), "")]
		draw_string(font, r.position + Vector2(4, 16), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col.darkened(0.3))
		if selected:
			for p in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
				draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color(1, 0.85, 0.1))
				draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color.BLACK, false, 1.0)
	# 적군 AI 그룹의 영역 (점선) — 그룹 id와 무엇인지
	var gs: Array = m.ai_groups() if m.rules().get("ai") is Dictionary and m.ai().get("groups") is Array else []
	for ar in m.ai_rects():
		var r2 := cell_rect(ar["rect"].position, ar["rect"].size)
		var col2 := AI_COL if ar["key"] != "trigger" else AI_COL.lerp(Color(0.9, 0.5, 0.1), 0.5)
		var f2 := col2
		f2.a = 0.1
		draw_rect(r2, f2)
		var pts := [r2.position, Vector2(r2.end.x, r2.position.y), r2.end, Vector2(r2.position.x, r2.end.y), r2.position]
		for j in 4:
			draw_dashed_line(pts[j], pts[j + 1], col2, 2.0, 6.0)
		var gd: Dictionary = gs[ar["gi"]]
		var t2 := "AI %s %s" % [gd.get("id", ""), {"target": "표적", "waypoint": "경유", "trigger": "발동"}.get(ar["key"], "")]
		draw_string(font, r2.position + Vector2(4, r2.size.y - 4), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col2.darkened(0.2))


func _draw_issues() -> void:
	for it in ed.issues:
		var c: Vector2i = it["cell"]
		if c.x < 0:
			continue
		var r := cell_rect(c).grow(-zoom * 0.15)
		var col := Color(1, 0.1, 0.1) if it["err"] else Color(1, 0.65, 0.1)
		draw_line(r.position, r.end, col, 2.0)
		draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), col, 2.0)


func _draw_cursor(m: MapModel) -> void:
	if drag_rect.size != Vector2i.ZERO:
		var col := Color(1, 1, 1, 0.9) if ed.tool == "rect" else Color(0.2, 1, 0.4)
		draw_rect(cell_rect(drag_rect.position, drag_rect.size), Color(col, 0.2))
		draw_rect(cell_rect(drag_rect.position, drag_rect.size), col, false, 2.0)
	if not m.in_bounds(hover):
		return
	var t: String = ed.tool
	if t in ["paint", "height"]:
		var n: int = ed.brush
		var r := Rect2i(hover - Vector2i(n / 2, n / 2), Vector2i(n, n))
		draw_rect(cell_rect(r.position, r.size), Color(1, 1, 1, 0.95), false, 2.0)
	elif t == "struct" and ed.struct_kind != "":
		var k: Dictionary = MapModel.structure_kinds.get(ed.struct_kind, {})
		var fp := BattleGrid.footprint(k, {"rot": ed.struct_rot})
		draw_rect(cell_rect(hover, fp), Color(1, 0.9, 0.4, 0.35))
		draw_rect(cell_rect(hover, fp), Color(1, 0.9, 0.4), false, 2.0)
	else:
		draw_rect(cell_rect(hover), Color(1, 1, 1, 0.9), false, 1.5)
