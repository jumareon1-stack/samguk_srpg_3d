extends Node2D
## 월드맵 2D 보기: 한지 위 청록산수로 그린 고지도. 층으로 구운 그림(tools/world/bake_layers.py → assets/world/2d/)
## 바탕 → 판도(세력 색 번짐, 땅에만) → 물·해안선·주 경계·주 이름 위에, 길·성 그림·지명·행군 군기·표식을 그린다.
## 성 그림·지명·군기는 화면 크기 기준(줌에 따라 조금씩 커짐)으로 그리고, 지명은 서로·표식과 겹치지 않게 자리를 고른다.
## world_map.gd 가 쓰는 공통 인터페이스: setup / set_active / focus / get_focus / refresh_control / march / mark
## 미리보기: --zoom=Z [--at=place id] 로 카메라를 고정한다.

const BG := "res://assets/world/map_2d.png"
const PX := 4.0                     # node units per map unit (matches the 4x background)
const LAYER_DIR := "res://assets/world/2d/"
const ICON_DIR := "res://assets/world/2d/icons/"
## layer id -> Sprite2D; toggled with 1..5 (바탕·물·해안선·주 경계·이름) while the 2D view is shown
var layers := {}
const LAYER_KEYS := ["base", "water", "coast", "borders", "names"]
const PAPER := Color(0.93, 0.89, 0.79)
const INK := Color(0.16, 0.12, 0.09)
const VERMILION := Color(0.68, 0.2, 0.12)
## place kind -> icon sheet name, screen px (width) at zoom 1, zoom at which it fades in, label priority
const KIND := {
	"capital": {"icon": "capital", "px": 32.0, "show": 0.0, "pri": 0},
	"city": {"icon": "city", "px": 24.0, "show": 0.0, "pri": 1},
	"pass": {"icon": "pass", "px": 21.0, "show": 1.5, "pri": 2},
	"port": {"icon": "port", "px": 19.0, "show": 1.8, "pri": 3},
	"ford": {"icon": "port", "px": 17.0, "show": 1.8, "pri": 3},
	"battlefield": {"icon": "battle", "px": 19.0, "show": 1.8, "pri": 3},
	"town": {"icon": "town", "px": 18.0, "show": 1.8, "pri": 4},
	"village": {"icon": "village", "px": 20.0, "show": 1.8, "pri": 4},
}
## 촌락·마을: decorative hamlets on fertile lowland (near rivers, off the roads), seen from this zoom on
const DECO_ZOOM := 2.0
## 정자·절·누각: scenic sprites, seen earlier (mid zoom) than the hamlets; a few famous ones at their real spots
const SCENIC_ZOOM := 1.6
const SCENIC_PX := {"temple": 20.0, "pavilion": 16.0, "tower": 19.0}
const FAMOUS := [
	["tower", 0, 114.3, 30.55, "황학루"], ["tower", 0, 113.1, 29.37, "악양루"],
	["temple", 2, 112.85, 34.6, "백마사"], ["temple", 0, 113.03, 34.5, "소림사"],
]
const STOP := 9.0                   # 행군이 목적지 성 앞 이만큼(지도 단위)에서 멈춘다
const ZOOM_MAX := 10.0
const GROW := 0.85                  # icons/labels grow as zoom^GROW on screen

var w: Node                         # world_map
var cam: Camera2D
var _bg: Sprite2D
var _frame: Node2D                  # 표구: shadow and mount around the sheet
var _terr: Sprite2D                 # 판도 번짐 (a small texture, rebuilt on control change)
var _layer_terr: Node2D             # fallback (no baked layers)
var _layer_top: Node2D              # 길·성·지명
var _armies: Node2D
var _layer_label: Node2D            # 지명·군대 이름: 병사 위에 그린다
var _labels: Array = []             # _label() 이 모은 글
var _marks: Dictionary = {}         # place -> Node2D
var _zoom := 1.0
var _fit := 1.0
var _font: Font
var _font_bold: Font
var _icons := {}                    # sheet name -> Array[Texture2D]
var _hot := {}                      # "a|b" -> true: routes this chapter marches along
var _target := ""                   # place of this chapter's battle
var _land: Image                    # land mask (height.png blue channel)
var _t := 0.0
var _deco: Array = []               # [pos (node units), sheet, variant, size factor, label]
var _last_taken: Array[Rect2] = []
var _scenic_labels: Array = []      # [name, sprite rect] for this frame  # label/icon rects of the previous frame (decorations keep clear of them)
var _story := 0.0                  # 0 모든 곳 … 1 이야기에 나오는 곳만
var _story_set := {}               # 마지막으로 받은 이야기의 장소 (사라질 때도 쓴다)
var _cam_tw: Tween
var _follow: MarchColumn            # 카메라가 따라가는 군대
var _last_army: MarchColumn
var _dbg_zoom := 0.0
var _dbg_at := ""


func _add_layer(id: String) -> void:
	var path := LAYER_DIR + id + ".png"
	if not ResourceLoader.exists(path):
		return
	var sp := Sprite2D.new()
	sp.texture = load(path)
	sp.centered = false
	sp.scale = Vector2.ONE * (w.map_size().x * PX / sp.texture.get_width())
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sp)
	layers[id] = sp


func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var k: int = (e as InputEventKey).keycode - KEY_1
	if k >= 0 and k < LAYER_KEYS.size() and layers.has(LAYER_KEYS[k]):
		var sp: Sprite2D = layers[LAYER_KEYS[k]]
		sp.visible = not sp.visible
		get_viewport().set_input_as_handled()


