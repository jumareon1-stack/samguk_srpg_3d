class_name TheaterView
extends CanvasLayer
## 전역도: 싸움터 둘레를 가까이 그린 지도. 양쪽 군대가 모여 진을 치는 모습을 보여 준다(보기만).
## 자료: data/world/theaters/<전투 id>.json, 그림: assets/world/theater/<전투 id>.png
## 이야기 단계 {"theater": "chibi"} 가 beats 를 차례로 돌리고, 지도 단추 '군대' 는 다 모인 모습을 연다.

const DIR := "res://data/world/theaters/"
const INK := Color(0.12, 0.09, 0.07)
const PAPER := Color(0.96, 0.92, 0.8)
const VERMILION := Color(0.66, 0.16, 0.1)
const ZOOM_MAX := 3.2

var w: Node                        # world_map.gd
var id := ""
var d: Dictionary
var size := Vector2(1344, 768)
var body := 17.0                   # 병사 키 (지도 단위)
var _root: Node2D                  # 지도 좌표
var _ground: Node2D                # 물살·진영
var _top: Node2D                   # 이름·쇠사슬 위 글
var _t := 0.0
var _look := Vector3.ZERO          # 가운데 x, y, 배율
var _cam: Tween
var _camps := {}                   # id -> 나타난 정도 0~1
var _armies := {}                  # id -> MarchColumn
var _fleets := {}                  # id -> Fleet
var _icons := {}
var _marks: Node2D                 # 계책의 붓길·불·매복
var _plan: Array = [[], []]        # [고른 것, 올려 둔 것]
var _plan_t := 9.0                 # 올려 둔 것을 그리기 시작한 뒤 흐른 시간
var playing := false               # beats 가 도는 중
var _after: Sprite2D               # 이야기 도중 위로 떠오르는 두 번째 그림


static func exists(battle: String) -> bool:
	return battle != "" and FileAccess.file_exists(DIR + battle + ".json")


static func open(world: Node, battle: String) -> TheaterView:
	var v := TheaterView.new()
	v.w = world
	v.id = battle
	v.d = BattleGrid.read_json(DIR + battle + ".json")
	v.layer = 5                    # 지도 위, 글과 단추(10) 아래
	world.add_child(v)
	return v


func _ready() -> void:
	size = _v(d["size"])
	body = float(d.get("figure", 17))
	var back := ColorRect.new()
	back.color = Color(0.66, 0.6, 0.48)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_root = Node2D.new()
	add_child(_root)
	var sp := Sprite2D.new()
	sp.texture = load(String(d["image"]))
	sp.centered = false
	sp.scale = size / sp.texture.get_size()
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_root.add_child(sp)
	if d.has("image_after"):                      # 이야기 도중 바뀌는 지형 (번성의 홍수)
		_after = sp.duplicate()
		_after.texture = load(String(d["image_after"]))
		_after.modulate.a = 0.0
		_root.add_child(_after)
	_ground = Node2D.new()
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ground.draw.connect(_draw_ground)
	_root.add_child(_ground)
	for k in d.get("camps", {}):
		_icons[k] = load("res://assets/world/2d/icons/%s.png" % d["camps"][k]["icon"])
		if d["camps"][k].get("stay", false):      # 성·마을·관문: 처음부터 있다
			_camps[k] = 1.0
	for k in d.get("fleets", {}):
		var f := Fleet.new()
		f.setup(self, d["fleets"][k])
		_fleets[k] = f
		_root.add_child(f)
	for k in d.get("armies", {}):
		_armies[k] = _column(d["armies"][k])
	_marks = Node2D.new()
	_marks.draw.connect(_draw_marks)
	_root.add_child(_marks)
	_top = Node2D.new()
	_top.draw.connect(_draw_top)
	_root.add_child(_top)
	_look = Vector3(size.x * 0.5, size.y * 0.5, 1.0)
	_place()


