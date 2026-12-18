class_name MarchColumn
extends Node2D
## 2D 고지도 위를 걷는 군대: 장수가 앞서고 병사 세 줄이 길을 따라 걷는다. 물길(강·바다)에서는 배로 바뀐다.
## world_view_2d.gd 가 만들고 refresh() 로 카메라 배율을 알려 준다. 그림: assets/world/2d/march (tools/world/bake_march.gd)
## 멀리서 보면(전국도) 병사는 사라지고 군기와 장수 얼굴만 남는다.

const DIR := "res://assets/world/2d/march/"
const CELL := 128.0
const FRAMES := 8
const FOOT := 0.84                  # 칸 안에서 발이 닿는 높이
const SIZE := {"hero_foot": 1.08, "hero_fan": 1.08, "hero_horse": 1.4, "hero_halberd": 1.4, "cavalry": 1.3, "tiger_cav": 1.3,
	"xiliang_cav": 1.3, "baima": 1.3, "supply": 1.4, "boat": 1.7, "warship": 2.3}
## 병종을 적지 않은 행군의 장수 그림과 대열 (troop -> 장수, 줄 수)
const LEAD := {"cavalry": "hero_horse", "tiger_cav": "hero_horse", "xiliang_cav": "hero_horse", "baima": "hero_horse"}
const ROWS := {"s": 3, "m": 6, "l": 10}
const SHOW_AT := 1.7                # 이 배율부터 병사가 보이기 시작한다

enum { LAND, SEA, BOTH }

static var _tex := {}

var col := Color.GRAY
var pts := PackedVector2Array()     # 길 (지도 노드 단위)
var cum := PackedFloat32Array()     # 길 시작부터의 거리
var water := PackedByteArray()      # 구간 i (점 i → i+1) 가 물길인가
var length := 0.0
var head := 0.0                     # 앞장선 장수가 간 거리
var moving := false
var troop := "spear"
var lead := "hero_horse"
var ship := "warship"
var rows := 4
var faces: Array[Texture2D] = []
var carts := false
var px := 30.0                      # 병사 키의 화면 픽셀
var u := 1.0                        # 화면 1픽셀 = 노드 단위
var body := 0.0                     # > 0: 병사 키를 노드 단위로 못박는다 (전역도)
var form_at := Vector2.ZERO         # 대형: 도착한 뒤 이 자리에 form_face 를 보고 늘어선다
var form_face := Vector2.DOWN
var form_cols := 6
var bare := false                   # 군기 없이 걷는 무리 (앞 군대에 딸린 줄)
var formed := 0.0                   # 0 행군 줄 … 1 대형
var alpha := 1.0                    # 병사의 진하기 (전국도에서는 0)
var _body: Node2D                   # 세력 색 셰이더가 걸린 병사들
var _t := 0.0
var _dust: Array = []               # [자리, 나이, 물결인가]
var _last_dust := 0.0


static func tex(id: String) -> Texture2D:
	if not _tex.has(id):
		var p := DIR + id + ".png"
		_tex[id] = load(p) if ResourceLoader.exists(p) else null
	return _tex[id]


## m: 이야기 단계의 march ({troop, size, who, carts …}), path: 노드 단위의 길, wet: 구간별 물길 여부
func setup(m: Dictionary, path: PackedVector2Array, wet: PackedByteArray, colour: Color) -> void:
	col = colour
	troop = String(m.get("troop", "spear"))
	if tex(troop) == null:
		troop = "spear"
	bare = m.get("bare", false)
	lead = troop if bare else String(m.get("lead", LEAD.get(troop, "hero_horse")))
	ship = String(m.get("ship", "warship"))
	rows = int(m.get("rows", ROWS.get(String(m.get("size", "m")), 6)))
	carts = bool(m.get("carts", false))
	var who: Variant = m.get("who", [])
	for nm in (who if who is Array else [who]):
		var f := Portraits.face_for(String(nm))
		if f:
			faces.append(f)
	_body = Node2D.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/march_tint.gdshader")
	mat.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	_body.material = mat
	_body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_body.show_behind_parent = true             # 군기와 얼굴은 병사 위에
	_body.draw.connect(_draw_body)
	add_child(_body)
	pts = _round(path, wet)
	cum = PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	length = cum[cum.size() - 1] if pts.size() > 1 else 0.0