func setup(world: Node) -> void:
	w = world
	_font = _make_font(600)
	_font_bold = _make_font(800)
	_frame = Node2D.new()
	_frame.draw.connect(_draw_frame)
	add_child(_frame)
	if ResourceLoader.exists(LAYER_DIR + "base.png"):
		# 층으로 구운 지도 (tools/world/bake_layers.py): 바탕 → 판도 번짐 → 물·해안선·주 경계·이름
		_add_layer("base")
		_terr = Sprite2D.new()
		_terr.centered = false
		_terr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(_terr)
		for id in ["water", "coast", "borders", "names"]:
			_add_layer(id)
	else:
		if ResourceLoader.exists(BG):
			_bg = Sprite2D.new()
			_bg.texture = load(BG)
			_bg.centered = false
			_bg.scale = Vector2.ONE * (w.map_size().x * PX / _bg.texture.get_width())
			add_child(_bg)
		else:
			var base := Node2D.new()
			base.draw.connect(_draw_base.bind(base))
			add_child(base)
		_layer_terr = Node2D.new()
		_layer_terr.draw.connect(_draw_territory_blobs)
		add_child(_layer_terr)
	_load_icons()
	_layer_top = Node2D.new()
	_layer_top.draw.connect(_draw_top)
	add_child(_layer_top)
	_armies = Node2D.new()
	add_child(_armies)
	_layer_label = Node2D.new()
	_layer_label.draw.connect(_draw_labels)
	add_child(_layer_label)
	cam = Camera2D.new()
	add_child(cam)
	var vp := get_viewport().get_visible_rect().size
	_fit = minf(vp.x / (w.map_size().x * PX), vp.y / (w.map_size().y * PX))
	cam.position = w.map_size() * PX * 0.5
	cam.zoom = Vector2.ONE * _fit
	_zoom = 1.0
	_chapter_info()
	_build_territory()
	_build_deco()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zoom="):
			_dbg_zoom = float(a.trim_prefix("--zoom="))
		elif a.begins_with("--at="):
			_dbg_at = a.trim_prefix("--at=")
	if _dbg_zoom > 0.0:
		focus(w.place_pos(_dbg_at) if w.places.has(_dbg_at) else w.map_size() * 0.5, _dbg_zoom, 0.0)


## 지명 글꼴: Noto Serif KR (OFL, assets/world/2d/fonts) — 붓맛 나는 명조; 없으면 시스템 바탕체
func _make_font(weight: int) -> Font:
	const NOTO := "res://assets/world/2d/fonts/NotoSerifKR-VF.ttf"
	if ResourceLoader.exists(NOTO):
		var v := FontVariation.new()
		v.base_font = load(NOTO)
		var ts := TextServerManager.get_primary_interface()
		v.variation_opentype = {ts.name_to_tag("wght"): weight}
		return v
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Noto Serif KR", "Batang", "바탕", "serif"])
	f.font_weight = weight
	return f


func _load_icons() -> void:
	for sheet in ["capital", "city", "town", "village", "hamlet", "pass", "port", "battle", "temple", "pavilion", "tower"]:
		var arr: Array[Texture2D] = []
		for i in 4:
			var p := ICON_DIR + "%s_%d.png" % [sheet, i]
			if ResourceLoader.exists(p):
				arr.append(load(p))
		_icons[sheet] = arr


## routes this chapter marches along (drawn stronger) and the place of its battle (ringed in red)
func _chapter_info() -> void:
	_hot.clear()
	_target = ""
	var ch: Dictionary = Campaign.current()
	for st in ch.get("intro", []):
		if st is Dictionary and st.has("march"):
			var path: Array = st["march"].get("path", [])
			for i in path.size() - 1:
				var hop: Array = w.path_ids(String(path[i]), String(path[i + 1]))
				for k in hop.size() - 1:
					_hot[String(hop[k]) + "|" + String(hop[k + 1])] = true
					_hot[String(hop[k + 1]) + "|" + String(hop[k])] = true
		if st is Dictionary and st.has("mark") and String(st["mark"].get("icon", "battle")) == "battle":
			_target = String(st["mark"].get("place", ""))
	var b := String(ch.get("battle", ""))
	if b != "":
		for id in w.places:
			if b in (w.places[id].get("battle_maps", []) as Array):
				_target = String(id)
				break


func set_active(on: bool) -> void:
	visible = on
	if on:
		RenderingServer.set_default_clear_color(Color(0.66, 0.6, 0.48))   # silk mount around the sheet
	cam.enabled = on
	if on:
		cam.make_current()


## p in map units; zoom 1 = whole map, 3 = a region.
func focus(p: Vector2, zoom: float, dur: float) -> void:
	if _dbg_zoom > 0.0:             # preview: --zoom=Z [--at=place id] pins the camera
		zoom = _dbg_zoom
		if _dbg_at != "" and w.places.has(_dbg_at):
			p = w.place_pos(_dbg_at)
	_zoom = zoom
	_follow = null
	if _cam_tw and _cam_tw.is_valid():
		_cam_tw.kill()
	var z := Vector2.ONE * _fit * zoom
	var target := _clamp_view(p * PX, z)
	if dur <= 0.0 or not visible:
		cam.position = target
		cam.zoom = z
		return
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tw = tw
	tw.tween_property(cam, "position", target, dur)
	tw.tween_property(cam, "zoom", z, dur)
	await tw.finished


