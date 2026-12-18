class_name PlanPanel
extends Control
## 계책 고르기: 전역도 아래에 선택지 세 장을 놓고 한 단계씩 묻는다. 올려 둔 선택지는 지도에 붓길·불·매복으로 그려진다.
## 마우스: 올리면 미리보기, 누르면 고른다. 키: 1~3 고르기, ←→ 옮기기, Enter 고르기, Backspace 앞 단계.
## 끝나면 done(picks). 자료와 전투에 입히는 일은 scripts/battle_plan.gd.

signal done(picks: Array)

const NUM := ["一", "二", "三", "四", "五"]

var theater: TheaterView
var steps: Array = []
var picks: Array = []              # 지금까지 고른 option id
var last: Array = []               # 지난번에 고른 것 (그 카드부터 보여 준다)
var step := 0                      # steps.size() 이면 확인 화면
var focus := 0
var _box: VBoxContainer
var _cards: Array = []


func setup(t: TheaterView, plan_steps: Array, before: Array) -> void:
	theater = t
	steps = plan_steps
	last = before


func _ready() -> void:
	theme = InkUI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", InkUI.paper(14, 0.95))
	p.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = 24
	p.offset_right = -24
	p.offset_bottom = -16
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(p)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	p.add_child(_box)
	_show()


func _show() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_cards = []
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	_box.add_child(head)
	var end := step >= steps.size()
	var t := InkUI.label("이대로 싸울까" if end else String(steps[step]["ask"]), 25)
	t.add_theme_font_override("font", InkUI.serif(800))
	head.add_child(InkUI.label("계책 %s" % ("" if end else NUM[step]), 20, InkUI.RED))
	head.add_child(t)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	if step > 0:
		var back := Button.new()
		back.text = "앞으로 돌아가기"
		back.pressed.connect(_back)
		head.add_child(back)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_box.add_child(row)
	if end:
		for o in BattlePlan.options(theater.id, picks):
			row.add_child(_card(o, -1))
		var go := Button.new()
		go.name = "Confirm"
		go.text = "이 계책으로"
		go.custom_minimum_size = Vector2(190, 0)
		go.add_theme_font_size_override("font_size", 24)
		InkUI.seal(go)
		go.pressed.connect(_confirm)
		row.add_child(go)
		_preview()
		return
	var opts: Array = steps[step]["options"]
	focus = 0
	for i in opts.size():
		var b := _card(opts[i], i)
		row.add_child(b)
		_cards.append(b)
		if step < last.size() and String(opts[i]["id"]) == String(last[step]):
			focus = i
	_focus(focus)


## 선택지 한 장. i < 0 이면 확인 화면의 누를 수 없는 카드.
func _card(o: Dictionary, i: int) -> Control:
	var c := PanelContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_stylebox_override("panel", _style(false))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var n := InkUI.label(String(o["name"]), 21)
	n.add_theme_font_override("font", InkUI.serif(800))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	h.add_child(InkUI.label(String(o.get("hanja", "")), 18, InkUI.RED))
	if i >= 0:
		v.add_child(_line(String(o["text"]), InkUI.INK))
	v.add_child(_line("이득  " + String(o["good"]), Color(0.16, 0.34, 0.24)))
	v.add_child(_line("위험  " + String(o["risk"]), Color(0.6, 0.17, 0.11)))
	if i >= 0:
		c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		c.mouse_entered.connect(_focus.bind(i))
		c.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				accept_event()
				pick(i))
	return c


func _line(s: String, col: Color) -> Label:
	var l := InkUI.label(s, 16, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(240, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _style(on: bool) -> StyleBoxFlat:
	return InkUI.box(Color(0.99, 0.96, 0.87) if on else Color(0.9, 0.86, 0.75, 0.75), InkUI.RED if on else InkUI.INK_SOFT, 3 if on else 1, 4, 11)


func _focus(i: int) -> void:
	focus = i
	for k in _cards.size():
		(_cards[k] as PanelContainer).add_theme_stylebox_override("panel", _style(k == i))
	_preview()


## 고른 것과 올려 둔 것을 지도에 그린다.
func _preview() -> void:
	var now := picks.duplicate()
	if step < steps.size():
		now.append(String(steps[step]["options"][focus]["id"]))
	var fixed := []
	for o in BattlePlan.options(theater.id, picks).slice(0, picks.size()):
		fixed.append_array(o.get("draw", []))
	var fresh: Array = steps[step]["options"][focus].get("draw", []) if step < steps.size() else []
	theater.show_plan(fixed, fresh)


func pick(i: int) -> void:
	if step >= steps.size() or i >= steps[step]["options"].size():
		return
	focus = i
	picks.append(String(steps[step]["options"][i]["id"]))
	step += 1
	Sfx.play("stamp")
	_show.call_deferred()


func _back() -> void:
	if step == 0:
		return
	step -= 1
	last = last.duplicate()
	while last.size() <= step:
		last.append("")
	last[step] = picks.pop_back()
	_show.call_deferred()


func _confirm() -> void:
	done.emit(picks)
	queue_free()


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.is_echo():
		return
	var k: int = (e as InputEventKey).keycode
	var n: int = steps[step]["options"].size() if step < steps.size() else 0
	if k >= KEY_1 and k < KEY_1 + n:
		pick(k - KEY_1)
	elif n > 0 and k in [KEY_LEFT, KEY_RIGHT]:
		_focus(posmod(focus + (1 if k == KEY_RIGHT else -1), n))
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if n > 0:
			pick(focus)
		else:
			_confirm()
	elif k == KEY_BACKSPACE:
		_back()
	else:
		return
	get_viewport().set_input_as_handled()