## 꺾이는 곳을 둥글려 대열이 부드럽게 돈다.
func _round(p: PackedVector2Array, wet: PackedByteArray) -> PackedVector2Array:
	var out := PackedVector2Array()
	water = PackedByteArray()
	for i in p.size():
		if i == 0 or i == p.size() - 1:
			out.append(p[i])
			water.append(wet[mini(i, wet.size() - 1)] if not wet.is_empty() else 0)
			continue
		var a := p[i - 1]
		var b := p[i + 1]
		var r := minf(minf(p[i].distance_to(a), p[i].distance_to(b)) * 0.4, 40.0)
		var s := p[i].move_toward(a, r)
		var e := p[i].move_toward(b, r)
		for k in 5:
			var q := k / 4.0
			out.append(s.lerp(p[i], q).lerp(p[i].lerp(e, q), q))
			water.append(wet[i - 1] if k < 2 else wet[mini(i, wet.size() - 1)])
	return out


## 거리 d 의 자리, 방향, 물길 여부
func at(d: float) -> Array:
	if pts.size() < 2:
		return [pts[0] if pts.size() == 1 else Vector2.ZERO, Vector2.DOWN, false]
	d = clampf(d, 0.0, length)
	var i := clampi(cum.bsearch(d) - 1, 0, pts.size() - 2)
	var seg := cum[i + 1] - cum[i]
	var q := (d - cum[i]) / seg if seg > 0.001 else 0.0
	return [pts[i].lerp(pts[i + 1], q), (pts[i + 1] - pts[i]).normalized(), water[i] == 1]


func head_pos() -> Vector2:
	return at(head)[0]


## 카메라 배율이 바뀔 때마다: unit 화면 1픽셀의 노드 단위, z 배율(1 = 전국도)
func refresh(unit: float, z: float, dt: float) -> void:
	u = unit
	px = clampf(13.5 * pow(z, 0.75), 14.0, 78.0)
	alpha = clampf((z - SHOW_AT + 0.3) / 0.4, 0.0, 1.0)
	if body > 0.0:
		px = body / unit
		alpha = 1.0
	_t += dt
	position = Vector2.ZERO
	for d in _dust:
		d[1] += dt
	_dust = _dust.filter(func(d): return d[1] < 1.1)
	if moving and alpha > 0.0 and _t - _last_dust > 0.09:
		_last_dust = _t
		var back := at(maxf(0.0, head - randf() * _gap() * rows))
		_dust.append([back[0] + Vector2(randf_range(-0.2, 0.2), randf_range(-0.05, 0.1)) * px * u, 0.0, back[2]])
	queue_redraw()
	_body.queue_redraw()


func _gap() -> float:
	return px * u * (0.62 if not LEAD.has(troop) else 0.95)


## [거리 뒤로, 옆으로, 그림, 걸음 차이, 다니는 곳]
func _figures() -> Array:
	var g := _gap()
	var out := [[0.0, 0.0, lead, 0.0, BOTH]]
	var mob := troop in ["civilian", "peasant"]         # 백성과 민병은 줄이 흐트러진다
	var first := px * u * 0.75
	for r in rows:
		for s in 3:
			var n := r * 3 + s
			var j := Vector2(sin(n * 12.9), cos(n * 7.7)) * (0.3 if mob else 0.06)
			out.append([first + g * (r + j.x), px * u * ((s - 1.0) * 0.46 + j.y * 0.6), troop, 0.13 * r + fposmod(n * 0.37, 1.0) * (1.0 if mob else 0.12), LAND])
	for k in ceili(rows / 3.0):                       # 물길에서는 세 줄이 배 한 척에 탄다
		out.append([px * u * (3.0 + 2.5 * k), px * u * (0.4 if k % 2 == 0 else -0.4), "boat", 0.31 * k, SEA])
	if carts:
		for k in 2:
			out.append([first + g * (rows - 0.3) + px * u * (1.0 + k * 1.5), 0.0, "supply", 0.5 * k, LAND])
	return out