## Keep the camera's view on the map sheet (no empty margin at the edges when zoomed in).
func _clamp_view(c: Vector2, z: Vector2) -> Vector2:
	var half := get_viewport().get_visible_rect().size / z * 0.5
	var size: Vector2 = w.map_size() * PX
	var out := c
	out.x = size.x * 0.5 if half.x * 2.0 >= size.x else clampf(c.x, half.x, size.x - half.x)
	out.y = size.y * 0.5 if half.y * 2.0 >= size.y else clampf(c.y, half.y, size.y - half.y)
	return out


func get_focus() -> Array:
	return [cam.position / PX, _zoom]


## 휠: 화면의 점 at 을 붙잡고 확대·축소한다
func zoom_at(at: Vector2, f: float) -> void:
	_stop_cam()
	var z := clampf(_zf() * f, 1.0, ZOOM_MAX)
	var rel := at - get_viewport().get_visible_rect().size * 0.5
	var p := cam.position + rel / cam.zoom.x
	_zoom = z
	cam.zoom = Vector2.ONE * _fit * z
	cam.position = _clamp_view(p - rel / cam.zoom.x, cam.zoom)


## 끌기: 화면에서 rel 픽셀만큼 지도를 끈다
func pan(rel: Vector2) -> void:
	_stop_cam()
	cam.position = _clamp_view(cam.position - rel / cam.zoom.x, cam.zoom)


func _stop_cam() -> void:
	_follow = null
	if _cam_tw and _cam_tw.is_valid():
		_cam_tw.kill()


## 지금 배율이 전국(0)·지방(1)·군대(2) 가운데 어디인가
func level() -> int:
	var z := _zf()
	return 0 if z < 1.6 else (1 if z < 5.0 else 2)


func refresh_control() -> void:
	_build_territory()
	if _layer_terr:
		_layer_terr.queue_redraw()
	_layer_top.queue_redraw()


func refresh_story() -> void:
	pass                              # _process 가 서서히 바꾼다


## 이야기와 상관없는 곳은 이야기 동안 흐려져 사라진다.
func _story_alpha(id: String) -> float:
	return 1.0 if _story_set.has(id) else 1.0 - _story


## screen-space sizes: icons, labels and banners keep about the same size on screen, growing a little when zoomed in
func _zf() -> float:
	return cam.zoom.x / _fit


func _u() -> float:                  # node units per screen pixel
	return 1.0 / cam.zoom.x


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_story = move_toward(_story, 0.0 if w.story_places.is_empty() else 1.0, delta * 2.0)
	if not w.story_places.is_empty():
		_story_set = w.story_places
	var s := _u() * pow(_zf(), GROW * 0.6)
	if is_instance_valid(_follow):
		cam.position = cam.position.lerp(_clamp_view(_follow.head_pos(), cam.zoom), 1.0 - exp(-delta * 4.0))
	for a in _armies.get_children():
		if a is MarchColumn:
			(a as MarchColumn).refresh(_u(), _zf(), delta)
	for place in _marks:
		var m: Node2D = _marks[place]
		if is_instance_valid(m):
			var r := _icon_rect(String(place))
			m.position = r.position + Vector2(0, r.size.y * 0.25)   # 성 그림 왼쪽: 지명(아래)·군기(오른쪽 위)를 피한다
			m.scale = Vector2.ONE * s * 0.7 * maxf(0.001, float(m.get_meta("pop", 1.0)))
	_layer_top.queue_redraw()
	_frame.queue_redraw()


# ------------------------------------------------------------------ drawing

func _pts(pts: Array) -> PackedVector2Array:
	var out: PackedVector2Array = w.proj_pts(pts)
	for i in out.size():
		out[i] *= PX
	return out


## 표구: a soft drop shadow and a thin ink rule around the sheet (seen when the whole map is shown)
func _draw_frame() -> void:
	var size: Vector2 = w.map_size() * PX
	var u := _u()
	for k in 6:
		var g := (6 - k) * 7.0 * u
		_frame.draw_rect(Rect2(Vector2(-g, -g * 0.6), size + Vector2(g * 2, g * 2.2)), Color(0, 0, 0, 0.07))
	_frame.draw_rect(Rect2(Vector2(-14, -14) * u, size + Vector2(28, 28) * u), Color(0.36, 0.25, 0.16))
	_frame.draw_rect(Rect2(Vector2(-4, -4) * u, size + Vector2(8, 8) * u), Color(0.86, 0.8, 0.66))
	_frame.draw_rect(Rect2(Vector2(-14, -14) * u, size + Vector2(28, 28) * u), INK, false, 1.5 * u)


func _draw_base(n: Node2D) -> void:
	var size: Vector2 = w.map_size() * PX
	var g: Dictionary = w.geo
	n.draw_rect(Rect2(Vector2.ZERO, size), Color(0.78, 0.8, 0.76))          # sea wash
	var coast := _pts(g.get("coast", []))
	if coast.size() > 2:
		var land := PackedVector2Array(coast)
		land.append(Vector2(0, size.y))
		land.append(Vector2(0, 0))
		land.append(Vector2(size.x, 0))
		land.append(Vector2(size.x, coast[0].y))
		if not Geometry2D.triangulate_polygon(land).is_empty():
			n.draw_polygon(land, [PAPER])
		n.draw_polyline(coast, INK, 3.0, true)
	for lk in g.get("lakes", []):
		var lp := _pts(lk["pts"])
		if lp.size() > 2 and not Geometry2D.triangulate_polygon(lp).is_empty():
			n.draw_colored_polygon(lp, Color(0.62, 0.7, 0.7))
	for rv in g.get("rivers", []):
		var rk := int(rv.get("rank", 2))
		n.draw_polyline(_pts(rv["pts"]), Color(0.2, 0.3, 0.4, 0.5), [5.0, 3.0, 1.8][clampi(rk - 1, 0, 2)], true)


