class_name ModsPanel
extends CanvasLayer
## 타이틀의 「모드」: 게임 옆 mods/ 의 모드를 켜고 끈다. 얹은 모드는 실행 중에 뺄 수 없어서, 바꾸면 게임을 다시 켠다.

var _changed := false
var _note: Label


static func open(host: Node) -> void:
	var p := ModsPanel.new()
	p.layer = 90
	host.add_child(p)
	p._build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.05, 0.04, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.theme = InkUI.theme()
	add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", InkUI.paper(26))
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(720, 0)
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var t := InkUI.label("모드", 34)
	t.add_theme_font_override("font", InkUI.serif(700))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(InkUI.rule())
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 320)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var l := VBoxContainer.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(l)
	var mods := ModStore.list()
	if mods.is_empty():
		l.add_child(_wrap("모드가 없습니다. 받은 모드(폴더나 zip)를 게임 폴더의 mods 안에 넣고 게임을 다시 켜세요.", 18))
	for m in mods:
		var cb := CheckBox.new()
		cb.text = "%s%s%s" % [m["name"], ("  " + m["version"]) if m["version"] != "" else "", ("  · " + m["author"]) if m["author"] != "" else ""]
		cb.add_theme_font_size_override("font_size", 21)
		cb.button_pressed = m["on"]
		cb.toggled.connect(func(on: bool):
			ModStore.set_on(String(m["id"]), on)
			_changed = true
			_note.text = "닫으면 게임을 다시 켜서 적용합니다.")
		l.add_child(cb)
		if m["description"] != "":
			l.add_child(_wrap(String(m["description"]), 16))
	for e in ModStore.problems.slice(0, 8):
		var w := _wrap("✗ " + e, 15)
		w.add_theme_color_override("font_color", InkUI.RED)
		l.add_child(w)
	v.add_child(InkUI.rule())
	_note = _wrap("모드를 켠 진행은 따로 저장됩니다. 원래 진행은 그대로 남습니다.", 16)
	v.add_child(_note)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	for b in [["모드 폴더 열기", func():
			DirAccess.make_dir_recursive_absolute(ModStore.mods_dir())
			OS.shell_open(ModStore.mods_dir())], ["닫기", close]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.custom_minimum_size = Vector2(200, 48)
		bt.add_theme_font_size_override("font_size", 20)
		bt.pressed.connect(b[1])
		h.add_child(bt)


func _wrap(t: String, size: int) -> Label:
	var l := InkUI.label(t, size, InkUI.INK_SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func close() -> void:
	if _changed:
		OS.create_process(OS.get_executable_path(), [])
		get_tree().quit()
	else:
		queue_free()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
