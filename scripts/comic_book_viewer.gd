class_name ComicBookViewer
extends CanvasLayer
## 만화책 연출: 펼친 책처럼 두 쪽씩 보여 주고 책장을 넘긴다 (예: 호뢰관 삼영전).
##   폴더/book/ 의 cover.png → page_*.png → end.png 를 읽는다. book/ 이 없으면 폴더의 page_*.png 를 쓴다.
##   표지는 오른쪽에 혼자, 그다음부터 왼쪽·오른쪽 두 쪽씩.
##   → · Space · D · 오른쪽 클릭영역: 다음 장   ← · A · 왼쪽 클릭영역: 앞 장   Esc: 덮기(건너뛰기)
##   마지막 장에서 한 번 더 넘기면 책이 닫힌다.
##   pages = [첫 쪽, 끝 쪽] 이면 그 쪽만 펼친다 (한 장의 만화를 지도 해설 사이에 나누어 보일 때).
## 쓰는 법: await ComicBookViewer.play(host, "res://assets/story/hulao_duel")  (자동 전투·헤드리스에서는 건너뜀)

signal finished

const FLIP_TIME := 0.55
const MARGIN := 0.06              # 화면 위아래 여백 비율

var _pages: Array[Texture2D] = []     # [표지?, 쪽들…]
var _has_cover := false
var _spread := 0                      # 지금 펼친 면 번호
var _left: TextureRect
var _right: TextureRect
var _book: Control
var _page_size := Vector2.ZERO
var _busy := false
var _done := false
var _info: Label
var _dim: ColorRect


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
	var v := ComicBookViewer.new()
	if not v._load(folder, pages):
		v.free()
		return
	v.layer = 50
	host.add_child(v)
	v._build()
	if not StorySkip.active():                  # 전투 중 만화: 제 건너뛰기 단추를 단다
		StorySkip.open(v, "건너뛰기 ≫ (Esc)", v._close)
	await v.finished
	v.queue_free()
	if cpn and cpn.get("seen_stories") is Array and not key in cpn.seen_stories:
		cpn.seen_stories.append(key)


static func exists(folder: String) -> bool:
	return not WebtoonViewer._pages(folder.path_join("book")).is_empty() or not WebtoonViewer._pages(folder).is_empty()


static func _tex(p: String) -> Texture2D:
	var t: Texture2D = load(p) if ResourceLoader.exists(p) else null
	if t == null and FileAccess.file_exists(p):
		var img := Image.load_from_file(ProjectSettings.globalize_path(p))
		if img:
			t = ImageTexture.create_from_image(img)
	return t


func _load(folder: String, pages: Array = []) -> bool:
	var dir := folder.path_join("book")
	if DirAccess.open(dir) == null:
		dir = folder
	var names: Array[String] = []
	var d := DirAccess.open(dir)
	if d == null:
		return false
	for f in d.get_files():
		var n := f.trim_suffix(".import")
		if n.begins_with("page_") and n.ends_with(".png") and not n in names:
			names.append(n)
	names.sort()
	if pages.size() == 2:                                # 일부만: 표지·끝 장 없이
		for n in names.slice(maxi(int(pages[0]) - 1, 0), int(pages[1])):
			var pt := _tex(dir.path_join(n))
			if pt:
				_pages.append(pt)
		return not _pages.is_empty()
	var cover := _tex(dir.path_join("cover.png"))
	if cover:
		_pages.append(cover)
		_has_cover = true
	for n in names:
		var t := _tex(dir.path_join(n))
		if t:
			_pages.append(t)
	var end := _tex(dir.path_join("end.png"))
	if end:
		_pages.append(end)
	return not _pages.is_empty()


## Pages shown on spread s: [left, right] (null = empty side).
func _spread_pages(s: int) -> Array:
	if _has_cover:
		if s == 0:
			return [null, _pages[0]]
		var i := 1 + (s - 1) * 2
		return [_pages[i] if i < _pages.size() else null, _pages[i + 1] if i + 1 < _pages.size() else null]
	var j := s * 2
	return [_pages[j] if j < _pages.size() else null, _pages[j + 1] if j + 1 < _pages.size() else null]


func _spread_count() -> int:
	if _has_cover:
		return 1 + int(ceil((_pages.size() - 1) / 2.0))
	return int(ceil(_pages.size() / 2.0))


