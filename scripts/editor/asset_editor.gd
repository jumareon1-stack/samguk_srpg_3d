extends Control
## 그림·만화·소리·모형 더하기. 탭: 만화 / 삽화 / 초상 / 소리 / 모형 / 모드 파일. 파일을 다루는 일은 EdAssets, 저장 자리는 ModStore.
## 고른 즉시 저장된다 (되돌리기 없음 — 모드 파일 탭에서 빼면 원래대로). 실행 인자: --tab=<0부터> --shot=<png>

const HUB := "res://scenes/editor/editor_hub.tscn"
const IMG_FILTER := ["*.png,*.jpg,*.jpeg,*.webp;그림"]
const SND_FILTER := ["*.wav,*.ogg,*.mp3;소리"]
const SONGS := {"title": "타이틀", "world": "월드맵", "prep": "정비", "battle": "전투", "decisive": "결전", "crisis": "위기",
	"victory": "승리", "defeat": "패배", "ending": "끝맺음"}

var _tabs: TabContainer
var _status: Label
var _dialog: FileDialog
var _ask_box: ConfirmationDialog
var _ask_cb := Callable()
var _input_box: ConfirmationDialog
var _input_line: LineEdit
var _input_label: Label
var _input_cb := Callable()
var _player: AudioStreamPlayer
# 만화
var _comic_list: ItemList
var _page_list: ItemList
var _page_view: TextureRect
var _comic := ""
# 삽화
var _scene_list: ItemList
var _scene_view: TextureRect
# 초상
var _who_list: ItemList
var _who_find: LineEdit
var _who_view: TextureRect
var _face_view: TextureRect
var _who_info: Label
var _who := ""
var _new_img: Image
var _face := Vector3(0.5, 0.25, 0.5)
var _face_row: HBoxContainer
var _roster: Array = []
# 소리
var _snd_list: ItemList
# 모형
var _model_name: LineEdit
var _model_id: LineEdit
var _model_type: OptionButton
var _model_w: SpinBox
var _model_h: SpinBox
var _model_scale: SpinBox
var _model_block: CheckBox
var _model_file := ""
var _model_info: Label
var _model_root: Node3D
var _model_cam: Camera3D
var _model_list: ItemList
# 모드 파일
var _file_list: ItemList


func _ready() -> void:
	theme = EdStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 8
	root.offset_top = 6
	root.offset_right = -8
	root.offset_bottom = -4
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	var top := HBoxContainer.new()
	root.add_child(top)
	top.add_child(EdStyle.button("← 편집기 모음", func(): get_tree().change_scene_to_file(HUB)))
	top.add_child(EdStyle.header("  그림·만화·소리·모형"))
	var where := Label.new()
	where.text = "   저장 위치: " + (ModStore.mod_dir() if ModStore.editing != "" else "프로젝트 (그림을 넣은 뒤 Open-Editor.cmd 로 한 번 열어 임포트하세요)")
	where.modulate.a = 0.75
	top.add_child(where)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)
	_status = Label.new()
	root.add_child(_status)
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_build_dialogs()
	_build_comic()
	_build_scene()
	_build_portrait()
	_build_sound()
	_build_model()
	_build_files()
	_tabs.tab_changed.connect(func(i: int):
		_player.stop()
		if i == 5:
			_refresh_files())
	EdCommon.flash(_status, "PC 의 파일을 고르면 게임에 맞게 바꿔 바로 저장합니다")
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("tab"):
		_tabs.current_tab = int(args["tab"])
	if args.has("shot"):
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(String(args["shot"]))
		get_tree().quit()


# ------------------------------------------------------------------ 공통

func _build_dialogs() -> void:
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.size = Vector2i(900, 600)
	add_child(_dialog)
	_ask_box = ConfirmationDialog.new()
	_ask_box.title = "확인"
	_ask_box.ok_button_text = "예"
	_ask_box.cancel_button_text = "아니요"
	_ask_box.confirmed.connect(func(): _ask_cb.call())
	add_child(_ask_box)
	_input_box = ConfirmationDialog.new()
	_input_box.ok_button_text = "확인"
	_input_box.cancel_button_text = "취소"
	var v := VBoxContainer.new()
	_input_label = Label.new()
	v.add_child(_input_label)
	_input_line = LineEdit.new()
	_input_line.custom_minimum_size = Vector2(420, 0)
	v.add_child(_input_line)
	_input_box.add_child(v)
	_input_box.register_text_enter(_input_line)
	_input_box.confirmed.connect(func(): _input_cb.call(_input_line.text.strip_edges()))
	add_child(_input_box)