## 판도: each map cell takes the colour of the nearest held place (within its reach), fading toward the reach
## edge, only on land. A small texture stretched over the sheet — soft, never muddy where factions meet.
func _build_territory() -> void:
	if _terr == null:
		return
	var ms: Vector2 = w.map_size()
	const CELL := 3.6                    # map units per texel
	var tw := int(ms.x / CELL)
	var th := int(ms.y / CELL)
	if _land == null:
		var lt := load("res://assets/world/height.png") as Texture2D
		if lt:
			_land = lt.get_image()
			if _land.is_compressed():
				_land.decompress()
			_land.convert(Image.FORMAT_RGB8)
			_land.resize(tw, th, Image.INTERPOLATE_BILINEAR)
	var best := PackedFloat32Array()
	best.resize(tw * th)
	best.fill(1.0)
	var own := PackedInt32Array()
	own.resize(tw * th)
	own.fill(-1)
	var cols: Array[Color] = []
	var fidx := {}
	for id in Campaign.control:
		var f := String(Campaign.control[id])
		if f == "" or not w.places.has(id):
			continue
		if not fidx.has(f):
			fidx[f] = cols.size()
			cols.append(w.faction_color(f))
		var kind := String(w.places[id].get("kind", "town"))
		var reach: float = {"capital": 78.0, "city": 62.0}.get(kind, 42.0) / CELL
		var c: Vector2 = w.place_pos(id) / CELL
		for y in range(maxi(0, int(c.y - reach)), mini(th, int(c.y + reach) + 1)):
			for x in range(maxi(0, int(c.x - reach)), mini(tw, int(c.x + reach) + 1)):
				var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / reach
				var i := y * tw + x
				if d < best[i]:
					best[i] = d
					own[i] = fidx[f]
	var img := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	for y in th:
		for x in tw:
			var i := y * tw + x
			if own[i] < 0:
				continue
			var land := 1.0 if _land == null else _land.get_pixel(x, y).b
			if land < 0.05:
				continue
			var d := best[i]
			var a := 0.26 * (1.0 - smoothstep(0.35, 1.0, d))
			var col: Color = cols[own[i]]
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a * land))
	# soften the cell edges (where factions meet the colours bleed a little, like wet washes)
	img.resize(tw / 3, th / 3, Image.INTERPOLATE_LANCZOS)
	img.resize(tw / 2, th / 2, Image.INTERPOLATE_CUBIC)
	_terr.texture = ImageTexture.create_from_image(img)
	_terr.scale = Vector2.ONE * (ms.x * PX / img.get_width())


## fallback 판도 (no baked layers): soft discs
func _draw_territory_blobs() -> void:
	for id in Campaign.control:
		var f := String(Campaign.control[id])
		if not w.places.has(id) or f == "":
			continue
		_layer_terr.draw_circle(w.place_pos(id) * PX, 110.0, Color(w.faction_color(f), 0.12))


## 'town' places: a low fort (성·관·요새 — walled or palisade) or an open village
func _kind(id: String) -> String:
	var p: Dictionary = w.places[id]
	var kind := String(p.get("kind", "town"))
	if kind == "town":
		var nm := String(p.get("name", ""))
		var note := String(p.get("note", ""))
		if not ("성" in nm or "관" in nm or "성" in note or "요새" in note or "근거" in note):
			return "village"
	return kind


func _icon_tex(id: String, kind: String) -> Texture2D:
	var arr: Array = _icons.get(String(KIND.get(kind, KIND["town"])["icon"]), [])
	if arr.is_empty():
		return null
	return arr[absi(hash(id)) % arr.size()]


## the icon's rect in node units (bottom-centre on the place, a bit below it so the walls sit on the spot)
func _icon_rect(id: String) -> Rect2:
	var kind := _kind(id) if w.places.has(id) else "town"
	var k: Dictionary = KIND.get(kind, KIND["town"])
	var wpx: float = float(k["px"]) * pow(_zf(), GROW) * _u()
	var tex := _icon_tex(id, kind)
	var hpx := wpx * (float(tex.get_height()) / tex.get_width() if tex else 0.65)
	var at: Vector2 = w.place_pos(id) * PX
	return Rect2(at - Vector2(wpx * 0.5, hpx * 0.62), Vector2(wpx, hpx))


func _short_name(p: Dictionary, z: float) -> String:
	var s := String(p.get("name", ""))
	if z < 3.2 and s.find("(") > 0:
		s = s.substr(0, s.find("("))
	return s


