class_name GameMenu
extends CanvasLayer
## 게임 메뉴 (Esc): 화면을 어둡게 하고 가운데에 단추들. 열려 있는 동안 게임은 멈춘다.
##   GameMenu.open(host, "메뉴", [["계속하기", Callable(), false], ["타이틀로", func(): …, true]], 도움말 줄들)
## 세 번째 값이 true 면 한 번 더 물어본다 (진행 중인 전투를 버리는 일).

static var current: GameMenu = null
var _armed: Button = null


static func is_open() -> bool:
	return is_instance_valid(current) and not current.is_queued_for_deletion()


static func open(host: Node, title: String, items: Array, help: Array = []) -> GameMenu:
	if is_open():
		return current
	var g := GameMenu.new()
	g.layer = 90
	g.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(g)
	current = g
	Sfx.play("ui_open")
	g._build(title, items, help)
	host.get_tree().paused = true
	return g


func close() -> void:
	get_tree().paused = false
	queue_free()


func _build(title: String, items: Array, help: Array) -> void:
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
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 34)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	h.add_child(v)
	var t := InkUI.label(title, 34)
	t.add_theme_font_override("font", InkUI.serif(700))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(InkUI.rule())
	var full := ["전체 화면 (F11)", func(): InkUI.toggle_fullscreen(), false, true]
	var list := items.duplicate()
	list.insert(1 if list.size() > 1 else 0, full)     # 설정 창처럼 「닫기」뿐이면 그 위에
	for it in list:
		var b := Button.new()
		b.text = String(it[0])
		b.custom_minimum_size = Vector2(300, 52)
		b.add_theme_font_size_override("font_size", 21)
		b.focus_mode = Control.FOCUS_NONE
		var cb: Callable = it[1]
		var ask: bool = it[2]
		var stay: bool = it.size() > 3 and it[3]
		b.pressed.connect(func():
			if ask and _armed != b:
				_armed = b
				b.text = "한 번 더 누르면 실행"
				b.add_theme_color_override("font_color", InkUI.RED)
				return
			if not stay:
				close()
			if cb.is_valid():
				cb.call())
		v.add_child(b)
	v.add_child(InkUI.rule())
	v.add_child(Sfx.volume_rows())
	if not help.is_empty():
		var hv := VBoxContainer.new()
		hv.add_theme_constant_override("separation", 7)
		h.add_child(hv)
		var ht := InkUI.label("조작법", 22, InkUI.RED)
		hv.add_child(ht)
		hv.add_child(InkUI.rule())
		for e in help:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			var k := InkUI.label(String(e[0]), 17, InkUI.INK)
			k.custom_minimum_size = Vector2(130, 0)
			row.add_child(k)
			row.add_child(InkUI.label(String(e[1]), 17, InkUI.INK_SOFT))
			hv.add_child(row)


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