static func _v(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


func _column(m: Dictionary) -> MarchColumn:
	var pts := PackedVector2Array()
	for p in m["path"]:
		pts.append(_v(p))
	var wet := PackedByteArray()
	wet.resize(pts.size() - 1)
	if m.get("water", false):
		wet.fill(1)
	var a := MarchColumn.new()
	var col: Color = w.faction_color(String(m["faction"]))
	a.set_meta("label", String(m.get("label", "")))
	a.set_meta("col", col)
	a.set_meta("hanja", String(w.factions.get(m["faction"], {}).get("hanja", "軍")))
	a.set_meta("font", w.view2d._font_bold)
	a.body = body
	a.setup(m, pts, wet, col)
	if m.has("form"):
		a.form_at = _v(m["form"]["at"])
		a.form_face = _v(m["form"]["face"]).normalized()
		a.form_cols = int(m["form"].get("cols", 6))
	a.visible = false
	_root.add_child(a)
	return a


# ------------------------------------------------------------------ 카메라

func _fit() -> float:
	var vp := get_viewport().get_visible_rect().size
	return maxf(vp.x / size.x, vp.y / size.y)


func _place() -> void:
	var vp := get_viewport().get_visible_rect().size
	var s := _fit() * _look.z
	var half := vp / s * 0.5
	_look.x = clampf(_look.x, half.x, size.x - half.x)
	_look.y = clampf(_look.y, half.y, size.y - half.y)
	_root.scale = Vector2.ONE * s
	_root.position = vp * 0.5 - Vector2(_look.x, _look.y) * s


func look(to: Vector3, dur: float) -> void:
	if _cam and _cam.is_valid():
		_cam.kill()
	if dur <= 0.0:
		_look = to
		_place()
		return
	_cam = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam.tween_property(self, "_look", to, dur)


func zoom_at(at: Vector2, f: float) -> void:
	if _cam and _cam.is_valid():
		_cam.kill()
	var p := (at - _root.position) / _root.scale.x
	_look.z = clampf(_look.z * f, 1.0, ZOOM_MAX)
	var s := _fit() * _look.z
	var c := p - (at - get_viewport().get_visible_rect().size * 0.5) / s
	_look = Vector3(c.x, c.y, _look.z)
	_place()


func pan(rel: Vector2) -> void:
	if _cam and _cam.is_valid():
		_cam.kill()
	_look -= Vector3(rel.x, rel.y, 0.0) / _root.scale.x
	_place()


# ------------------------------------------------------------------ 이야기

## beats 를 차례로 돌린다. 건너뛰면 다 모인 모습으로 끝난다.
func play() -> void:
	playing = true
	for b in d.get("beats", []):
		if w._skip_story:
			break
		if b.has("look"):
			var dur := float(b.get("dur", 1.2))
			look(Vector3(b["look"][0], b["look"][1], b["look"][2]), dur)
			await w._pause(dur)
		var wait := 0.0
		if b.has("army") or b.has("fleet"):
			Sfx.play("march")
		if b.has("fleet"):
			var f: Fleet = _fleets[b["fleet"]]
			wait = maxf(wait, f.dur + f.late)
			f.go()
		for k in _list(b.get("army")):
			wait = maxf(wait, _go(String(k)))
		var i := 0
		for k in b.get("camps", []):
			_raise(String(k), wait * 0.55 + 0.5 * i)
			i += 1
		if wait > 0.0:
			await w._pause(wait + 0.5)
		if b.has("after") and not w._skip_story:
			Sfx.play("water")
			create_tween().tween_property(_after, "modulate:a", 1.0, float(b["after"])).set_trans(Tween.TRANS_SINE)
			await w._pause(float(b["after"]))
		if b.has("narrate") and not w._skip_story:
			await w._say_caption(String(b["narrate"]), float(b.get("hold", 0.0)))
	if w._skip_story:
		show_all()
	playing = false


static func _list(x: Variant) -> Array:
	return x if x is Array else ([] if x == null else [x])


func _raise(k: String, delay: float) -> void:
	_camps[k] = 0.0
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func(): Sfx.play("stamp", -4.0))
	tw.tween_method(func(v: float): _camps[k] = v, 0.0, 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _go(k: String) -> float:
	var a: MarchColumn = _armies[k]
	var m: Dictionary = d["armies"][k]
	var dur := float(m.get("dur", 5.0))
	a.visible = true
	a.moving = true
	var tw := create_tween()
	tw.tween_property(a, "head", a.length, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if m.has("form"):
		tw.tween_property(a, "formed", 1.0, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		dur += 1.8
	tw.tween_property(a, "moving", false, 0.0)
	return dur


## 다 모인 모습
func show_all() -> void:
	if _after:
		_after.modulate.a = 1.0
	for k in _armies:
		var a: MarchColumn = _armies[k]
		a.visible = true
		a.head = a.length
		a.formed = 1.0 if d["armies"][k].has("form") else 0.0
		a.moving = false
	for k in _fleets:
		(_fleets[k] as Fleet).arrive()
	for k in d.get("camps", {}):
		_camps[k] = 1.0
	look(Vector3(size.x * 0.5, size.y * 0.5, 1.0), 0.0)


## 계책을 지도에 그린다: fixed 는 이미 고른 것, fresh 는 올려 둔 것(붓길이 자라난다). 자료는 "plans" 의 draw.
func show_plan(fixed: Array, fresh: Array) -> void:
	_plan = [fixed, fresh]
	_plan_t = 0.0


func _draw_marks() -> void:
	for k in 2:
		for m in _plan[k]:
			var q := 1.0 if k == 0 else clampf(_plan_t / 0.7, 0.0, 1.0)
			if m.has("arrow"):
				_brush(m, 1.0 - pow(1.0 - q, 2.0), 0.72 if k == 0 else 1.0)
			elif m.has("fire"):
				_flame(_v(m["fire"]), q)
			elif m.has("ambush"):
				_seal(_v(m["ambush"]), String(m.get("ch", "伏")), w.faction_color("liu").darkened(0.15), q)
			elif m.has("ring"):                  # 지키는 자리
				var c := _v(m["ring"])
				_marks.draw_set_transform(c, 0.0, Vector2(1.0, 0.72))
				_marks.draw_arc(Vector2.ZERO, float(m["ring"][2]), 0.0, TAU * q, 64, Color(w.faction_color("liu").darkened(0.15), 0.9), 6.0, true)
				_marks.draw_set_transform(Vector2.ZERO)
			elif m.has("chain"):
				var a := _v(m["chain"][0])
				var b := _v(m["chain"][1])
				var n := int(a.distance_to(b) / 11.0)
				for i in n:
					if i / float(n) < q:
						_marks.draw_arc(a.lerp(b, (i + 0.5) / n), 5.0, 0.0, TAU, 12, Color(0.1, 0.09, 0.09, 0.95), 2.2, true)


## 붓으로 그은 화살표: 끝으로 갈수록 굵어진다. dash 면 몰래 가는 길.
func _brush(m: Dictionary, q: float, a: float) -> void:
	var src: Array = m["arrow"]
	var c := Curve2D.new()
	for i in src.size():
		var p := _v(src[i])
		var t := (_v(src[mini(i + 1, src.size() - 1)]) - _v(src[maxi(i - 1, 0)])) / 6.0
		c.add_point(p, -t, t)
	var l := c.get_baked_length()
	var col: Color = Color(w.faction_color(String(m.get("col", "sun"))).darkened(0.12), a)
	var wd := 5.0 * float(m.get("w", 1.0))
	var end := maxf(l * q - wd * 2.4, 1.0)
	var n := maxi(int(end / 6.0), 2)
	for pass_i in 2:                          # 먹 테두리 → 색
		var g := 1.6 if pass_i == 0 else 0.0
		var ink := Color(0.1, 0.07, 0.05, 0.85 * a) if pass_i == 0 else col
		var prev := c.sample_baked(0.0)
		for i in range(1, n + 1):
			var p := c.sample_baked(end * i / n)
			if not m.get("dash", false) or i % 4 < 2:
				var r := wd * lerpf(0.35, 1.0, i / float(n)) + g
				_marks.draw_line(prev, p, ink, r * 2.0)
				_marks.draw_circle(p, r, ink)
			prev = p
		var tip := c.sample_baked(l * q)
		var dir := (tip - c.sample_baked(maxf(l * q - 14.0, 0.0))).normalized()
		var side := Vector2(-dir.y, dir.x)
		var h := wd * 2.6 + g
		_marks.draw_colored_polygon(PackedVector2Array([tip + dir * h * 0.75, tip - dir * h * 0.75 + side * h * 0.85, tip - dir * h * 0.45, tip - dir * h * 0.75 - side * h * 0.85]), ink)
	if m.has("label") and q > 0.5:
		var at := c.sample_baked(l * float(m.get("at", 0.5))) + Vector2(0, wd + 17.0 if m.get("below", false) else -wd - 5.0)
		w.view2d._draw_label(_marks, String(m["label"]), at, 18, col.darkened(0.4), 1.0 / _root.scale.x, w.view2d._font_bold)


func _flame(p: Vector2, q: float) -> void:
	var f := 1.0 + 0.12 * sin(_t * 9.0 + p.x)
	_marks.draw_circle(p, 17.0 * q * f, Color(0.95, 0.45, 0.1, 0.25))
	for e in [[15.0, Color(0.72, 0.16, 0.07)], [10.0, Color(0.93, 0.45, 0.1)], [5.5, Color(0.99, 0.82, 0.35)]]:
		var r := float(e[0]) * q
		if r < 0.5:
			continue
		var pts := PackedVector2Array()
		for i in 13:                          # 물방울 꼴 불꽃
			var an := PI * i / 12.0
			pts.append(p + Vector2(cos(an) * r * 0.62, sin(an) * r * 0.6 + r * 0.3))
		pts.append(p + Vector2(sin(_t * 7.0 + p.x) * r * 0.25, -r * 1.25 * f))
		_marks.draw_colored_polygon(pts, e[1])


func _seal(p: Vector2, ch: String, col: Color, q: float) -> void:
	var r := 15.0 * q
	_marks.draw_circle(p, r + 6.0 + 2.0 * sin(_t * 3.0), Color(col, 0.25))
	_marks.draw_circle(p, r, col)
	_marks.draw_arc(p, r - 2.0, 0.0, TAU, 32, Color(0.98, 0.94, 0.86, 0.85), 1.2, true)
	if q > 0.6:
		var f: Font = w.view2d._font_bold
		_marks.draw_string(f, p + Vector2(-9, 7), ch, HORIZONTAL_ALIGNMENT_CENTER, 18, 18, Color(0.99, 0.96, 0.9))


func close(dur := 0.4) -> void:
	var tw := create_tween()
	for c in get_children():
		if c is CanvasItem:
			tw.parallel().tween_property(c, "modulate:a", 0.0, dur)
	tw.tween_callback(queue_free)


# ------------------------------------------------------------------ 그리기

func _process(dt: float) -> void:
	_t += dt
	_place()
	var u := 1.0 / _root.scale.x
	for k in _armies:
		if (_armies[k] as MarchColumn).visible:
			(_armies[k] as MarchColumn).refresh(u, 4.0, dt)
	for k in _fleets:
		(_fleets[k] as Fleet).refresh(u, dt)
	_ground.queue_redraw()
	_top.queue_redraw()
	_plan_t += dt
	_marks.queue_redraw()


func _draw_ground() -> void:
	# 강물: 물살을 따라 흐르는 붓자국
	var flow: Array = d.get("flow", [])
	if flow.size() > 1:
		for i in 46:
			var q := fposmod(i * 0.618 + _t * 0.012, 1.0) * (flow.size() - 1)
			var k := mini(int(q), flow.size() - 2)
			var a := _v(flow[k])
			var b := _v(flow[k + 1])
			var dir := (b - a).normalized()
			var c := a.lerp(b, q - k) + Vector2(-dir.y, dir.x) * (fposmod(i * 0.377, 1.0) - 0.5) * 150.0
			var al := 0.34 * sin(PI * fposmod(i * 0.23 + _t * 0.16, 1.0))
			var p := PackedVector2Array()
			for s in 7:
				p.append(c + dir * (s - 3) * 4.0 + Vector2(0, sin(s * 1.5 + _t * 1.6 + i) * 1.0))
			_ground.draw_polyline(p, Color(0.93, 0.96, 0.95, al), 1.1, true)
	for k in d.get("camps", {}):
		var q := float(_camps.get(k, 0.0))
		if q <= 0.0:
			continue
		var c: Dictionary = d["camps"][k]
		var tx: Texture2D = _icons[k]
		var wd := float(c["w"]) * q
		var sz := Vector2(wd, wd * tx.get_height() / tx.get_width())
		var at := _v(c["at"])
		if not c.has("faction"):
			_ground.draw_texture_rect(tx, Rect2(at - sz * 0.5, sz), false)
			continue
		var col: Color = w.faction_color(String(c["faction"]))
		_ground.draw_set_transform(at + Vector2(0, sz.y * 0.16), 0.0, Vector2(1.0, 0.5))
		_ground.draw_circle(Vector2.ZERO, wd * 0.56, Color(col, 0.34))
		_ground.draw_arc(Vector2.ZERO, wd * 0.56, 0.0, TAU, 48, Color(col.darkened(0.3), 0.7), 1.6, true)
		_ground.draw_set_transform(Vector2.ZERO)
		_ground.draw_texture_rect(tx, Rect2(at - sz * 0.5, sz), false)
		# 밥 짓는 연기
		for i in 3:
			var s := fposmod(_t * 0.16 + i * 0.33, 1.0)
			_ground.draw_circle(at + Vector2(wd * 0.12 + sin(_t * 0.7 + i) * 2.0 + s * 9.0, -sz.y * 0.2 - s * 34.0), 2.0 + s * 6.0, Color(0.55, 0.52, 0.48, 0.2 * (1.0 - s) * q))


func _draw_top() -> void:
	var u := 1.0 / _root.scale.x
	var big: Font = w.view2d._font_bold
	var g := pow(_look.z, 0.35) * u * get_viewport().get_visible_rect().size.y / 900.0
	for n in d.get("names", []):
		var kind := String(n.get("kind", ""))
		var col := VERMILION if kind == "battle" else (Color(0.16, 0.27, 0.36) if kind == "water" else INK)
		var sz := int(n.get("size", 20))
		w.view2d._draw_label(_top, String(n["text"]), _v(n["at"]), sz, col, g, big)
		w.view2d._draw_label(_top, String(n.get("hanja", "")), _v(n["at"]) + Vector2(0, sz * 0.85) * g, int(sz * 0.6), Color(col, 0.8), g, big)
	var cols := []
	for k in _armies:
		cols.append(_armies[k])
	for k in _fleets:
		cols.append((_fleets[k] as Fleet).flag)
	for a: MarchColumn in cols:
		if a.visible and not a.bare:
			var r := a.flag_rect()
			w.view2d._draw_label(_top, String(a.get_meta("label")), Vector2(r.get_center().x, r.position.y - 4.0 * u), 17, (a.get_meta("col") as Color).darkened(0.55), g, big)


## 함대: 물길을 따라 들어와 강기슭을 따라 늘어선다. chain 이면 배와 배를 쇠사슬로 잇는다.
class Fleet extends Node2D:
	var v: TheaterView
	var m: Dictionary
	var dur := 6.0
	var late := 1.5                    # 마지막 배가 늦게 떠나는 만큼
	var q := 0.0                       # 0 떠나기 전 … 1 모두 닿음
	var chain := 0.0
	var goals: Array[Vector2] = []
	var flag: MarchColumn              # 대장선과 군기
	var _ships: Node2D
	var _t := 0.0
	var _order: Array = []

	func setup(view: TheaterView, data: Dictionary) -> void:
		v = view
		m = data
		dur = float(m.get("dur", 6.0))
		var a := TheaterView._v(m["line"][0])
		var b := TheaterView._v(m["line"][1])
		var dir := (b - a).normalized()
		var n := int(m["count"])
		var rows := int(m.get("rows", 1))
		for r in rows:
			for i in n:
				goals.append(a.lerp(b, i / float(n - 1)) + Vector2(-dir.y, dir.x) * r * float(m.get("gap", 26)))
		_ships = Node2D.new()
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/march_tint.gdshader")
		var col: Color = v.w.faction_color(String(m["faction"]))
		mat.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
		_ships.material = mat
		_ships.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_ships.draw.connect(_draw_ships)
		add_child(_ships)
		var lead := m.duplicate()
		lead["rows"] = 0
		lead["water"] = true
		lead["path"] = [m["line"][0], m["line"][1]]      # 자리는 refresh 가 옮긴다
		flag = v._column(lead)
		flag.get_parent().remove_child(flag)
		add_child(flag)
		visible = false

	func go() -> void:
		visible = true
		flag.visible = true
		flag.moving = true
		var tw := create_tween()
		tw.tween_property(self, "q", 1.0, dur + late)
		tw.tween_property(flag, "moving", false, 0.0)
		if m.get("chain", false):
			tw.tween_callback(func(): Sfx.play("equip"))
			tw.tween_property(self, "chain", 1.0, 1.2)

	func arrive() -> void:
		visible = true
		flag.visible = true
		flag.moving = false
		q = 1.0
		chain = 1.0

	## 배 i 의 [자리, 방향, 움직이는가]
	func _ship(i: int) -> Array:
		var lag := late * (1.0 - float(i % int(m["count"])) / float(m["count"])) if _forward() else late * float(i % int(m["count"])) / float(m["count"])
		var p := clampf((q * (dur + late) - lag) / dur, 0.0, 1.0)
		p = 1.0 - pow(1.0 - p, 2.0)
		var g := goals[i]
		var mid := TheaterView._v(m["via"]) + (g - goals[goals.size() / 2]) * 0.35
		var s := TheaterView._v(m["from"]) + (g - goals[goals.size() / 2]) * 0.3
		var at := s.lerp(mid, p).lerp(mid.lerp(g, p), p)
		var dir := ((mid - s) * (1.0 - p) + (g - mid) * p).normalized()
		var line := (TheaterView._v(m["line"][1]) - TheaterView._v(m["line"][0])).normalized() * (1.0 if _forward() else -1.0)
		dir = dir.lerp(line, smoothstep(0.7, 1.0, p)).normalized()
		return [at + Vector2(0, sin(_t * 1.3 + i * 1.7) * 0.6), dir, p < 1.0]

	func _forward() -> bool:
		return float(m["from"][0]) < float(m["line"][0][0])

	func refresh(u: float, dt: float) -> void:
		if not visible:
			return
		_t += dt
		var k := int(m["count"]) / 2
		var s := _ship(k)
		var dir: Vector2 = s[1]
		flag.pts = PackedVector2Array([s[0] - dir * 50.0, s[0]])      # 대장선은 줄 한가운데
		flag.cum = PackedFloat32Array([0.0, 50.0])
		flag.water = PackedByteArray([1, 1])
		flag.length = 50.0
		flag.head = 50.0
		flag.refresh(u, 4.0, dt)
		queue_redraw()
		_ships.queue_redraw()

	func _draw() -> void:
		# 지나온 물결
		for i in goals.size():
			var s := _ship(i)
			if s[2]:
				for k in 2:
					var r := fposmod(_t * 0.9 + k * 0.5 + i * 0.3, 1.0)
					draw_arc(s[0] - s[1] * (6.0 + r * 16.0), 4.0 + r * 9.0, PI * 0.1, PI * 0.9, 10, Color(0.95, 0.98, 0.97, 0.5 * (1.0 - r)), 1.0, true)
		# 쇠사슬
		if m.get("chain", false) and chain > 0.0:
			var n := int(m["count"])
			for i in goals.size():
				for j in [i + 1 if i % n < n - 1 else -1, i + n if i + n < goals.size() else -1]:
					if j < 0:
						continue
					var a: Vector2 = _ship(i)[0] - Vector2(0, 3)
					var b: Vector2 = _ship(j)[0] - Vector2(0, 3)
					for k in 9:
						if k / 9.0 < chain:
							var c := a.lerp(b, (k + 0.5) / 9.0) + Vector2(0, sin(PI * (k + 0.5) / 9.0) * 4.0)
							draw_arc(c, 1.9, 0.0, TAU, 8, Color(0.13, 0.12, 0.12, 0.95), 1.1, true)

	func _draw_ships() -> void:
		var tx := MarchColumn.tex("boat")
		var big := int(m["count"]) / 2
		var l := range(goals.size()).map(func(i): return [i, _ship(i)])
		l.sort_custom(func(a, b): return a[1][0].y < b[1][0].y)
		for e in l:
			if e[0] == big:
				continue
			MarchColumn.stamp(_ships, tx, e[1][0], e[1][1], v.body * 2.5, int(fposmod(_t * 0.45 * 8.0 + e[0] * 3, 8.0)), 0.66, 1.0)
