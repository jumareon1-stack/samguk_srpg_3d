class_name EdStyle
extends RefCounted
## EdCommon.theme() 위에 밝은 입력칸·버튼·목록·탭·팝업 모양을 더한다 (기본 테마의 어두운 칸 위에
## 먹색 글씨가 안 보이는 문제). 월드·시나리오 에디터가 쓴다.

const INK := Color(0.16, 0.13, 0.1)
const FIELD := Color(0.985, 0.97, 0.92)
const LINE := Color(0.62, 0.56, 0.45)
const RED := Color(0.62, 0.2, 0.14)


static func box(bg: Color, border := Color(0, 0, 0, 0), bw := 1, pad := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw if border.a > 0.0 else 0)
	s.set_corner_radius_all(3)
	s.content_margin_left = pad + 2
	s.content_margin_right = pad + 2
	s.content_margin_top = pad - 1
	s.content_margin_bottom = pad - 1
	return s


static func theme() -> Theme:
	var t := EdCommon.theme()
	var field := box(FIELD, LINE)
	var focus := box(Color(1, 1, 0.97), RED, 2)
	for cls in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", cls, field)
		t.set_stylebox("focus", cls, focus)
		t.set_stylebox("read_only", cls, box(Color(0.9, 0.87, 0.8), LINE))
		t.set_color("font_color", cls, INK)
		t.set_color("font_readonly_color", cls, Color(0.35, 0.3, 0.25))
		t.set_color("font_placeholder_color", cls, Color(0.55, 0.5, 0.42))
		t.set_color("caret_color", cls, INK)
		t.set_color("selection_color", cls, Color(0.85, 0.6, 0.4, 0.6))
	var btn := box(Color(0.86, 0.81, 0.7), LINE)
	var hov := box(Color(0.9, 0.86, 0.76), RED)
	var prs := box(Color(0.72, 0.62, 0.48), RED, 2)
	var dis := box(Color(0.88, 0.85, 0.79), Color(0.75, 0.7, 0.62))
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, btn)
		t.set_stylebox("hover", cls, hov)
		t.set_stylebox("pressed", cls, prs)
		t.set_stylebox("hover_pressed", cls, prs)
		t.set_stylebox("disabled", cls, dis)
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, cls, INK)
		t.set_color("font_disabled_color", cls, Color(0.55, 0.5, 0.45))
	for cls in ["CheckBox", "CheckButton"]:
		for sb in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
			t.set_stylebox(sb, cls, StyleBoxEmpty.new())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, cls, INK)
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
	t.set_stylebox("panel", "ItemList", field)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", box(Color(0.78, 0.45, 0.32, 0.55)))
	t.set_stylebox("selected_focus", "ItemList", box(Color(0.78, 0.4, 0.28, 0.7)))
	t.set_stylebox("hovered", "ItemList", box(Color(0.85, 0.75, 0.6, 0.4)))
	t.set_stylebox("hovered_selected", "ItemList", box(Color(0.78, 0.4, 0.28, 0.7)))
	t.set_stylebox("hovered_selected_focus", "ItemList", box(Color(0.78, 0.4, 0.28, 0.7)))
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	for c in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		t.set_color(c, "ItemList", INK)
	t.set_color("guide_color", "ItemList", Color(0, 0, 0, 0.06))
	var pop := box(Color(0.96, 0.93, 0.86), LINE)
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_stylebox("hover", "PopupMenu", box(Color(0.82, 0.62, 0.48, 0.6)))
	for c in ["font_color", "font_hover_color", "font_accelerator_color"]:
		t.set_color(c, "PopupMenu", INK)
	t.set_color("font_disabled_color", "PopupMenu", Color(0.55, 0.5, 0.45))
	t.set_stylebox("panel", "TooltipPanel", pop)
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_stylebox("panel", "TabContainer", box(Color(0.95, 0.92, 0.85), LINE))
	t.set_stylebox("tab_selected", "TabContainer", box(Color(0.95, 0.92, 0.85), RED, 2))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(0.83, 0.78, 0.67), LINE))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.89, 0.85, 0.76), LINE))
	for c in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		t.set_color(c, "TabContainer", INK)
	t.set_stylebox("panel", "AcceptDialog", box(Color(0.95, 0.92, 0.85), LINE, 1, 10))
	for w in [["embedded_border", RED], ["embedded_unfocused_border", LINE]]:
		var wb := box(Color(0.93, 0.9, 0.82), w[1], 2, 8)
		wb.set_expand_margin_all(6)
		wb.expand_margin_top = 34                          # 제목 줄까지 바탕을 깐다
		t.set_stylebox(w[0], "Window", wb)
	t.set_color("title_color", "Window", INK)
	t.set_constant("title_height", "Window", 30)
	t.set_color("font_color", "Label", INK)
	return t