func _draw_body() -> void:
	if alpha <= 0.0:
		return
	var list := []
	var n := -1
	for f in _figures():
		n += 1
		var d: float = head - f[0]
		if d < 0.0 and not (head <= 0.0 and f[0] == 0.0):      # 아직 성문을 나서지 않았다
			continue
		var w := at(d)
		var wet: bool = w[2]
		if f[4] != BOTH and wet != (f[4] == SEA):
			continue
		var dir: Vector2 = w[1]
		var side := Vector2(-dir.y, dir.x * 0.7) * float(f[1])
		if formed > 0.0 and not wet:
			var from: Vector2 = w[0] + side
			var to := _lead_at() if n == 0 else _form_pos(n - 1)
			var go := to - from
			dir = form_face if formed > 0.9 or go.length() < 4.0 else go.normalized()
			w[0] = from.lerp(to, formed)
			side = Vector2.ZERO
		list.append([w[0] + side, dir, ship if wet and f[4] == BOTH else f[2], f[3]])
	list.sort_custom(func(a, b): return a[0].y < b[0].y)
	for L in list:
		var t := tex(L[2])
		if t == null:
			continue
		var dir: Vector2 = L[1]
		var speed := 1.25 if not L[2] in ["boat", "warship"] else 0.45
		var fr := int(fposmod((_t * speed + float(L[3])) * FRAMES, FRAMES)) if moving or speed < 1.0 else 0
		var s := px * 1.55 * float(SIZE.get(L[2], 1.0)) * u
		if speed > 1.0:
			_body.draw_set_transform(L[0], 0.0, Vector2(1.0, 0.4))
			_body.draw_circle(Vector2.ZERO, s * 0.17, Color(0.1, 0.08, 0.05, 0.28 * alpha))
			_body.draw_set_transform(Vector2.ZERO)
		stamp(_body, t, L[0], dir, s, fr, FOOT if speed > 1.0 else 0.66, alpha)


## 그림 한 칸을 발 자리 at 에 찍는다 (방향 dir, 크기 s)
static func stamp(on: Node2D, t: Texture2D, where: Vector2, dir: Vector2, s: float, fr: int, foot: float, a: float) -> void:
	var ang := fposmod(atan2(absf(dir.x), dir.y / 0.7), TAU)      # 0 = 남, PI/2 = 동, PI = 북 (눌린 지도 각도를 편다)
	var row := clampi(int(round(ang / (PI / 4.0))), 0, 4)
	var r := Rect2(where + Vector2(-s * 0.5, -s * foot), Vector2(s, s))
	if dir.x < 0.0 and row != 0 and row != 4:
		r.size.x = -r.size.x          # 폭이 음수면 제자리에서 뒤집힌다
	on.draw_texture_rect_region(t, r, Rect2(fr * CELL, row * CELL, CELL, CELL), Color(1, 1, 1, a))


## 대형에서 장수가 서는 자리 (맨 앞 가운데)
func _lead_at() -> Vector2:
	return form_at + form_face * Vector2(1.0, 0.7) * px * u * 1.0


## 대형에서 병사 n 의 자리: 앞에서부터 form_cols 명씩
func _form_pos(n: int) -> Vector2:
	var total := rows * 3
	var r := n / form_cols
	var in_row := mini(form_cols, total - r * form_cols)
	var right := Vector2(-form_face.y, form_face.x * 0.7)
	return form_at + right * (n % form_cols - (in_row - 1) * 0.5) * px * u * 0.62 - form_face * Vector2(1.0, 0.7) * r * px * u * 0.72


