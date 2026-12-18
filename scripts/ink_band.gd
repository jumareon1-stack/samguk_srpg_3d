class_name InkBand
extends Control
## 마른 붓으로 한 번 그은 먹띠 (그림 파일 없이 그린다). 글 뒤에 깔려면 글 라벨의 자식으로 넣고 show_behind_parent.
##   InkBand.behind(label, Vector2(80, 14))  — 라벨보다 사방으로 그만큼 크게 깔린다

var color := Color(0.1, 0.08, 0.06, 0.86)
var ragged := 70.0               # 양 끝이 흩어지는 폭
var seed_n := 3


static func behind(c: Control, grow := Vector2(80, 14), col := Color(0.1, 0.08, 0.06, 0.86)) -> InkBand:
	var b := InkBand.new()
	b.color = col
	b.show_behind_parent = true
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.offset_left = -grow.x
	b.offset_right = grow.x
	b.offset_top = -grow.y
	b.offset_bottom = grow.y
	c.add_child(b)
	return b


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_n
	var h := 3.0
	var rows := int(ceilf(size.y / h))
	var edge := minf(ragged, size.x * 0.3)
	var wl := 0.5
	var wr := 0.5
	for i in rows:
		var t := absf((i + 0.5) / rows - 0.5) * 2.0          # 0 가운데 … 1 가장자리
		wl = clampf(wl + r.randf_range(-0.28, 0.28), 0.0, 1.0)
		wr = clampf(wr + r.randf_range(-0.28, 0.28), 0.0, 1.0)
		var x0 := edge * wl * (0.35 + 0.65 * t)
		var x1 := size.x - edge * wr * (0.35 + 0.65 * t)
		var a := color.a * (1.0 if t < 0.82 else lerpf(1.0, 0.25, (t - 0.82) / 0.18))
		var c := Color(color.r, color.g, color.b, a)
		var clear := Color(c.r, c.g, c.b, 0.0)
		var y := i * h
		var f := edge * 0.55
		draw_polygon(PackedVector2Array([Vector2(x0, y), Vector2(x0 + f, y), Vector2(x0 + f, y + h), Vector2(x0, y + h)]), PackedColorArray([clear, c, c, clear]))
		draw_rect(Rect2(x0 + f, y, maxf(0.0, x1 - x0 - f * 2.0), h), c)
		draw_polygon(PackedVector2Array([Vector2(x1 - f, y), Vector2(x1, y), Vector2(x1, y + h), Vector2(x1 - f, y + h)]), PackedColorArray([c, clear, clear, c]))