## LineEdit that calls on_commit(text) when Enter is pressed or focus leaves (only if the text changed).
static func line(value: String, on_commit: Callable, placeholder := "") -> LineEdit:
	var le := LineEdit.new()
	le.text = value
	le.placeholder_text = placeholder
	le.set_meta("last", value)
	var commit := func(_x: String):
		if le.text != String(le.get_meta("last")):
			le.set_meta("last", le.text)
			on_commit.call(le.text)
	le.text_submitted.connect(commit)
	le.focus_exited.connect(commit.bind(""))
	return le


## Multi-line text with the same commit-on-leave rule.
static func text_area(value: String, on_commit: Callable, h := 90.0) -> TextEdit:
	var te := TextEdit.new()
	te.text = value
	te.custom_minimum_size = Vector2(0, h)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.set_meta("last", value)
	te.focus_exited.connect(func():
		if te.text != String(te.get_meta("last")):
			te.set_meta("last", te.text)
			on_commit.call(te.text))
	return te


static func option(items: Array, labels: Array, current: String, on_pick: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.fit_to_longest_item = false
	for i in items.size():
		ob.add_item(String(labels[i]))
		ob.set_item_metadata(i, items[i])
		if String(items[i]) == current:
			ob.select(i)
	if ob.selected < 0 and current != "":
		ob.add_item("? " + current)
		ob.set_item_metadata(ob.item_count - 1, current)
		ob.select(ob.item_count - 1)
	ob.item_selected.connect(func(i: int): on_pick.call(String(ob.get_item_metadata(i))))
	return ob


static func button(t: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


static func header(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", RED)
	return l


## 편집기 첫 화면들의 바탕: 옅은 수묵 산수 위에 제목과 한 줄 설명. 내용을 넣을 세로 상자를 돌려준다.
static func page(host: Control, title: String, note: String, width: float) -> VBoxContainer:
	host.theme = theme()
	var paper := ColorRect.new()
	paper.color = InkUI.PAPER
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(paper)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/backdrop/ink_river_vista.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate.a = 0.45
	host.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(cc)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(width, 0)
	v.add_theme_constant_override("separation", 16)
	cc.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	var t := InkUI.label(title, 46, InkUI.INK)
	t.add_theme_font_override("font", InkUI.serif(900))
	h.add_child(t)
	var n := InkUI.label(note, 18, InkUI.INK_SOFT)
	n.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(n)
	v.add_child(InkUI.rule())
	return v


## 낙관 글자가 붙은 큰 단추.
static func card(title: String, note: String, glyph: String, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 84)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = note
	for e in [["normal", Color(0.96, 0.93, 0.86, 0.92), LINE], ["hover", Color(0.99, 0.96, 0.89), RED], ["pressed", Color(0.88, 0.82, 0.7), RED], ["disabled", Color(0.9, 0.87, 0.8, 0.6), LINE]]:
		b.add_theme_stylebox_override(e[0], InkUI.box(e[1], e[2], 1 if e[0] == "normal" else 2, 6, 10))
	b.pressed.connect(cb)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14
	h.offset_right = -14
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", InkUI.box(InkUI.RED, Color(0.45, 0.12, 0.08), 2, 5, 2))
	p.custom_minimum_size = Vector2(54, 54)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gl := InkUI.label(glyph, 30, Color(0.98, 0.93, 0.86))
	gl.add_theme_font_override("font", InkUI.serif(700))
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(gl)
	h.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var t := InkUI.label(title, 22, InkUI.INK)
	t.add_theme_font_override("font", InkUI.serif(700))
	var n := InkUI.label(note, 16, InkUI.INK_SOFT)
	for l in [t, n]:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(l)
	return b
