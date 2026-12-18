class_name TreasureCodex
extends Control
## 보물도감 (정비 화면의 "도감"): 이름난 보물을 종류별로 늘어놓고, 누르면 오른쪽에 그림·유래·효과를 보인다.
##   얻은 것      이름·그림·효과와 얻은 장, 지금 지닌 이
##   못 얻은 것   먹 그림자와 단서(items.json hint)만
##   이 이야기에서 얻을 길이 없는 것   "전해 오는 보물" — 내용은 보이되 모은 수에는 들지 않는다
## 쓰기: TreasureCodex.open(host, Campaign)

var cpn: Node
var kind := ""
var focus := ""

var _grid: HFlowContainer
var _lore: HFlowContainer
var _lore_head: Label
var _none: Label
var _detail: VBoxContainer
var _count: Label
var _tabs := {}


static func open(host: Node, campaign: Node) -> TreasureCodex:
	var c := TreasureCodex.new()
	c.cpn = campaign
	host.add_child(c)
	Sfx.play("ui_open")
	return c


## [얻은 수, 이 이야기에서 얻을 수 있는 수]. 이미 가진 것은 얻을 길이 없어도 센다.
static func counts(campaign: Node) -> Array:
	var got := 0
	var all := 0
	for id in Treasures.ids():
		if campaign.found.has(id):
			got += 1
			all += 1
		elif Treasures.source(campaign.data, id) >= 0:
			all += 1
	return [got, all]


func state_of(id: String) -> String:
	if cpn.found.has(id):
		return "found"
	return "hidden" if Treasures.source(cpn.data, id) >= 0 else "lore"


func _ready() -> void:
	name = "TreasureCodex"
	theme = InkUI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", InkUI.paper(22, 1.0))
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 60
	frame.offset_top = 36
	frame.offset_right = -60
	frame.offset_bottom = -36
	add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	frame.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	v.add_child(head)
	var t := InkUI.label("보물도감", 34)
	t.add_theme_font_override("font", InkUI.serif(800))
	head.add_child(t)
	_count = InkUI.label("", 20, InkUI.RED)
	_count.size_flags_vertical = Control.SIZE_SHRINK_END
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_count)
	for g in [["", "모두"]] + Treasures.GROUPS:
		var b := Button.new()
		b.name = "Kind_" + (String(g[0]) if g[0] != "" else "all")
		b.text = g[1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(76, 0)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_stylebox_override("pressed", InkUI.box(InkUI.RED, InkUI.INK, 2, 4, 8))
		b.add_theme_color_override("font_pressed_color", Color(0.98, 0.95, 0.9))
		b.add_theme_color_override("font_hover_pressed_color", Color(0.98, 0.95, 0.9))
		b.pressed.connect(show_kind.bind(String(g[0])))
		head.add_child(b)
		_tabs[g[0]] = b
	v.add_child(InkUI.rule())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	v.add_child(body)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 12)
	sc.add_child(lv)
	_grid = _flow()
	lv.add_child(_grid)
	_none = InkUI.label("이 이야기에서 얻을 수 있는 것이 없다", 16, InkUI.INK_SOFT)
	lv.add_child(_none)
	_lore_head = InkUI.label("전해 오는 보물 — 이 이야기에서는 얻을 길이 없다", 18, InkUI.INK_SOFT)
	lv.add_child(_lore_head)
	_lore = _flow()
	lv.add_child(_lore)
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", InkUI.box(Color(0.96, 0.94, 0.88), InkUI.INK_SOFT, 1, 4, 20))
	dp.custom_minimum_size = Vector2(440, 0)
	body.add_child(dp)
	var dsc := ScrollContainer.new()
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dp.add_child(dsc)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 10)
	dsc.add_child(_detail)
	v.add_child(InkUI.rule())
	var foot := HBoxContainer.new()
	v.add_child(foot)
	var tip := InkUI.label("보물을 누르면 내력과 효과가 보인다. 얻지 못한 보물은 단서만 보인다.", 16, InkUI.INK_SOFT)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(tip)
	var close := Button.new()
	close.name = "Close"
	close.text = "닫기 (Esc)"
	close.custom_minimum_size = Vector2(170, 48)
	close.add_theme_font_size_override("font_size", 20)
	close.pressed.connect(queue_free)
	foot.add_child(close)
	show_kind("")


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_theme_constant_override("h_separation", 10)
	f.add_theme_constant_override("v_separation", 10)
	return f


func show_kind(k: String) -> void:
	kind = k
	var list := Treasures.ids(k)
	if not focus in list:
		focus = ""
		for st in ["found", "hidden", "lore"]:       # 얻은 것부터 펼친다
			for id in list:
				if focus == "" and state_of(id) == st:
					focus = id
	_refresh()


