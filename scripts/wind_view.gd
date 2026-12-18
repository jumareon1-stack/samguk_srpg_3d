class_name WindView
extends HBoxContainer
## 전투 HUD의 바람 표시: 화면에 보이는 방향 그대로 가리키는 먹 화살표(시점을 돌리면 함께 돈다)와 이름·세기·예고.

var wind: Wind
var pivot: Node3D
var _dial: Control
var _l: Label
var _ang := 0.0


func setup(w: Wind, camera_pivot: Node3D) -> void:
	wind = w
	pivot = camera_pivot
	add_theme_constant_override("separation", 8)
	tooltip_text = "불은 화살표 쪽으로 잘 번지고, 거스르는 쪽으로는 거의 번지지 않는다. 강풍에는 불씨가 한 칸을 건너뛴다."
	_dial = Control.new()
	_dial.custom_minimum_size = Vector2(34, 34)
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.draw.connect(_draw_dial)
	add_child(_dial)
	_l = InkUI.label("", 15, InkUI.INK)
	_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_l)
	refresh()


func refresh() -> void:
	if wind == null:
		return
	var n := wind.notice()
	_l.text = wind.label() + ("" if n == "" else "\n" + n)
	_l.add_theme_font_size_override("font_size", 15 if n == "" else 13)
	_l.add_theme_color_override("font_color", InkUI.RED if wind.strength() == 2 else InkUI.INK)
	_dial.queue_redraw()


## 바람이 부는 쪽의 화면 각도 (오른쪽 = 0, 아래 = +).
static func screen_angle(to: Vector2i, yaw: float) -> float:
	var v := Basis(Vector3.UP, yaw).inverse() * Vector3(to.x, 0, to.y)
	return atan2(v.z, v.x)


func _process(_d: float) -> void:
	if wind == null or pivot == null:
		return
	var a := screen_angle(wind.to(), pivot.rotation.y)
	if absf(angle_difference(a, _ang)) > 0.005:
		_ang = a
		_dial.queue_redraw()


func _draw_dial() -> void:
	var c := _dial.size * 0.5
	_dial.draw_arc(c, 15.5, 0, TAU, 40, Color(InkUI.INK_SOFT, 0.55), 1.2, true)
	var s := wind.strength()
	if s == 0:
		_dial.draw_circle(c, 3.0, InkUI.INK_SOFT)
		return
	var col: Color = InkUI.RED if s == 2 else InkUI.INK
	var f := Vector2.from_angle(_ang)
	var p := f.orthogonal()
	var w := 4.2 if s == 2 else 2.8
	_dial.draw_line(c - f * 11.0, c + f * 5.0, col, w, true)
	_dial.draw_colored_polygon(PackedVector2Array([c + f * 14.0, c + f * 3.0 + p * 6.5, c + f * 3.0 - p * 6.5]), col)