## 군기와 얼굴이 차지하는 자리 (지명이 피한다)
func flag_rect() -> Rect2:
	var s := _flag_s()
	var b := _flag_base()
	return Rect2(b + Vector2(-34, -84) * s, Vector2(92, 60) * s)


func _flag_s() -> float:
	return clampf(0.5 + px * 0.007, 0.6, 0.95) * u if body <= 0.0 else clampf(0.5 + px * 0.007, 0.6, 1.1) * u


## 군기를 꽂는 자리: 병사가 보이면 장수 머리 위, 멀리서는 길 위
func _flag_base() -> Vector2:
	var w := at(head)
	if formed > 0.0:
		w[0] = (w[0] as Vector2).lerp(_lead_at(), formed)
	var up := px * 1.55 * (float(SIZE.get(lead, 1.0)) * 0.5 if not w[2] else float(SIZE.get(ship, 1.0)) * 0.3)
	return w[0] - Vector2(0, up * u * alpha)


func _draw() -> void:
	# 흙먼지와 물결
	for d in _dust:
		var q: float = d[1] / 1.1
		if d[2]:
			draw_arc(d[0], px * u * (0.15 + 0.5 * q), PI * 0.1, PI * 0.9, 10, Color(0.95, 0.97, 0.95, 0.5 * (1.0 - q) * alpha), 1.6 * u, true)
		else:
			draw_circle(d[0] - Vector2(0, px * u * 0.22 * q), px * u * (0.07 + 0.17 * q), Color(0.63, 0.53, 0.38, 0.34 * (1.0 - q) * alpha))
	if bare:
		queue_redraw()
		_body.queue_redraw()
		return
	var s := _flag_s()
	var b := _flag_base()
	draw_set_transform(b, 0.0, Vector2.ONE * s)
	# 깃대와 펄럭이는 군기
	draw_line(Vector2(0, 2), Vector2(0, -78), Color(0.3, 0.2, 0.12), 3.6, true)
	draw_circle(Vector2(0, -80), 3.4, Color(0.75, 0.6, 0.3))
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var amp := 2.6 if moving else 1.2
	for i in 9:
		var x := 2.0 + 6.0 * i
		var wv := sin(_t * (7.0 if moving else 3.0) - i * 0.75) * amp * i / 8.0
		top.append(Vector2(x, -76 + wv + i * 0.4))
		bot.append(Vector2(x - (5.0 if i == 8 else 0.0), -43 + wv - i * 0.3))
	var cloth := top.duplicate()
	for i in range(8, -1, -1):
		cloth.append(bot[i])
	draw_colored_polygon(cloth, col)
	cloth.append(cloth[0])
	draw_polyline(cloth, col.darkened(0.45), 1.8, true)
	draw_set_transform(Vector2.ZERO)
	if has_meta("hanja"):
		var fnt: Font = get_meta("font")
		var hz := String(get_meta("hanja"))
		var fs := 23 if hz.length() == 1 else 17
		var tw := fnt.get_string_size(hz, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_set_transform(b, 0.0, Vector2.ONE * s)
		draw_string(fnt, Vector2(26 - tw * 0.5, -60 + fs * 0.35), hz, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.98, 0.95, 0.86))
	# 이끄는 장수의 얼굴
	draw_set_transform(b, 0.0, Vector2.ONE * s)
	for i in range(faces.size() - 1, -1, -1):
		var c := Vector2(-18 - 22 * i, -60)
		draw_circle(c, 18.5, col.darkened(0.25))
		draw_texture_rect(faces[i], Rect2(c - Vector2(16.5, 16.5), Vector2(33, 33)), false)
	draw_set_transform(Vector2.ZERO)