func _draw_top() -> void:
	var u := _u()
	var z := _zf()
	var n := _layer_top
	_labels.clear()
	_layer_label.queue_redraw()
	var view := Rect2(cam.position - get_viewport().get_visible_rect().size * 0.5 * u, get_viewport().get_visible_rect().size * u).grow(80 * u)
	# roads: faint brush dots; this chapter's marches in vermilion
	for r in w.routes:
		var a := String(r["a"])
		var b := String(r["b"])
		var pts: PackedVector2Array = w.route_pts(a, b)
		for i in pts.size():
			pts[i] *= PX
		var kind := String(r.get("kind", "road"))
		var hot := _hot.has(a + "|" + b)
		var seen := 1.0 if hot else minf(_story_alpha(a), _story_alpha(b))
		if seen <= 0.01:
			continue
		var water := kind == "river" or kind == "sea"
		var col := Color(0.42, 0.24, 0.12, 0.3) if not water else Color(0.2, 0.32, 0.42, 0.3)
		var wd := 1.3
		var dash := 4.0
		if hot:
			col = Color(VERMILION, 0.85)
			wd = 2.6 * pow(z, 0.25)
			dash = 9.0
		elif z < 1.4:
			col.a *= 0.6
		col.a *= seen
		for i in pts.size() - 1:
			if view.has_point(pts[i]) or view.has_point(pts[i + 1]):
				n.draw_dashed_line(pts[i], pts[i + 1], col, wd * u, dash * u, true, true)
	# places: painted castles, back to front, then labels avoiding each other and the markers
	var order: Array = w.places.keys()
	order.sort_custom(func(p, q): return float(w.place_pos(p).y) < float(w.place_pos(q).y))
	var taken: Array[Rect2] = []
	var labels: Array = []          # [priority, id, icon rect, alpha]
	_draw_deco(n, z, u, view)
	for id in order:
		var p: Dictionary = w.places[id]
		var kind := _kind(id)
		var k: Dictionary = KIND.get(kind, KIND["town"])
		var f := String(Campaign.control.get(id, ""))
		var at: Vector2 = w.place_pos(id) * PX
		if not view.has_point(at):
			continue
		var al := clampf((z - float(k["show"])) / 0.4 + 1.0, 0.0, 1.0) if float(k["show"]) > 0.0 else 1.0
		if id == _target:
			al = 1.0
		al *= _story_alpha(id)
		if al <= 0.01:
			continue
		var r := _icon_rect(id)
		var fc: Color = w.faction_color(f) if f != "" else Color(0.35, 0.3, 0.24)
		# ground: faction-tinted ellipse (a seal-coloured plinth) under the walls
		var base_c := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.72)
		_ellipse(n, base_c, Vector2(r.size.x * 0.56, r.size.y * 0.3), Color(fc, (0.5 if f != "" else 0.18) * al))
		_ellipse_ring(n, base_c, Vector2(r.size.x * 0.56, r.size.y * 0.3), Color(fc.darkened(0.3), 0.8 * al) if f != "" else Color(INK, 0.25 * al), 1.4 * u)
		if id == _target:
			var pulse := 0.5 + 0.5 * sin(_t * 3.0)
			_ellipse_ring(n, base_c, Vector2(r.size.x * (0.72 + 0.08 * pulse), r.size.y * (0.42 + 0.05 * pulse)), Color(VERMILION, 0.9 - 0.4 * pulse), 2.4 * u)
		var tex := _icon_tex(id, kind)
		if tex:
			n.draw_texture_rect(tex, r, false, Color(1, 1, 1, al))
		else:
			n.draw_circle(at, 6 * u, Color(fc, al))
		# faction pennant on capitals and cities once there is room for it
		if f != "" and kind in ["capital", "city"] and z >= 1.6:
			var top := r.position + Vector2(r.size.x * 0.82, r.size.y * 0.12)
			var fh := 14.0 * pow(z, 0.3) * u
			n.draw_line(top, top - Vector2(0, fh * 1.6), Color(INK, al), 1.4 * u, true)
			n.draw_colored_polygon(PackedVector2Array([top - Vector2(0, fh * 1.6), top + Vector2(fh * 0.95, -fh * 1.35), top - Vector2(0, fh * 0.75)]), Color(fc, al))
			taken.append(Rect2(top - Vector2(0, fh * 1.6), Vector2(fh, fh)))
		taken.append(r.grow(-r.size.x * 0.12))
		labels.append([int(k["pri"]) if id != _target else -1, id, r, al])
	# markers and army banners are obstacles for labels
	for m in _marks.values():
		if is_instance_valid(m):
			var ms := (m as Node2D).scale.x
			taken.append(Rect2((m as Node2D).position + Vector2(-40, -20) * ms, Vector2(38, 39) * ms))
	for a in _armies.get_children():
		if a is MarchColumn:
			taken.append((a as MarchColumn).flag_rect())
	labels.sort_custom(func(x, y): return x[0] < y[0])
	for L in labels:
		_place_label(L[1], L[2], int(L[0]), float(L[3]), z, u, taken)
	_last_taken = taken.duplicate()
	_draw_scenic_labels(n, z, u, taken)
	# army labels (유비군 …): above their banner, also kept clear of everything else
	for a in _armies.get_children():
		if a.has_meta("label") and String(a.get_meta("label")) != "":
			var tsz := 15.0 * pow(z, 0.25)
			var txt := String(a.get_meta("label"))
			var tw := _font_bold.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(tsz)).x * u
			var flag := (a as MarchColumn).flag_rect()
			for cand in [Vector2(flag.position.x + flag.size.x * 0.5, flag.position.y - 4 * u), Vector2(flag.end.x + tw * 0.5 + 4 * u, flag.position.y + tsz * u),
					Vector2(flag.position.x - tw * 0.5 - 4 * u, flag.position.y + tsz * u)]:
				var rr := Rect2(cand - Vector2(tw * 0.5, tsz * u), Vector2(tw, tsz * u * 1.15))
				if not _hits(rr, taken):
					taken.append(rr)
					_label(n, txt, cand, int(tsz), Color(fc_of(a), 1.0).darkened(0.55), u, true)
					break


