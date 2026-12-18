class_name TreasureReveal
extends Control
## 보물 획득 연출: 어두워진 지도 위로 두루마리가 좌우로 펼쳐지고 그림·이름·효과가 차례로 떠오른다.
## 한 번에 셋까지, 더 많으면 다음 두루마리로. 누르거나 Space 로 넘긴다 (auto 면 잠시 뒤).
## 쓰기: await TreasureReveal.play(ui, ["qinglong_yanyue"], Campaign.roster, _auto)

const PER := 3
var _go := false


static func play(host: Node, ids: Array, roster: Dictionary, auto := false) -> void:
	for i in range(0, ids.size(), PER):
		var r := TreasureReveal.new()
		host.add_child(r)
		await r._run(ids.slice(i, i + PER), roster, auto)
		r.queue_free()


func _run(ids: Array, roster: Dictionary, auto: bool) -> void:
	name = "TreasureReveal"
	theme = InkUI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.055, 0.045, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var w := 130.0 + 330.0 * ids.size()
	var h := 570.0
	var clip := Control.new()                      # 펼쳐진 만큼만 보이는 종이
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	var paper := PanelContainer.new()
	var sb := InkUI.box(InkUI.PAPER, Color(0.42, 0.3, 0.2), 0, 0, 34)
	sb.border_width_top = 12
	sb.border_width_bottom = 12
	sb.content_margin_left = 50
	sb.content_margin_right = 50
	paper.add_theme_stylebox_override("panel", sb)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(paper)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	paper.add_child(v)
	var t := InkUI.label("보물을 얻었다", 26, InkUI.RED)
	t.add_theme_font_override("font", InkUI.serif(800))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	v.add_child(row)
	var cards: Array = []
	for id in ids:
		var c := _card(String(id), roster)
		c.modulate.a = 0.0
		row.add_child(c)
		cards.append(c)
	var tip := InkUI.label("클릭 · Space 계속", 15, InkUI.INK_SOFT)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(tip)
	var rods: Array = []
	for i in 2:
		var rod := Panel.new()
		var rs := InkUI.box(Color(0.3, 0.17, 0.1), Color(0.14, 0.08, 0.05), 2, 9, 0)
		rs.shadow_color = Color(0, 0, 0, 0.4)
		rs.shadow_size = 8
		rod.add_theme_stylebox_override("panel", rs)
		rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rod)
		rods.append(rod)
	var lay := func(k: float) -> void:
		var mid := size / 2.0
		var ww := maxf(w * k, 4.0)
		clip.position = Vector2(mid.x - ww / 2.0, mid.y - h / 2.0)
		clip.size = Vector2(ww, h)
		paper.position = Vector2((ww - w) / 2.0, 0)
		paper.size = Vector2(w, h)
		for i in 2:
			rods[i].size = Vector2(26, h + 44)
			rods[i].position = Vector2(mid.x + (ww / 2.0) * (-1 if i == 0 else 1) - 13.0, mid.y - h / 2.0 - 22.0)
	lay.call(0.0)
	Sfx.play("reward")
	var tw := create_tween()
	tw.tween_method(lay, 0.0, 1.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for c in cards:
		tw.tween_callback(Sfx.play.bind("stamp"))
		tw.tween_property(c, "modulate:a", 1.0, 0.3)
	var el := 0.0
	while not _go and not (auto and el > 2.5):
		await get_tree().process_frame
		el += get_process_delta_time()
		if _go and tw.is_running():                # 첫 누름은 연출을 끝까지 보낸다
			_go = false
			tw.kill()
			lay.call(1.0)
			for c in cards:
				c.modulate.a = 1.0
	if tw.is_valid():
		tw.kill()
	var out := create_tween()
	out.tween_property(self, "modulate:a", 0.0, 0.2)
	await out.finished


func _card(id: String, roster: Dictionary) -> Control:
	var e: Dictionary = TroopRules.items.get(id, {})
	var v := VBoxContainer.new()
	v.name = "Got_" + id
	v.custom_minimum_size = Vector2(306, 0)
	v.add_theme_constant_override("separation", 6)
	v.add_child(Treasures.picture(id, 190))
	var who := ""
	for g in roster:
		if id in Growth.items_of(roster[g]):
			who = InkUI.gen_name(g)
	for a in [[String(e.get("name", id)), 32, Treasures.color(id)], [String(e.get("hanja", "")), 18, InkUI.INK_SOFT],
			[String(e.get("description", "")), 16, InkUI.INK], [InkUI.bonus_text(id), 15, InkUI.INK_SOFT],
			[("%s에게" % who) if who != "" else "창고에 넣었다", 17, InkUI.RED]]:
		var l := InkUI.label(String(a[0]), int(a[1]), a[2])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if int(a[1]) == 32:
			l.add_theme_font_override("font", InkUI.serif(800))
		v.add_child(l)
	return v


func _input(e: InputEvent) -> void:
	var key: bool = e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]
	var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	if key or click:
		_go = true
		get_viewport().set_input_as_handled()
