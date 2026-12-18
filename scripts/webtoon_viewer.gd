class_name WebtoonViewer
extends CanvasLayer
## 웹툰 연출: 폴더의 page_*.png 를 세로로 이어 붙여 천천히 내려 보여 준다 (예: 호뢰관 삼영전 일기토).
##   휠·드래그·↑↓ 로 스크롤, Space·클릭 으로 다음 페이지, Esc·S 로 건너뛰기, 끝까지 내려가 한 번 더 누르면 닫힌다.
## 쓰는 곳: Withdraw (맵 유닛 "withdraw": {"story": "res://assets/story/hulao_duel"}) — 자동 전투·헤드리스에서는 건너뛴다.
## 같은 이야기는 한 번만: Campaign 이 있으면 seen_stories 에 적고, 다시 하면 보이지 않는다 (--story=always 로 항상).

signal finished

const PAGE_W := 760.0            # 화면에 보이는 페이지 너비 (px)
const AUTO_SPEED := 70.0         # 자동 스크롤 속도 (px/s) — 사용자가 손대면 멈춘다

var _dim: ColorRect
var _scroll: ScrollContainer
var _box: VBoxContainer
var _top_pad: Control
var _end_pad: Control
var _rects: Array[TextureRect] = []
var _mats: Array[ShaderMaterial] = []
var _page_textures: Array[Texture2D] = []
var _tops: Array[float] = []
var _auto := true
var _done := false
var _scroll_f := 0.0
var _scroll_tw: Tween
var _dragging := false
var _drag_moved := false
var _drag_last_y := 0.0
var _hint: Label
var _hint_box: PanelContainer
var _style_btn: Button


## Show the story folder and wait until the player closes it. Returns immediately when it shouldn't play.
static func play(host: Node, folder: String, id := "", pages: Array = []) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var always := String(args.get("story", "")) == "always"
	if args.has("autoplay") and not always:
		return
	var key := id if id != "" else folder.get_file()
	if pages.size() == 2:
		key += "#%d-%d" % [int(pages[0]), int(pages[1])]
	var cpn: Node = host.get_tree().root.get_node_or_null("Campaign") if host.is_inside_tree() else null
	if cpn and cpn.get("seen_stories") is Array and key in cpn.seen_stories and not always:
		return
	var info := StoryStyle.list_pages(folder, false)
	var dir := String(info["dir"])
	var is_scroll_root := (dir == folder)
	var loaded := _pages_slice(folder, pages)
	if loaded.is_empty():
		return
	var v := WebtoonViewer.new()
	v.layer = 50
	host.add_child(v)
	v._build(loaded, is_scroll_root)
	if not StorySkip.active():
		StorySkip.open(v, "건너뛰기 ≫ (Esc)", v._close)
	await v.finished
	v.queue_free()
	if cpn and cpn.get("seen_stories") is Array and not key in cpn.seen_stories:
		cpn.seen_stories.append(key)


static func _pages(folder: String) -> Array[Texture2D]:
	return _pages_slice(folder, [])


static func _pages_slice(folder: String, pages: Array) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var info := StoryStyle.list_pages(folder, false)
	var dir := String(info["dir"])
	if dir == "":
		return out
	var names: Array[String] = []
	names.assign(info["names"])
	if pages.size() == 2:
		names = names.slice(maxi(int(pages[0]) - 1, 0), int(pages[1]))
	for n in names:
		var t := StoryStyle.load_tex(dir.path_join(n))
		if t:
			out.append(t)
	return out


func _build(pages: Array[Texture2D], is_scroll_root := false) -> void:
	_page_textures = pages
	_rects.clear()
	_mats.clear()
	_dim = ColorRect.new()
	_dim.color = Color(0.08, 0.07, 0.06, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	create_tween().tween_property(_dim, "color:a", 0.92, 0.4)
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.modulate.a = 0.0
	add_child(_scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(center)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 0)
	center.add_child(_box)
	_top_pad = Control.new()
	_top_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_top_pad)
	for i in pages.size():
		var t := pages[i]
		var r := TextureRect.new()
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var top_prot := 0.13 if (is_scroll_root and i == 0) else 0.0
		_mats.append(StoryStyle.apply(r, true, top_prot))
		_rects.append(r)
		_box.add_child(r)
	_end_pad = Control.new()
	_end_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_end_pad)
	_hint_box = PanelContainer.new()
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.add_theme_stylebox_override("panel", InkUI.box(Color(0.08, 0.07, 0.06, 0.78), Color(0.93, 0.89, 0.8, 0.28), 1, 6, 8))
	_hint_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_box.offset_top = -54
	_hint_box.offset_bottom = -14
	add_child(_hint_box)
	_hint = Label.new()
	_hint.text = "휠·드래그·↑↓ 스크롤   Space·클릭 다음 장   P 화풍 전환   Esc 건너뛰기"
	_hint.add_theme_font_override("font", InkUI.font())
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 0.96))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.add_child(_hint)
	_style_btn = StoryStyle.make_toggle_button(self, _toggle_pixel)
	_style_btn.modulate.a = 0.0
	_layout()
	get_viewport().size_changed.connect(_layout)
	var tw := create_tween()
	tw.tween_property(_scroll, "modulate:a", 1.0, 0.5)
	tw.parallel().tween_property(_style_btn, "modulate:a", 1.0, 0.5)