## scatter hamlets/villages on low, watered land away from places and roads (fixed seed: same every run)
func _build_deco() -> void:
	_deco.clear()
	if not (_icons.get("hamlet", []) as Array).size():
		return
	var ht := load("res://assets/world/height.png") as Texture2D
	if ht == null:
		return
	var img := ht.get_image()
	if img.is_compressed():
		img.decompress()
	var ms: Vector2 = w.map_size()
	var sx := img.get_width() / ms.x
	var deserts: Array = []
	for ds in w.geo.get("deserts", []):
		deserts.append(w.proj_pts(ds["pts"]))
	var segs: Array = []
	for r in w.routes:
		segs.append(w.route_pts(String(r["a"]), String(r["b"])))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var placed: Array[Vector2] = []
	var step := 15.0
	var y := step * 0.5
	while y < ms.y:
		var x := step * 0.5
		while x < ms.x:
			var p := Vector2(x + rng.randf_range(-6, 6), y + rng.randf_range(-6, 6))
			x += step
			var roll := rng.randf()
			var ix := clampi(int(p.x * sx), 0, img.get_width() - 1)
			var iy := clampi(int(p.y * sx), 0, img.get_height() - 1)
			var c := img.get_pixel(ix, iy)
			if c.b < 0.6 or c.r > 0.11 or c.g > 0.2:
				continue
			# near water: rivers within ~14 map units make good farmland
			var wet := 0.0
			for k in 12:
				var a := TAU * k / 12.0
				for rr in [5.0, 10.0, 14.0]:
					var q: Vector2 = p + Vector2(cos(a), sin(a)) * rr
					wet = maxf(wet, img.get_pixel(clampi(int(q.x * sx), 0, img.get_width() - 1), clampi(int(q.y * sx), 0, img.get_height() - 1)).g)
			if roll > (0.5 if wet > 0.3 else 0.03):
				continue
			var ok := true
			for d in deserts:
				if Geometry2D.is_point_in_polygon(p, d):
					ok = false
					break
			if not ok:
				continue
			for id in w.places:
				if (w.place_pos(id) as Vector2).distance_to(p) < 24.0:
					ok = false
					break
			for q in placed:
				if q.distance_to(p) < 26.0:
					ok = false
					break
			if ok:
				for sg in segs:
					for i in (sg as PackedVector2Array).size() - 1:
						if Geometry2D.get_closest_point_to_segment(p, sg[i], sg[i + 1]).distance_to(p) < 7.0:
							ok = false
							break
					if not ok:
						break
			if not ok:
				continue
			placed.append(p)
			var sheet := "village" if rng.randf() < 0.35 else "hamlet"
			_deco.append([p * PX, sheet, rng.randi() % 3, rng.randf_range(0.85, 1.1), ""])
		y += step
	_build_scenic(img, sx, segs, placed)


func _clear_of(p: Vector2, segs: Array, near_place: float, near_route: float) -> bool:
	for id in w.places:
		if (w.place_pos(id) as Vector2).distance_to(p) < near_place:
			return false
	for sg in segs:
		for i in (sg as PackedVector2Array).size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, sg[i], sg[i + 1]).distance_to(p) < near_route:
				return false
	return true


## 절 on mountain slopes and valleys, 정자 by rivers·lakes and on low scenic hills — sparse, fixed seed
func _build_scenic(img: Image, sx: float, segs: Array, placed: Array[Vector2]) -> void:
	var scen: Array[Vector2] = []
	for f in FAMOUS:
		var fp: Vector2 = w.proj(float(f[2]), float(f[3]))
		for id in w.places:             # the town that owns the site keeps its spot: the site steps aside
			var pp: Vector2 = w.place_pos(id)
			if pp.distance_to(fp) < 20.0:
				fp = pp + (fp - pp).normalized() * 20.0 if fp != pp else pp + Vector2(-20, 6)
		scen.append(fp)
		_deco.append([fp * PX, String(f[0]), int(f[1]), 1.1, String(f[4])])
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var ms: Vector2 = w.map_size()
	var want := {"temple": 12, "pavilion": 10}
	var got := {"temple": 0, "pavilion": 0}
	for tries in 6000:
		if got["temple"] >= want["temple"] and got["pavilion"] >= want["pavilion"]:
			break
		var p := Vector2(rng.randf_range(20, ms.x - 20), rng.randf_range(20, ms.y - 20))
		var c := img.get_pixel(clampi(int(p.x * sx), 0, img.get_width() - 1), clampi(int(p.y * sx), 0, img.get_height() - 1))
		if c.b < 0.6:
			continue
		var wet := 0.0
		for k in 8:
			var q: Vector2 = p + Vector2(cos(TAU * k / 8.0), sin(TAU * k / 8.0)) * 7.0
			wet = maxf(wet, img.get_pixel(clampi(int(q.x * sx), 0, img.get_width() - 1), clampi(int(q.y * sx), 0, img.get_height() - 1)).g)
		var kind := ""
		if c.r > 0.3 and c.r < 0.7 and c.g < 0.1:
			kind = "temple"
		elif wet > 0.4 and c.g < 0.2 and c.r < 0.35:
			kind = "pavilion"
		if kind == "" or got[kind] >= want[kind]:
			continue
		var ok := true
		for q in scen:
			if q.distance_to(p) < 70.0:
				ok = false
				break
		for q in placed:
			if q.distance_to(p) < 16.0:
				ok = false
				break
		if not ok or not _clear_of(p, segs, 28.0, 9.0):
			continue
		scen.append(p)
		got[kind] += 1
		_deco.append([p * PX, kind, rng.randi() % 3, rng.randf_range(0.9, 1.1), ""])