func _build() -> void:
	var vs := get_viewport().get_visible_rect().size
	_dim = ColorRect.new()
	_dim.color = Color(0.07, 0.06, 0.05, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	create_tween().tween_property(_dim, "color:a", 0.93, 0.35)
	# 쪽 크기: 화면 높이에 맞추고, 두 쪽이 너비를 넘지 않게
	var ratio := 1.414
	if not _pages.is_empty():
		var t: Texture2D = _pages[min(1, _pages.size() - 1)]
		ratio = float(t.get_height()) / maxf(1.0, t.get_width())
	var h := vs.y * (1.0 - MARGIN * 2.0)
	var w := h / ratio
	if w * 2.0 > vs.x * 0.94:
		w = vs.x * 0.47
		h = w * ratio
	_page_size = Vector2(w, h)
	_book = Control.new()
	_book.size = Vector2(w * 2.0, h)
	_book.position = (vs - _book.size) * 0.5
	_book.modulate.a = 0.0
	add_child(_book)
	var shadow := ColorRect.new()                        # 책 그림자
	shadow.color = Color(0, 0, 0, 0.45)
	shadow.position = Vector2(10, 12)
	shadow.size = _book.size
	_book.add_child(shadow)
	_left = _page_rect(Vector2.ZERO)
	_right = _page_rect(Vector2(w, 0))
	var spine := ColorRect.new()                         # 가운데 접힌 자리
	spine.color = Color(0, 0, 0, 0.28)
	spine.position = Vector2(w - 3, 0)
	spine.size = Vector2(6, h)
	spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(spine)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 16)
	_info.add_theme_color_override("font_color", Color(0.93, 0.9, 0.83))
	_info.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03))
	_info.add_theme_constant_override("outline_size", 6)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_info.position.y -= 30
	add_child(_info)
	if _pages.size() == 1:                               # 한 쪽짜리: 가운데에 한 장만
		shadow.size.x = w
		spine.visible = false
		_book.position.x = (vs.x - w) * 0.5
	_show(0)
	create_tween().tween_property(_book, "modulate:a", 1.0, 0.4)


func _page_rect(pos: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.position = pos
	r.size = _page_size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(r)
	return r


func _show(s: int) -> void:
	_spread = s
	var p := _spread_pages(s)
	_left.texture = p[0]
	_left.visible = p[0] != null
	_right.texture = p[1]
	_right.visible = p[1] != null
	var last := _spread >= _spread_count() - 1
	_info.text = "%d / %d    ← 앞 장   → · Space · 클릭 %s   Esc 덮기" % [s + 1, _spread_count(), "책 덮기" if last else "넘기기"]


## Turn one leaf: the right page folds over the spine (forward) or the left page back (backward).
func _turn(dir: int) -> void:
	if _busy or _done:
		return
	var to := _spread + dir
	if to < 0:
		return
	if to >= _spread_count():
		_close()
		return
	_busy = true
	Sfx.play("page")
	var w := _page_size.x
	var next := _spread_pages(to)
	# 넘어가는 낱장: 앞면(지금 쪽) → 반쯤에서 뒷면(새 쪽)으로 바뀐다
	var leaf := TextureRect.new()
	leaf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	leaf.stretch_mode = TextureRect.STRETCH_SCALE
	leaf.size = _page_size
	leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.0)
	shade.size = _page_size
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leaf.add_child(shade)
	_book.add_child(leaf)
	if dir > 0:
		leaf.texture = _right.texture
		leaf.position = Vector2(w, 0)
		leaf.pivot_offset = Vector2(0, _page_size.y * 0.5)          # 책등을 축으로
		_right.texture = next[1]                                    # 밑에서 드러나는 다음 오른쪽 쪽
		_right.visible = next[1] != null
	else:
		leaf.texture = _left.texture
		leaf.position = Vector2(0, 0)
		leaf.pivot_offset = Vector2(w, _page_size.y * 0.5)
		_left.texture = next[0]
		_left.visible = next[0] != null
	leaf.visible = leaf.texture != null
	var tw := create_tween()
	tw.tween_property(leaf, "scale:x", 0.0, FLIP_TIME * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(shade, "color:a", 0.45, FLIP_TIME * 0.5)
	await tw.finished
	# 뒷면: 책등 반대쪽으로 펼쳐진다
	if dir > 0:
		leaf.texture = next[0]
		leaf.position = Vector2(0, 0)
		leaf.pivot_offset = Vector2(w, _page_size.y * 0.5)
	else:
		leaf.texture = next[1]
		leaf.position = Vector2(w, 0)
		leaf.pivot_offset = Vector2(0, _page_size.y * 0.5)
	leaf.visible = leaf.texture != null
	var tw2 := create_tween()
	tw2.tween_property(leaf, "scale:x", 1.0, FLIP_TIME * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw2.parallel().tween_property(shade, "color:a", 0.0, FLIP_TIME * 0.5)
	await tw2.finished
	leaf.queue_free()
	_show(to)
	_busy = false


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
			KEY_RIGHT, KEY_SPACE, KEY_ENTER, KEY_D, KEY_PAGEDOWN:
				_turn(1)
			KEY_LEFT, KEY_A, KEY_PAGEUP, KEY_BACKSPACE:
				_turn(-1)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_turn(-1 if e.position.x < get_viewport().get_visible_rect().size.x * 0.5 and _spread > 0 else 1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_turn(1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_turn(-1)
		get_viewport().set_input_as_handled()


func _close() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween()
	tw.tween_property(_book, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(_dim, "color:a", 0.0, 0.3)
	await tw.finished
	finished.emit()