func pick(filter: Array, many: bool, cb: Callable) -> void:
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES if many else FileDialog.FILE_MODE_OPEN_FILE
	_dialog.title = "파일 고르기"
	_dialog.filters = PackedStringArray(filter)
	for sig in [_dialog.files_selected, _dialog.file_selected]:
		for c in sig.get_connections():
			sig.disconnect(c["callable"])
	if many:
		_dialog.files_selected.connect(func(fs: PackedStringArray):
			var a := Array(fs)
			a.sort_custom(func(x, y): return String(x).naturalnocasecmp_to(String(y)) < 0)
			cb.call(PackedStringArray(a)))
	else:
		_dialog.file_selected.connect(cb)
	_dialog.popup_centered()


func _ask(t: String, cb: Callable) -> void:
	_ask_cb = cb
	_ask_box.dialog_text = t
	_ask_box.popup_centered()


func _ask_name(title: String, hint: String, cb: Callable) -> void:
	_input_cb = cb
	_input_box.title = title
	_input_label.text = hint
	_input_line.text = ""
	_input_box.popup_centered()
	_input_line.grab_focus()


func _say(e: String, ok: String) -> void:
	EdCommon.flash(_status, ok if e == "" else e, e != "")


func _page(title: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = title
	h.add_theme_constant_override("separation", 10)
	_tabs.add_child(h)
	return h


func _column(h: Control, w: float, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(w, 0)
	if w == 0:
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(EdStyle.header(title))
	return v


func _ilist(v: Control) -> ItemList:
	var l := ItemList.new()
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(l)
	return l


func _picture(v: Control) -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(t)
	return t


func _note(v: Control, t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate.a = 0.8
	v.add_child(l)
	return l


func _buttons(v: Control, list: Array) -> void:
	var h := HFlowContainer.new()
	v.add_child(h)
	for b in list:
		h.add_child(EdStyle.button(b[0], b[1], b[2] if b.size() > 2 else ""))


func _mine(paths: Array) -> bool:
	return ModStore.editing != "" and paths.any(func(p): return ModStore.active_files.has(String(p).trim_prefix("res://")))


# ------------------------------------------------------------------ 만화

func _build_comic() -> void:
	var h := _page("만화")
	var a := _column(h, 360, "만화")
	_comic_list = _ilist(a)
	_comic_list.item_selected.connect(func(i: int): show_comic(String(_comic_list.get_item_metadata(i))))
	_buttons(a, [["+ 새 만화", _new_comic, "그림 파일 여러 장으로 만화 하나를 만든다"], ["복제", _dup_comic, "게임의 만화를 베껴 마음대로 고친다"],
		["책으로 보기", _read_comic]])
	_note(a, "쪽 그림은 세로로 긴 것이 잘 맞습니다 (예: 1240×1754). 시나리오 에디터의 '만화' 단계에서 여기 만든 만화를 고릅니다.")
	var b := _column(h, 260, "쪽")
	_page_list = _ilist(b)
	_page_list.item_selected.connect(func(i: int): _page_view.texture = EdAssets.texture(String(_page_list.get_item_metadata(i))))
	_buttons(b, [["+ 쪽 추가", _add_pages], ["그림 바꾸기", _replace_page], ["▲", _swap_page.bind(-1)], ["▼", _swap_page.bind(1)], ["삭제", _del_page]])
	_page_view = _picture(_column(h, 0, "미리보기"))
	refresh_comics()


func refresh_comics(want := "") -> void:
	_comic_list.clear()
	var all := EdAssets.comics()
	for c in all:
		var ps := EdAssets.pages(c)
		_comic_list.add_item("%s%s  (%d쪽)" % ["★ " if _mine(ps) else "", c.trim_prefix(EdAssets.STORY), ps.size()])
		_comic_list.set_item_metadata(_comic_list.item_count - 1, c)
	var w := want if want != "" else (_comic if _comic in all else (all[0] if not all.is_empty() else ""))
	if w != "":
		_comic_list.select(maxi(all.find(w), 0))
		show_comic(w)


func show_comic(c: String, page := 0) -> void:
	_comic = c
	_page_list.clear()
	var ps := EdAssets.pages(c)
	for i in ps.size():
		_page_list.add_item("%s%d쪽" % ["★ " if _mine([ps[i]]) else "", i + 1])
		_page_list.set_item_metadata(i, ps[i])
	_page_view.texture = null
	if not ps.is_empty():
		page = clampi(page, 0, ps.size() - 1)
		_page_list.select(page)
		_page_view.texture = EdAssets.texture(ps[page])


func _cur_page() -> int:
	var s := _page_list.get_selected_items()
	return s[0] if not s.is_empty() else -1


func _new_comic() -> void:
	_ask_name("새 만화", "폴더 이름 (영문 소문자·숫자·밑줄)", func(n: String):
		var e := EdAssets.check_name(n)
		var dir := EdAssets.STORY + n
		if e == "" and not EdAssets.pages(dir).is_empty():
			e = "같은 이름의 만화가 있습니다"
		if e != "":
			_say(e, "")
			return
		pick(IMG_FILTER, true, func(fs: PackedStringArray): _added(dir, EdAssets.add_pages(dir, fs))))


func _added(dir: String, r: Dictionary) -> void:
	refresh_comics(dir if int(r["count"]) > 0 else "")
	_say(String(r["error"]), "%d쪽을 넣었습니다" % int(r["count"]))


func _dup_comic() -> void:
	if _comic == "":
		return
	var from := _comic
	_ask_name("만화 복제", "새 폴더 이름 (영문 소문자·숫자·밑줄)", func(n: String):
		var e := EdAssets.check_name(n)
		if e == "" and not EdAssets.pages(EdAssets.STORY + n).is_empty():
			e = "같은 이름의 만화가 있습니다"
		if e == "":
			e = EdAssets.copy_comic(from, EdAssets.STORY + n)
		if e == "":
			refresh_comics(EdAssets.STORY + n)
		_say(e, "복제했습니다"))


func _read_comic() -> void:
	if _comic != "":
		Campaign.seen_stories.clear()
		await ComicBookViewer.play(self, _comic)


func _add_pages() -> void:
	if _comic != "":
		var c := _comic
		pick(IMG_FILTER, true, func(fs: PackedStringArray): _added(c, EdAssets.add_pages(c, fs)))


func _replace_page() -> void:
	var i := _cur_page()
	if i >= 0:
		var p := String(_page_list.get_item_metadata(i))
		pick(IMG_FILTER, false, func(f: String):
			var e := EdAssets.replace_page(p, f)
			refresh_comics()
			show_comic(_comic, i)
			_say(e, "%d쪽 그림을 바꿨습니다" % (i + 1)))


func _swap_page(d: int) -> void:
	var i := _cur_page()
	var ps := EdAssets.pages(_comic)
	if i < 0 or i + d < 0 or i + d >= ps.size():
		return
	var e := EdAssets.swap_pages(ps[i], ps[i + d])
	show_comic(_comic, i + d)
	_say(e, "순서를 바꿨습니다")


func _del_page() -> void:
	var i := _cur_page()
	if i < 0:
		return
	_ask("%d쪽을 지울까요? 되돌릴 수 없습니다." % (i + 1), func():
		var c := _comic
		var e := EdAssets.delete_page(c, i)
		refresh_comics()
		if _comic == c:
			show_comic(c, i)
		_say(e, "지웠습니다"))


# ------------------------------------------------------------------ 삽화

func _build_scene() -> void:
	var h := _page("삽화")
	var a := _column(h, 420, "이야기 삽화")
	_scene_list = _ilist(a)
	_scene_list.item_selected.connect(func(i: int): _scene_view.texture = EdAssets.texture(String(_scene_list.get_item_metadata(i))))
	_buttons(a, [["+ 새 삽화", _new_scene], ["그림 바꾸기", _replace_scene]])
	_note(a, "가로로 긴 그림이 잘 맞습니다 (16:9). 시나리오 에디터의 '삽화' 단계에서 고릅니다.")
	_scene_view = _picture(_column(h, 0, "미리보기"))
	refresh_scenes()


func refresh_scenes(want := "") -> void:
	_scene_list.clear()
	for s in EdAssets.scenes():
		_scene_list.add_item(("★ " if _mine([s]) else "") + s.trim_prefix(EdAssets.STORY))
		_scene_list.set_item_metadata(_scene_list.item_count - 1, s)
		if s == want:
			_scene_list.select(_scene_list.item_count - 1)
			_scene_view.texture = EdAssets.texture(s)


func _new_scene() -> void:
	_ask_name("새 삽화", "이름 (영문 소문자·숫자·밑줄)", func(n: String):
		var e := EdAssets.check_name(n)
		var p := EdAssets.STORY + "scenes/%s.png" % n
		if e == "" and ResourceLoader.exists(p):
			e = "같은 이름의 삽화가 있습니다"
		if e != "":
			_say(e, "")
			return
		pick(IMG_FILTER, false, func(f: String): _put_scene(p, f)))


func _replace_scene() -> void:
	var s := _scene_list.get_selected_items()
	if not s.is_empty():
		var p := String(_scene_list.get_item_metadata(s[0]))
		pick(IMG_FILTER, false, func(f: String): _put_scene(p, f))


func _put_scene(p: String, f: String) -> void:
	var e := EdAssets.replace_page(p, f)
	refresh_scenes(p)
	_say(e, "삽화를 넣었습니다: " + p.trim_prefix(EdAssets.STORY))


# ------------------------------------------------------------------ 초상

func _build_portrait() -> void:
	var h := _page("초상")
	var a := _column(h, 320, "장수")
	_who_find = LineEdit.new()
	_who_find.placeholder_text = "이름으로 찾기"
	_who_find.text_changed.connect(func(_t): refresh_who())
	a.add_child(_who_find)
	_who_list = _ilist(a)
	_who_list.item_selected.connect(func(i: int): show_who(String(_who_list.get_item_metadata(i))))
	_note(a, "새 장수는 유닛 에디터에서 만든 뒤 여기서 초상을 넣습니다.")
	var b := _column(h, 430, "초상")
	_who_info = _note(b, "")
	_who_view = _picture(b)
	_buttons(b, [["그림 고르기…", func():
		if _who != "":
			pick(IMG_FILTER, false, load_portrait)], ["이 그림으로 저장", save_who]])
	var c := _column(h, 0, "머리 위 얼굴")
	_face_view = TextureRect.new()
	_face_view.custom_minimum_size = Vector2(220, 220)
	_face_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	c.add_child(_face_view)
	_face_row = HBoxContainer.new()
	c.add_child(_face_row)
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_face_row.add_child(g)
	for x in [["가로 위치", 0, 0.0, 1.0], ["세로 위치", 1, 0.0, 1.0], ["크기", 2, 0.1, 1.0]]:
		var s := HSlider.new()
		s.min_value = x[2]
		s.max_value = x[3]
		s.step = 0.01
		s.value = _face[x[1]]
		s.custom_minimum_size = Vector2(300, 24)
		s.value_changed.connect(func(v: float):
			_face[x[1]] = v
			_update_face())
		EdCommon.row(g, x[0], s)
	_note(c, "초상은 폭 520 × 높이 760 으로 맞춰 자릅니다. 배경이 투명한 그림이 가장 잘 어울립니다.")
	_face_row.visible = false
	var gl: Variant = EdJson.read("res://data/generals.json")
	_roster = gl if gl is Array else []
	refresh_who()


func refresh_who() -> void:
	_who_list.clear()
	var q := _who_find.text.strip_edges()
	for g in _roster:
		var n := String(g.get("name", ""))
		if q == "" or q in n or q == String(g.get("id", "")):
			var id := String(g.get("id", ""))
			_who_list.add_item(("%s" if ResourceLoader.exists(EdAssets.PORTRAITS + id + ".png") else "%s (초상 없음)") % n)
			_who_list.set_item_metadata(_who_list.item_count - 1, id)


func show_who(id: String) -> void:
	_who = id
	_new_img = null
	_face_row.visible = false
	_who_view.texture = EdAssets.texture(EdAssets.PORTRAITS + id + ".png")
	_face_view.texture = EdAssets.texture(EdAssets.PORTRAITS + "face/" + id + ".png")
	_who_info.text = "지금 게임에 쓰이는 그림" if _who_view.texture else "초상이 없습니다 (전투에서는 이름 글자로 보입니다)"


func load_portrait(f: String) -> void:
	_new_img = EdAssets.read_image(f)
	if _new_img == null:
		_say("그림을 읽지 못했습니다: " + f.get_file(), "")
		return
	_who_view.texture = ImageTexture.create_from_image(_new_img)
	_who_info.text = "아직 저장하지 않은 새 그림"
	_face_row.visible = true
	_update_face()


func _update_face() -> void:
	if _new_img:
		_face_view.texture = ImageTexture.create_from_image(EdAssets.face_icon(_new_img, _face))


func save_who() -> void:
	if _who == "" or _new_img == null:
		_say("먼저 장수와 그림을 고르세요", "")
		return
	var e := EdAssets.save_portrait(_who, _new_img, _face)
	if e == "":
		show_who(_who)
		refresh_who()
	_say(e, "초상을 저장했습니다")


# ------------------------------------------------------------------ 소리

func _build_sound() -> void:
	var h := _page("소리")
	var a := _column(h, 520, "음악·효과음")
	_snd_list = _ilist(a)
	_snd_list.item_activated.connect(func(_i): _hear())
	_buttons(a, [["▶ 듣기", _hear], ["■ 멈춤", func(): _player.stop()], ["파일로 바꾸기…", _replace_sound], ["+ 새 음악", _new_song]])
	var b := _column(h, 0, "쓰는 법")
	_note(b, "wav·ogg·mp3 를 넣을 수 있습니다. 음악은 끝나면 처음부터 되풀이됩니다.\n\n새 음악은 전투 맵의 규칙에 \"music\": \"이름\" 을 적으면 그 맵에서 나옵니다 (data/maps/<맵>.json 의 rules).\n\n남이 만든 음악은 다시 나눠 줘도 되는지 먼저 확인하세요.")
	refresh_sounds()


func refresh_sounds() -> void:
	_snd_list.clear()
	for d in [[EdAssets.MUSIC, "음악"], [EdAssets.SFX, "효과음"]]:
		for n in EdAssets.sounds(d[0]):
			var p: String = d[0] + n + ".wav"
			_snd_list.add_item("%s%s  %s" % ["★ " if _mine([p]) else "", d[1], (String(SONGS[n]) + " (" + n + ")") if d[1] == "음악" and SONGS.has(n) else n])
			_snd_list.set_item_metadata(_snd_list.item_count - 1, p)


func _cur_sound() -> String:
	var s := _snd_list.get_selected_items()
	return String(_snd_list.get_item_metadata(s[0])) if not s.is_empty() else ""


func _hear() -> void:
	var p := _cur_sound()
	if p != "":
		_player.stream = load(p)
		_player.play()


func _replace_sound() -> void:
	var p := _cur_sound()
	if p != "":
		pick(SND_FILTER, false, func(f: String): _put_sound(p, f))


func _new_song() -> void:
	_ask_name("새 음악", "이름 (영문 소문자·숫자·밑줄)", func(n: String):
		var e := EdAssets.check_name(n)
		var p := EdAssets.MUSIC + n + ".wav"
		if e == "" and ResourceLoader.exists(p):
			e = "같은 이름의 음악이 있습니다"
		if e != "":
			_say(e, "")
			return
		pick(SND_FILTER, false, func(f: String): _put_sound(p, f)))


func _put_sound(p: String, f: String) -> void:
	_player.stop()
	var e := EdAssets.save_sound(p, f)
	refresh_sounds()
	_say(e, "소리를 넣었습니다: " + p.get_file().get_basename())


# ------------------------------------------------------------------ 모형

func _build_model() -> void:
	var h := _page("모형")
	var a := _column(h, 430, "모형 더하기 (.glb)")
	var g := GridContainer.new()
	g.columns = 2
	a.add_child(g)
	_model_type = EdStyle.option(["structure", "hero"], ["맵에 놓는 건물·물건", "장수 모형"], "structure", func(t: String):
		for c in [_model_name, _model_w, _model_h, _model_scale, _model_block]:
			c.get_parent().get_child(c.get_index() - 1).visible = t == "structure"
			c.visible = t == "structure")
	EdCommon.row(g, "쓰임", _model_type)
	_model_id = LineEdit.new()
	_model_id.placeholder_text = "영문 소문자·숫자·밑줄"
	EdCommon.row(g, "id", _model_id)
	_model_name = LineEdit.new()
	_model_name.placeholder_text = "맵 에디터에 보일 이름"
	EdCommon.row(g, "이름", _model_name)
	_model_w = _spin(1, 8, 1, 1)
	EdCommon.row(g, "가로 칸", _model_w)
	_model_h = _spin(1, 8, 1, 1)
	EdCommon.row(g, "세로 칸", _model_h)
	_model_scale = _spin(0.05, 20, 0.05, 1)
	EdCommon.row(g, "배율", _model_scale, "한 칸이 1미터입니다")
	_model_scale.value_changed.connect(func(_v): _show_model())
	_model_block = CheckBox.new()
	_model_block.text = "부대가 지나가지 못한다"
	_model_block.button_pressed = true
	EdCommon.row(g, "막음", _model_block)
	_buttons(a, [["모형 고르기…", func(): pick(["*.glb;glTF 모형"], false, load_model)], ["저장", save_model]])
	_model_info = _note(a, "glb 파일을 고르세요. 바닥이 높이 0, 가운데가 원점인 모형이 맞습니다.")
	a.add_child(EdStyle.header("더한 모형"))
	_model_list = _ilist(a)
	var b := _column(h, 0, "미리보기 (바닥 한 칸 = 1미터)")
	var vc := SubViewportContainer.new()
	vc.stretch = true
	vc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(vc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vc.add_child(vp)
	_model_cam = Camera3D.new()
	vp.add_child(_model_cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.86, 0.82, 0.72)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	vp.add_child(env)
	for i in 49:
		var t := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.96, 0.96)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.7, 0.66, 0.54)
		pm.material = m
		t.mesh = pm
		t.position = Vector3(i % 7 - 3, 0, i / 7 - 3)
		vp.add_child(t)
	_model_root = Node3D.new()
	vp.add_child(_model_root)
	_frame(2.0)
	refresh_models()


func _spin(lo: float, hi: float, step: float, v: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	return s


func _frame(r: float) -> void:
	_model_cam.position = Vector3(0.9, 1.1, 1.2) * maxf(r, 0.8) * 1.6
	_model_cam.look_at_from_position(_model_cam.position, Vector3(0, r * 0.35, 0))


func load_model(f: String) -> void:
	_model_file = f
	_show_model()
	if _model_id.text == "":
		_model_id.text = RegEx.create_from_string("[^a-z0-9_]+").sub(f.get_file().get_basename().to_lower(), "_", true).left(40)
	if _model_name.text == "":
		_model_name.text = f.get_file().get_basename()


func _show_model() -> void:
	for c in _model_root.get_children():
		c.free()
	if _model_file == "":
		return
	var n := ModStore.scene_from(FileAccess.get_file_as_bytes(_model_file))
	if n == null:
		_say("모형을 읽지 못했습니다: " + _model_file.get_file(), "")
		_model_file = ""
		return
	_model_root.add_child(n)
	_model_root.scale = Vector3.ONE * _model_scale.value
	var box := AABB()
	var tris := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b := _in_root(mi) * (mi as MeshInstance3D).get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			tris += ((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	var z := box.size * _model_scale.value
	_frame(maxf(z.length() * 0.6, 1.0))
	_model_info.text = "%s\n크기 %.1f × %.1f × 높이 %.1f 칸 · 삼각형 %d%s" % [_model_file.get_file(), z.x, z.z, z.y, tris,
		"\n삼각형이 많아 느려질 수 있습니다 (건물은 5천 안팎이 좋습니다)" if tris > 20000 else ""]


func _in_root(n: Node3D) -> Transform3D:
	var t := Transform3D()
	var c: Node = n
	while c != _model_root and c is Node3D:
		t = (c as Node3D).transform * t
		c = c.get_parent()
	return t


func save_model() -> void:
	var id := _model_id.text.strip_edges()
	var e := EdAssets.check_name(id)
	if e == "" and _model_file == "":
		e = "먼저 모형(.glb)을 고르세요"
	if e == "":
		if String(_model_type.get_item_metadata(_model_type.selected)) == "hero":
			e = EdAssets.save_hero(id, _model_file)
		else:
			var k := {"name": _model_name.text.strip_edges() if _model_name.text.strip_edges() != "" else id, "blocks": _model_block.button_pressed}
			if _model_w.value > 1 or _model_h.value > 1:
				k["size"] = [int(_model_w.value), int(_model_h.value)]
			if not is_equal_approx(_model_scale.value, 1.0):
				k["scale"] = snappedf(_model_scale.value, 0.01)
			e = EdAssets.save_structure(id, _model_file, k)
	refresh_models()
	_say(e, "모형을 더했습니다. 맵 에디터의 구조물이나 유닛 에디터의 모형 목록에 나옵니다")


func refresh_models() -> void:
	_model_list.clear()
	for n in EdAssets.names("res://assets/structures/added"):
		if n.ends_with(".glb"):
			_model_list.add_item("건물·물건  " + n.get_basename())
	for n in EdAssets.names("res://assets/units/heroes"):
		if n.ends_with(".glb") and _mine(["res://assets/units/heroes/" + n]):
			_model_list.add_item("장수  " + n.get_basename())


# ------------------------------------------------------------------ 모드 파일

func _build_files() -> void:
	var h := _page("모드 파일")
	var a := _column(h, 0, "이 모드에 든 파일")
	_file_list = _ilist(a)
	_file_list.select_mode = ItemList.SELECT_MULTI
	_buttons(a, [["고른 파일 빼기", _drop_files, "게임의 파일을 바꾼 것이면 원래대로 돌아간다"], ["폴더 열기", func(): OS.shell_open(ModStore.mod_dir())]])
	_note(a, "파일을 빼면 게임의 원래 파일이 다시 쓰입니다. 새로 더한 파일이면 사라집니다.")


func _refresh_files() -> void:
	_file_list.clear()
	if ModStore.editing == "":
		_file_list.add_item("소스에서 실행 중이라 프로젝트 파일을 바로 고칩니다")
		return
	var fs: Array = ModStore.active_files.keys()
	fs.sort()
	for f in fs:
		var size := FileAccess.get_file_as_bytes(ModStore.mod_dir().path_join(f)).size()
		_file_list.add_item("%s  %s  (%.1f KB)" % ["바꿈" if ModStore.over_base.has(f) else "더함", f, size / 1024.0])
		_file_list.set_item_metadata(_file_list.item_count - 1, f)
	for p in ModStore.problems:
		_file_list.add_item("✗ 쓰이지 않음: " + p)
		_file_list.set_item_custom_fg_color(_file_list.item_count - 1, EdStyle.RED)


func _drop_files() -> void:
	var fs: Array = []
	for i in _file_list.get_selected_items():
		if _file_list.get_item_metadata(i) != null:
			fs.append("res://" + String(_file_list.get_item_metadata(i)))
	if fs.is_empty():
		return
	_ask("파일 %d개를 모드에서 뺄까요? 되돌릴 수 없습니다." % fs.size(), func():
		var again := ModStore.remove(fs)
		_refresh_files()
		refresh_comics()
		refresh_scenes()
		refresh_sounds()
		refresh_models()
		if again:
			_ask.call_deferred("게임의 원래 파일로 돌아가려면 편집기를 다시 켜야 합니다. 지금 다시 켤까요?", func(): ModStore.restart_editor(ModStore.editing))
		else:
			_say("", "모드에서 뺐습니다"))


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file(HUB)