func _draw_deco(n: Node2D, z: float, u: float, view: Rect2) -> void:
	_scenic_labels.clear()
	for d in _deco:
		var at: Vector2 = d[0]
		if not view.has_point(at):
			continue
		var sheet := String(d[1])
		var scenic := SCENIC_PX.has(sheet)
		var al := clampf((z - (SCENIC_ZOOM if scenic else DECO_ZOOM)) / 0.6, 0.0, 1.0) * (1.0 - _story)
		if al <= 0.0:
			continue
		var arr: Array = _icons.get(sheet, [])
		if arr.is_empty():
			continue
		var tex: Texture2D = arr[int(d[2]) % arr.size()]
		var base: float = float(SCENIC_PX[sheet]) if scenic else (17.0 if sheet == "village" else 13.0)
		var wpx: float = base * float(d[3]) * pow(z, GROW) * u
		var hpx := wpx * tex.get_height() / tex.get_width()
		var r := Rect2(at - Vector2(wpx * 0.5, hpx * 0.6), Vector2(wpx, hpx))
		if String(d[4]) == "" and _hits(r, _last_taken):
			continue
		n.draw_texture_rect(tex, r, false, Color(1, 1, 1, 0.92 * al))
		if String(d[4]) != "" and z >= 3.0 and _story < 0.5:
			_scenic_labels.append([String(d[4]), r])


## names of the famous sites (황학루·백마사 …): tiny, only close up, only where there is room
func _draw_scenic_labels(n: Node2D, z: float, u: float, taken: Array[Rect2]) -> void:
	for L in _scenic_labels:
		var r: Rect2 = L[1]
		var sz := 12.0 * pow(z, 0.2)
		var tw := _font.get_string_size(String(L[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(sz)).x * u
		for c in [Vector2(r.get_center().x, r.end.y + sz * u), Vector2(r.end.x + tw * 0.5 + 2 * u, r.get_center().y + sz * u * 0.35)]:
			var rr := Rect2(c - Vector2(tw * 0.5, sz * u * 0.92), Vector2(tw, sz * u * 1.12))
			if not _hits(rr, taken):
				taken.append(rr)
				_label(n, String(L[0]), c, int(sz), Color(0.3, 0.22, 0.16, 0.9), u, false, _font)
				break


func fc_of(a: Node) -> Color:
	return a.get_meta("col", INK)


func _hits(r: Rect2, taken: Array[Rect2]) -> bool:
	for t in taken:
		if r.intersects(t):
			return true
	return false


## a place name under (or beside) its castle; minor names give way when there is no room
func _place_label(id: String, r: Rect2, pri: int, al: float, z: float, u: float, taken: Array[Rect2]) -> void:
	var p: Dictionary = w.places[id]
	var kind := String(p.get("kind", "town"))
	if z < 1.35 and pri >= 2:
		return
	if z < 2.2 and pri >= 3:
		return
	var big := pri <= 0
	var sz := (20.0 if big else (17.0 if pri == 1 else 15.0)) * pow(z, 0.2)
	if pri == -1:
		sz *= 1.08
	var txt := _short_name(p, z)
	var font := _font_bold if pri <= 1 else _font
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(sz)).x * u
	var th := sz * u
	var cx := r.position.x + r.size.x * 0.5
	var gap := 2.0 * u
	var cands := [
		Vector2(cx, r.end.y + th * 0.85 + gap),                                   # below
		Vector2(r.end.x + tw * 0.5 + gap, r.position.y + r.size.y * 0.6 + th * 0.35),   # right
		Vector2(r.position.x - tw * 0.5 - gap, r.position.y + r.size.y * 0.6 + th * 0.35),  # left
		Vector2(cx, r.position.y - gap),                                           # above
		Vector2(cx + tw * 0.6, r.end.y + th * 1.9),                               # further below-right
		Vector2(cx - tw * 0.6, r.end.y + th * 1.9),
	]
	for c in cands:
		var rr := Rect2(c - Vector2(tw * 0.5, th * 0.92), Vector2(tw, th * 1.12))
		if not _hits(rr, taken):
			taken.append(rr)
			var col := INK if pri != -1 else VERMILION.darkened(0.25)
			if pri == 0:
				col = Color(0.32, 0.12, 0.08)
			_label(_layer_top, txt, c, int(sz), Color(col, al), u, pri <= 1, font)
			return
	if pri <= 0:                        # capitals and the battle site always get a name
		var c: Vector2 = cands[0]
		_label(_layer_top, txt, c, int(sz), Color(INK, al), u, true, font)


## brush-ink text with a soft paper halo; at = baseline centre (node units), size in screen px
func _label(_n: Node2D, s: String, at: Vector2, size: int, col: Color, u: float, strong := false, font: Font = null) -> void:
	_labels.append([s, at, size, col, u, font if font else (_font_bold if strong else _font)])


func _draw_labels() -> void:
	for L in _labels:
		_draw_label(_layer_label, L[0], L[1], L[2], L[3], L[4], L[5])


func _draw_label(n: Node2D, s: String, at: Vector2, size: int, col: Color, u: float, font: Font) -> void:
	n.draw_set_transform(at, 0.0, Vector2(u, u))
	var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := Vector2(-tw * 0.5, 0)
	n.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, Color(PAPER, 0.55 * col.a))
	n.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(PAPER, 0.9 * col.a))
	n.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ellipse_pts(c: Vector2, r: Vector2, seg := 28) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in seg:
		var t := TAU * i / seg
		out.append(c + Vector2(cos(t) * r.x, sin(t) * r.y))
	return out