func _layout() -> void:
	if not is_instance_valid(_box):
		return
	var vs := get_viewport().get_visible_rect().size
	var page_w := minf(PAGE_W, vs.x * 0.92)
	_top_pad.custom_minimum_size = Vector2(page_w, vs.y * 0.15)
	_tops.clear()
	var y := vs.y * 0.15
	for i in _rects.size():
		var t := _page_textures[i]
		var h := page_w * float(t.get_height()) / maxf(1.0, t.get_width())
		_rects[i].custom_minimum_size = Vector2(page_w, h)
		if i < _mats.size() and _mats[i] != null:
			_mats[i].set_shader_parameter("display_size", Vector2(page_w, h))
		_tops.append(y)
		y += h
	_end_pad.custom_minimum_size = Vector2(page_w, vs.y * 0.4)


func _toggle_pixel() -> void:
	StoryStyle.cycle_mode()
	StoryStyle.update_toggle_button(_style_btn)
	for m in _mats:
		StoryStyle.sync_material(m, true)


func _stop_scroll_tween() -> void:
	if _scroll_tw and _scroll_tw.is_running():
		_scroll_tw.kill()


func _process(delta: float) -> void:
	if _done or _scroll == null or _hint == null:
		return
	if _auto:
		_scroll_f += AUTO_SPEED * delta
		_scroll.scroll_vertical = int(_scroll_f)
	if _at_end():
		_hint.text = "Space·클릭 닫기   P 화풍 전환   Esc 건너뛰기"
	else:
		_hint.text = "휠·드래그·↑↓ 스크롤   Space·클릭 다음 장   P 화풍 전환   Esc 건너뛰기"


func _at_end() -> bool:
	var bar := _scroll.get_v_scroll_bar()
	return _scroll.scroll_vertical >= bar.max_value - bar.page - 2


func _next_page() -> void:
	if _at_end():
		_close()
		return
	_auto = false
	_stop_scroll_tween()
	Sfx.play("page", -3.0)
	var cur := float(_scroll.scroll_vertical)
	var target := int(_scroll.get_v_scroll_bar().max_value)
	for t in _tops:
		if t > cur + 40:
			target = int(t - 20)
			break
	_scroll_tw = create_tween()
	_scroll_tw.tween_property(_scroll, "scroll_vertical", target, 0.45).set_trans(Tween.TRANS_SINE)
	_scroll_tw.finished.connect(func(): _scroll_f = float(_scroll.scroll_vertical))


func skip() -> void:
	_close()


func _input(e: InputEvent) -> void:
	if _done or StorySkip.over(e) or StoryStyle.over(_style_btn, e):
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				_close()
			KEY_S:
				StorySkip.press()
			KEY_P:
				_toggle_pixel()
			KEY_SPACE, KEY_ENTER, KEY_RIGHT, KEY_PAGEDOWN:
				_next_page()
			KEY_DOWN:
				_auto = false
				_stop_scroll_tween()
				_scroll.scroll_vertical += 160
				_scroll_f = float(_scroll.scroll_vertical)
			KEY_UP:
				_auto = false
				_stop_scroll_tween()
				_scroll.scroll_vertical -= 160
				_scroll_f = float(_scroll.scroll_vertical)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_dragging = true
				_drag_moved = false
				_drag_last_y = e.position.y
			elif _dragging:
				_dragging = false
				if not _drag_moved:
					_next_page()
			get_viewport().set_input_as_handled()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			_auto = false
			_stop_scroll_tween()
			call_deferred("_sync_scroll_f")
			return                                   # ScrollContainer 가 휠을 처리
	elif e is InputEventMouseMotion and _dragging:
		var mm := e as InputEventMouseMotion
		var dy: float = _drag_last_y - mm.position.y
		if absf(dy) > 2.0 or _drag_moved:
			_drag_moved = true
			_auto = false
			_stop_scroll_tween()
			_scroll.scroll_vertical += int(round(dy))
			_scroll_f = float(_scroll.scroll_vertical)
			_drag_last_y = mm.position.y
			get_viewport().set_input_as_handled()


func _sync_scroll_f() -> void:
	if is_instance_valid(_scroll):
		_scroll_f = float(_scroll.scroll_vertical)


func _close() -> void:
	if _done:
		return
	_done = true
	_stop_scroll_tween()
	var tw := create_tween()
	tw.tween_property(_scroll, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(_dim, "color:a", 0.0, 0.3)
	if is_instance_valid(_hint_box):
		tw.parallel().tween_property(_hint_box, "modulate:a", 0.0, 0.3)
	if is_instance_valid(_style_btn):
		tw.parallel().tween_property(_style_btn, "modulate:a", 0.0, 0.3)
	await tw.finished
	finished.emit()
