class_name WebtoonViewer
extends CanvasLayer
## 웹툰 연출: 폴더의 page_*.png 를 세로로 이어 붙여 천천히 내려 보여 준다 (예: 호뢰관 삼영전 일기토).
##   휠·드래그·↑↓ 로 스크롤, Space·클릭 으로 다음 페이지, Esc·S 로 건너뛰기, 끝까지 내려가 한 번 더 누르면 닫힌다.
## 쓰는 곳: Withdraw (맵 유닛 "withdraw": {"story": "res://assets/story/hulao_duel"}) — 자동 전투·헤드리스에서는 건너뛴다.
## 같은 이야기는 한 번만: Campaign 이 있으면 seen_stories 에 적고, 다시 하면 보이지 않는다 (--story=always 로 항상).

signal finished

const PAGE_W := 760.0            # 화면에 보이는 페이지 너비 (px)
const AUTO_SPEED := 70.0         # 자동 스크롤 속도 (px/s) — 사용자가 손대면 멈춘다

var _scroll: ScrollContainer
var _box: VBoxContainer
var _tops: Array[float] = []
var _auto := true
var _done := false
var _hint: Label


## Show the story folder and wait until the player closes it. Returns immediately when it shouldn't play.
static func play(host: Node, folder: String, id := "") -> void:
	if DisplayServer.get_name() == "headless":
		return
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("autoplay") and String(args.get("story", "")) != "always":
		return
	var key := id if id != "" else folder.get_file()
	var cpn: Node = host.get_tree().root.get_node_or_null("Campaign") if host.is_inside_tree() else null
	if cpn and cpn.get("seen_stories") is Array and key in cpn.seen_stories and String(args.get("story", "")) != "always":
		return
	var pages := _pages(folder)
	if pages.is_empty():
		return
	var v := WebtoonViewer.new()
	v.layer = 50
	host.add_child(v)
	v._build(pages)
	if not StorySkip.active():
		StorySkip.open(v, "건너뛰기 ≫ (Esc)", v._close)
	await v.finished
	v.queue_free()
	if cpn and cpn.get("seen_stories") is Array and not key in cpn.seen_stories:
		cpn.seen_stories.append(key)


static func _pages(folder: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var names: Array[String] = []
	var d := DirAccess.open(folder)
	if d == null:
		return out
	for f in d.get_files():
		var n := f.trim_suffix(".import")
		if n.begins_with("page_") and n.ends_with(".png") and not n in names:
			names.append(n)
	names.sort()
	for n in names:
		var p := folder.path_join(n)
		var t: Texture2D = load(p) if ResourceLoader.exists(p) else null
		if t == null:                                   # 아직 임포트 전이면 파일에서 바로 읽는다
			var img := Image.load_from_file(ProjectSettings.globalize_path(p))
			if img:
				t = ImageTexture.create_from_image(img)
		if t:
			out.append(t)
	return out


func _build(pages: Array[Texture2D]) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.07, 0.06, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.92, 0.4)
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
	var vh := get_viewport().get_visible_rect().size.y
	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(PAGE_W, vh * 0.15)
	_box.add_child(top_pad)
	var y := vh * 0.15
	for t in pages:
		var r := TextureRect.new()
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		var h := PAGE_W * float(t.get_height()) / maxf(1.0, t.get_width())
		r.custom_minimum_size = Vector2(PAGE_W, h)
		_box.add_child(r)
		_tops.append(y)
		y += h
	var end_pad := Control.new()
	end_pad.custom_minimum_size = Vector2(PAGE_W, vh * 0.4)
	_box.add_child(end_pad)
	_hint = Label.new()
	_hint.text = "휠·↑↓ 스크롤   Space·클릭 다음 장   Esc 건너뛰기"
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 0.95))
	_hint.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.04, 1.0))
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.position.y -= 34
	add_child(_hint)
	create_tween().tween_property(_scroll, "modulate:a", 1.0, 0.5)


func _process(delta: float) -> void:
	if _done or _scroll == null or _hint == null:
		return
	if _auto:
		_scroll.scroll_vertical += int(ceil(AUTO_SPEED * delta))
	if _at_end():
		_hint.text = "Space·클릭 닫기   Esc 건너뛰기"


func _at_end() -> bool:
	var bar := _scroll.get_v_scroll_bar()
	return _scroll.scroll_vertical >= bar.max_value - bar.page - 2


func _next_page() -> void:
	if _at_end():
		_close()
		return
	_auto = false
	Sfx.play("page", -3.0)
	var cur := float(_scroll.scroll_vertical)
	for t in _tops:
		if t > cur + 40:
			create_tween().tween_property(_scroll, "scroll_vertical", int(t - 20), 0.45).set_trans(Tween.TRANS_SINE)
			return
	var bar := _scroll.get_v_scroll_bar()
	create_tween().tween_property(_scroll, "scroll_vertical", int(bar.max_value), 0.45)


func skip() -> void:
	_close()


func _input(e: InputEvent) -> void:
	if _done or StorySkip.over(e):
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				_close()
			KEY_S:
				StorySkip.press()
			KEY_SPACE, KEY_ENTER, KEY_RIGHT, KEY_PAGEDOWN:
				_next_page()
			KEY_DOWN:
				_auto = false
				_scroll.scroll_vertical += 160
			KEY_UP:
				_auto = false
				_scroll.scroll_vertical -= 160
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_next_page()
		elif e.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			_auto = false
			return                                   # ScrollContainer 가 휠을 처리
		get_viewport().set_input_as_handled()


func _close() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween()
	tw.tween_property(_scroll, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(get_child(0), "color:a", 0.0, 0.3)
	await tw.finished
	finished.emit()