func _ellipse(n: Node2D, c: Vector2, r: Vector2, col: Color) -> void:
	n.draw_colored_polygon(_ellipse_pts(c, r), col)


func _ellipse_ring(n: Node2D, c: Vector2, r: Vector2, col: Color, width: float) -> void:
	var pts := _ellipse_pts(c, r)
	pts.append(pts[0])
	n.draw_polyline(pts, col, width, true)


func _text(n: Node2D, s: String, at: Vector2, size: int, col: Color, outline := false) -> void:
	var tw := _font_bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at - Vector2(tw * 0.5, -size * 0.35)
	if outline:
		n.draw_string_outline(_font_bold, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(PAPER, 0.85))
	n.draw_string(_font_bold, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# ------------------------------------------------------------------ armies and marks

## 군대가 길 pts(지도 단위)를 따라 행군한다 (scripts/march_column.gd). m 은 이야기 단계의 march, wet 은 구간별 물길 여부.
## 같은 이름의 군대가 이미 서 있으면 그 자리에서 다시 떠나는 것으로 본다.
func march(faction: String, label: String, path: PackedVector2Array, dur: float, stay: bool, _shown: bool, m := {}, wet := PackedByteArray()) -> void:
	if path.is_empty():
		return
	for o in _armies.get_children():
		if o is MarchColumn and label != "" and String(o.get_meta("label")) == label:
			_armies.remove_child(o)
			o.queue_free()
	var pts := PackedVector2Array()
	for p in path:
		pts.append(p * PX)
	var a := MarchColumn.new()
	var col: Color = w.faction_color(faction)
	a.set_meta("label", label)
	a.set_meta("col", col)
	a.set_meta("hanja", String(w.factions.get(faction, {}).get("hanja", "軍")))
	a.set_meta("font", _font_bold)
	a.setup(m, pts, wet, col)
	# 성 그림 앞에서 멈춘다. 먼저 온 군대가 있으면 그 뒤에 선다
	var stop := maxf(0.0, a.length - minf(a.length * 0.3, STOP * PX))
	for o in _armies.get_children():
		if o is MarchColumn and stop > 0.0 and (o as MarchColumn).head_pos().distance_to(a.at(stop)[0]) < 12.0 * PX:
			stop = maxf(a.length * 0.35, stop - 24.0 * PX)
	# 지나온 길에 남는 붓자국
	var trail := Line2D.new()
	trail.width = 7.0
	trail.default_color = Color(col, 0.42)
	trail.joint_mode = Line2D.LINE_JOINT_ROUND
	trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	trail.antialiased = true
	_armies.add_child(trail)
	_armies.move_child(trail, 0)
	_armies.add_child(a)
	a.refresh(_u(), _zf(), 0.0)
	a.moving = true
	_last_army = a
	var tw := create_tween()
	a.set_meta("tween", tw)
	a.set_meta("stop", stop)
	tw.tween_method(func(q: float):
		a.head = stop * q
		var n := int(q * 60.0)
		while trail.get_point_count() <= n:
			trail.add_point(a.at(stop * trail.get_point_count() / 60.0)[0]), 0.0, 1.0, maxf(dur, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	a.moving = false
	if not stay:
		a.queue_free()
	var tw2 := create_tween()
	tw2.tween_property(trail, "modulate:a", 0.0, 2.0).set_delay(1.0)
	tw2.tween_callback(trail.queue_free)


## 행군을 따라가는 카메라: 마지막으로 떠난 군대를 화면 가운데에 둔다
func follow(on: bool) -> void:
	_follow = _last_army if on else null


## 건너뛰기: 걷고 있는 군대를 바로 도착시킨다
func finish_marches() -> void:
	_follow = null
	for a in _armies.get_children():
		if a is MarchColumn and a.moving:
			var tw: Tween = a.get_meta("tween")
			if tw and tw.is_valid():
				tw.custom_step(60.0)


func target() -> String:
	return _target


## 지금 지도에 서 있는 마지막 군대의 자리(지도 단위). 없으면 null
func army_pos() -> Variant:
	return _last_army.head_pos() / PX if is_instance_valid(_last_army) else null


## 戰·火·旗: a small seal stamped beside the castle (left of it, clear of the name and the banners)
func mark(place: String, icon: String) -> void:
	if _marks.has(place):
		(_marks[place] as Node2D).queue_free()
	var m := Node2D.new()
	var col := {"battle": VERMILION, "fire": Color(0.85, 0.36, 0.08), "flag": Color(0.22, 0.2, 0.18)}.get(icon, VERMILION) as Color
	var ch := {"battle": "戰", "fire": "火", "flag": "旗"}.get(icon, "戰") as String
	m.draw.connect(func():
		var r := Rect2(Vector2(-40, -20), Vector2(36, 36))
		m.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.2))
		m.draw_rect(r, col)
		m.draw_rect(r.grow(-3), Color(0.98, 0.94, 0.86, 0.85), false, 1.5)
		_text(m, ch, r.get_center() + Vector2(0, -1), 24, Color(0.99, 0.96, 0.9)))
	_armies.add_child(m)
	_marks[place] = m
	m.set_meta("pop", 0.0)
	var tw := create_tween()
	tw.tween_method(func(v: float): m.set_meta("pop", v), 0.0, 1.25, 0.25).set_trans(Tween.TRANS_BACK)
	tw.tween_method(func(v: float): m.set_meta("pop", v), 1.25, 1.0, 0.15)