func select(id: String) -> void:
	focus = id
	_refresh()


func _refresh() -> void:
	for k in _tabs:
		(_tabs[k] as Button).set_pressed_no_signal(k == kind)
	var n := counts(cpn)
	_count.text = "모은 보물 %d / %d" % n
	for box in [_grid, _lore, _detail]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	for id in Treasures.ids(kind):
		(_lore if state_of(id) == "lore" else _grid).add_child(_card(id))
	_grid.visible = _grid.get_child_count() > 0
	_none.visible = not _grid.visible
	_lore.visible = _lore.get_child_count() > 0
	_lore_head.visible = _lore.visible
	if focus != "":
		_show(focus)


func _card(id: String) -> Button:
	var st := state_of(id)
	var b := Button.new()
	b.name = "T_" + id
	b.custom_minimum_size = Vector2(142, 158)
	var bg := Color(0.98, 0.96, 0.91) if st == "found" else Color(0.9, 0.86, 0.78, 0.7)
	var edge := Treasures.color(id) if st == "found" else Color(0.6, 0.55, 0.48)
	b.add_theme_stylebox_override("normal", InkUI.box(bg, InkUI.RED if id == focus else edge, 3 if id == focus else 1, 4, 6))
	b.pressed.connect(select.bind(id))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var p := Treasures.picture(id, 100, st != "hidden")
	if st == "lore":
		p.modulate.a = 0.6
	v.add_child(p)
	var l := InkUI.label(InkUI.item_name(id) if st != "hidden" else "? ? ?", 17, Treasures.color(id) if st == "found" else InkUI.INK_SOFT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	return b


func _line(text: String, size: int, col: Color, center := false) -> Label:
	var l := InkUI.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_child(l)
	return l


func _show(id: String) -> void:
	var e: Dictionary = TroopRules.items[id]
	var st := state_of(id)
	_detail.add_child(Treasures.picture(id, 180, st != "hidden"))
	var kind_nm := String(InkUI.KIND_NAME.get(String(e.get("kind", "")), ""))
	if st == "hidden":
		_line("? ? ?", 30, InkUI.INK_SOFT, true).add_theme_font_override("font", InkUI.serif(800))
		_line(kind_nm, 16, InkUI.INK_SOFT, true)
		_detail.add_child(InkUI.rule())
		_line("단서", 18, InkUI.RED)
		_line(String(e.get("hint", "아직 알려진 것이 없다.")), 19, InkUI.INK)
		return
	_line(String(e.get("name", id)), 30, Treasures.color(id), true).add_theme_font_override("font", InkUI.serif(800))
	_line(String(e.get("hanja", "")), 19, InkUI.INK_SOFT, true)
	_line("%s · %s · %s" % [kind_nm, String(InkUI.RARITY_NAME.get(String(e.get("rarity", "")), "")),
		String({"history": "정사", "novel": "연의", "fiction": "창작"}.get(String(e.get("basis", "")), ""))], 16, InkUI.INK_SOFT, true)
	_detail.add_child(InkUI.rule())
	_line(String(e.get("description", "")), 19, InkUI.INK)
	if String(e.get("hint", "")) != "":
		_line(String(e["hint"]), 16, InkUI.INK_SOFT)
	_line("효과", 18, InkUI.RED)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.add_theme_font_size_override("normal_font_size", 17)
	r.text = InkUI.bonus_text(id) + Treasures.trait_lines(id)
	_detail.add_child(r)
	if Treasures.fits_line(id) != "":
		_line(Treasures.fits_line(id), 15, InkUI.INK_SOFT)
	_detail.add_child(InkUI.rule())
	var own := String(e.get("owner", ""))
	if own != "":
		_line("본래 주인  " + InkUI.gen_name(own), 16, InkUI.INK_SOFT)
	if st == "lore":
		_line("이 이야기에서는 얻을 길이 없다.", 16, InkUI.INK_SOFT)
		return
	_line("얻은 곳  제 %d 장 · %s" % [int(cpn.found[id]) + 1, _chapter_title(int(cpn.found[id]))], 16, InkUI.INK_SOFT)
	var who := "창고"
	for g in cpn.roster:
		if id in Growth.items_of(cpn.roster[g]):
			who = InkUI.gen_name(g)
	_line("지금  " + who, 16, InkUI.INK_SOFT)


func _chapter_title(i: int) -> String:
	var chs: Array = cpn.data.get("chapters", [])
	return String(chs[i].get("title", "")) if i >= 0 and i < chs.size() else ""


## 아래 깔린 정비 화면·지도가 글쇠에 반응하지 않게 먼저 받는다.
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode != KEY_F11:
		get_viewport().set_input_as_handled()
		if e.keycode == KEY_ESCAPE:
			queue_free()
