extends Control
## 편집기의 첫 화면 (빌드: 타이틀의 「편집기」). 게임 옆 mods/ 의 모드를 고르거나 새로 만든다. 고르면 그 모드를 얹고 편집기 모음으로 간다.
## 실행 인자: --edit (여기서 시작) --mod=<폴더> (바로 열기) --scene=<scenario|map|asset…> (편집기까지 바로)

const HUB := "res://scenes/editor/editor_hub.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"

var _id: LineEdit
var _author: LineEdit
var _desc: LineEdit
var _status: Label


func _ready() -> void:
	get_window().title = InkUI.GAME_TITLE + " 편집기"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mod="):
			var id := a.trim_prefix("--mod=")
			if DirAccess.dir_exists_absolute(ModStore.mods_dir().path_join(id)) and ModStore.check_id(id) == "":
				open_mod.call_deferred(id)
				return
	_build()


func _build() -> void:
	var v := EdStyle.page(self, "편집기", "고친 것은 모드로 저장됩니다. 원래 게임은 바뀌지 않고, 언제든 끌 수 있습니다.", 1180)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 36)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := _col(cols, "새 모드 만들기")
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("v_separation", 10)
	left.add_child(g)
	_id = LineEdit.new()
	_id.placeholder_text = "예: 내 유비전"
	_id.text_submitted.connect(func(_t): make())
	EdCommon.row(g, "이름", _id)
	_author = LineEdit.new()
	EdCommon.row(g, "만든 이", _author)
	_desc = LineEdit.new()
	EdCommon.row(g, "설명", _desc)
	for e in [_id, _author, _desc]:
		e.custom_minimum_size.y = 40
	var mk := EdStyle.button("만들고 시작하기", make)
	mk.custom_minimum_size.y = 50
	InkUI.seal(mk)
	left.add_child(mk)
	_status = _wrap("")
	left.add_child(_status)
	var right := _col(cols, "이어서 고치기")
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 360)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	var l := VBoxContainer.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_constant_override("separation", 10)
	sc.add_child(l)
	var n := 0
	for m in ModStore.list():
		if not m["zip"]:
			n += 1
			var sub := " · ".join([m["description"], m["author"], ("v" + m["version"]) if m["version"] != "" else ""].filter(func(x): return x != ""))
			l.add_child(EdStyle.card(m["name"], sub if sub != "" else "mods/" + String(m["id"]), String(m["name"]).left(1), open_mod.bind(String(m["id"]))))
	if n == 0:
		l.add_child(_wrap("아직 만든 모드가 없습니다.\n\n새 모드를 만들면 유비전 같은 이야기를 고치거나, 새 이야기·맵·장수·만화를 더할 수 있습니다."))
	var back := EdStyle.button("← 타이틀로 (Esc)", to_title)
	back.custom_minimum_size = Vector2(170, 44)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(back)


func _col(p: Control, title: String) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = 1.0
	c.add_theme_constant_override("separation", 14)
	p.add_child(c)
	var l := InkUI.label(title, 24, InkUI.INK)
	l.add_theme_font_override("font", InkUI.serif(800))
	c.add_child(l)
	return c


func _wrap(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func make() -> void:
	var id := _id.text.strip_edges()
	var e := ModStore.create(id, {"name": id, "author": _author.text.strip_edges(), "version": "1.0", "description": _desc.text.strip_edges()})
	if e != "":
		EdCommon.flash(_status, e, true)
		return
	open_mod(id)


func open_mod(id: String) -> void:
	ModStore.open(id)
	var to := HUB
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene=") and ResourceLoader.exists("res://scenes/editor/%s_editor.tscn" % a.trim_prefix("--scene=")):
			to = "res://scenes/editor/%s_editor.tscn" % a.trim_prefix("--scene=")
	get_tree().change_scene_to_file(to)


## 켜 둔 모드가 있으면 그것을 얹고 다시 켠다.
func to_title() -> void:
	if ModStore.wanted().is_empty():
		get_tree().change_scene_to_file(TITLE_SCENE)
	else:
		ModStore.restart([])


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and not e.is_echo() and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		to_title()
