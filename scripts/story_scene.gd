class_name StoryScene
extends CanvasLayer
## 삽화 나레이션: 한 장의 그림을 화면 가득 깔고(천천히 다가가는 켄 번스) 그 위에 나레이션 줄을 차례로 띄운다.
##   월드맵 장 연출 단계 {"scene": "res://assets/story/liubei/ch01_intro/scene_01.png", "lines": ["…", "…"]}
##   클릭·Space 다음 줄, Esc 건너뛰기. 그림 파일이 없으면 그림 없이 먹빛 바탕에 줄만 보인다.

signal finished

var _img: TextureRect
var _text: Label
var _dim: ColorRect
var _skip := false
var _next := false


static func play(host: Node, image: String, lines: Array, auto := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var s := StoryScene.new()
	s.layer = 45
	host.add_child(s)
	await s._run(image, lines, auto)
	s.queue_free()


func _run(image: String, lines: Array, auto: bool) -> void:
	var vs := get_viewport().get_visible_rect().size
	_dim = ColorRect.new()
	_dim.color = Color(0.09, 0.08, 0.07, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	var tex: Texture2D = ComicBookViewer._tex(image) if image != "" else null
	if tex:
		_img = TextureRect.new()
		_img.texture = tex
		_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_img.size = vs
		_img.pivot_offset = vs * 0.5
		_img.modulate.a = 0.0
		add_child(_img)
	var band := InkBand.new()                       # 글 밑 먹띠
	band.color = Color(0.07, 0.055, 0.045, 0.8)
	band.ragged = 260.0
	band.size = Vector2(vs.x * 0.9, 130)
	band.position = Vector2(vs.x * 0.05, vs.y - 180)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	_text = Label.new()
	_text.size = Vector2(vs.x * 0.74, 150)
	_text.position = Vector2(vs.x * 0.13, vs.y - 190)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 30)
	_text.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	var f := load("res://assets/world/2d/fonts/NotoSerifKR-VF.ttf")
	if f:
		_text.add_theme_font_override("font", f)
	_text.modulate.a = 0.0
	add_child(_text)
	var tw := create_tween()
	tw.tween_property(_dim, "color:a", 1.0, 0.5)
	if _img:
		tw.parallel().tween_property(_img, "modulate:a", 1.0, 0.9)
		var total := 3.0 + 3.5 * lines.size()
		create_tween().tween_property(_img, "scale", Vector2(1.08, 1.08), total).set_trans(Tween.TRANS_SINE)
	await tw.finished
	for l in lines:
		if _skip:
			break
		_text.text = String(l)
		var t1 := create_tween()
		t1.tween_property(_text, "modulate:a", 1.0, 0.45)
		await t1.finished
		_next = false
		var waited := 0.0
		var limit := 1.5 + String(l).length() * 0.06
		while not _next and not _skip and (not auto or waited < limit):
			await get_tree().process_frame
			waited += get_process_delta_time()
		var t2 := create_tween()
		t2.tween_property(_text, "modulate:a", 0.0, 0.3)
		await t2.finished
	var out := create_tween()
	out.tween_property(_dim, "color:a", 0.0, 0.5)
	if _img:
		out.parallel().tween_property(_img, "modulate:a", 0.0, 0.5)
	await out.finished
	finished.emit()


func skip() -> void:
	_skip = true


func _input(e: InputEvent) -> void:
	if StorySkip.over(e):
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			_skip = true
		elif e.keycode == KEY_S:
			StorySkip.press()
		elif e.keycode in [KEY_SPACE, KEY_ENTER, KEY_RIGHT]:
			_next = true
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_next = true
		get_viewport().set_input_as_handled()
