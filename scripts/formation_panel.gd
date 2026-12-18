class_name FormationPanel
extends Control
## 정비 화면 (월드맵, 장 이야기가 끝나면 저절로 열린다): 왼쪽은 장수 명부 카드 — 초상·레벨·병종 단계·특성·성장 등급·
## 장비 세 칸(무기·방어구·보물)·장착 스킬. 오른쪽은 탭:
##   장수  고른 장수의 내력·능력치·특성·병종 숙련        장비  칸마다 지금 장비와 창고에서 바꿔 낄 것, 장비 창고
##   스킬  장착 칸을 누르고 배운 스킬을 눌러 바꾼다       상점  범용 장비를 금으로      전황  이번 전투의 목표·적 부대
## 장비는 끌어 옮기거나(드래그) 눌러 고른 뒤 장수 카드·창고를 눌러도 옮겨진다 (Campaign.equip: 제 칸에 들어가고 있던 것은
## 창고로). 이 장의 전투맵에 나오는 장수는 "출전", 나머지는 "대기". 명부가 빈 캠페인이면 맵의 아군을 읽기 전용으로 보인다.
## 닫으면 closed(go) — go=true 는 "출진" 단추.
## 쓰기: var p := FormationPanel.new(); p.setup(Campaign, go); ui.add_child(p); p.closed.connect(...)

signal closed(go: bool)

var cpn: Node                       # Campaign (autoload or a test instance): roster, storehouse, gold, equip(), current()
var go_mode := false
var map_units: Array = []           # this chapter's map, player side (dicts)
var deployed := {}                  # gid -> map unit dict
var extras: Array[String] = []      # player units on the map that are not roster generals (의용군 …)
var read_only := false              # empty roster: show the map's own line-up
var selected := ""                  # treasure picked by click, waiting for a target
var selected_from := "?"            # who holds the picked one ("" = storehouse)
var focus := ""                     # general shown on the right (traits, growth, skills)
const TABS := [["gen", "장수"], ["equip", "장비"], ["skill", "스킬"], ["shop", "상점"], ["battle", "전황"]]
var tab := "gen"
var skill_slot := 0                 # 스킬 탭: 바꿀 장착 칸
var map_data := {}                  # 이 장의 전투맵

var _cards: GridContainer
var _store: HFlowContainer
var _store_panel: PanelContainer
var _detail: RichTextLabel
var _gold: Label
var _tab_btns := {}
var _equip_box: VBoxContainer        # 장비 탭: 창고 + 장비 설명
var _item_info: RichTextLabel
var _item_pic: Control               # 이름난 보물의 그림 (Treasures.picture)
var _hint: Label
var _extra_lbl: Label
var _skills_box: VBoxContainer
var _dscroll: ScrollContainer


func setup(campaign: Node, go := false) -> void:
	cpn = campaign
	go_mode = go
	TroopRules.load_data()
	var ch: Dictionary = cpn.current()
	map_units = []
	deployed = {}
	extras = []
	var map_id := String(ch.get("battle", ""))
	var m: Variant = BattleGrid.read_json("res://data/maps/%s.json" % map_id) if map_id != "" and \
		FileAccess.file_exists("res://data/maps/%s.json" % map_id) else null
	if m is Dictionary:                        # 전역도에서 고른 계책이 입혀진 맵
		m = BattlePlan.patched("res://data/maps/%s.json" % map_id, cpn.plans.get(map_id, []) if "plans" in cpn else [])
	map_data = m if m is Dictionary else {}
	if m is Dictionary:
		for d in m.get("units", []):
			if String(d.get("side", "")) != "player":
				continue
			map_units.append(d)
			var gid := TroopRules.general_id(d)
			if gid != "" and not deployed.has(gid):
				deployed[gid] = d
			elif gid == "":
				extras.append(String(d.get("name", "?")))
	read_only = (cpn.roster as Dictionary).is_empty()
	if is_inside_tree():
		_refresh()


func _ready() -> void:
	theme = InkUI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.06, 0.04, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", InkUI.paper(20, 1.0))
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 60
	frame.offset_top = 36
	frame.offset_right = -60
	frame.offset_bottom = -36
	add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	frame.add_child(v)
	# header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	v.add_child(head)
	var ht := InkUI.label("정비", 34)
	ht.add_theme_font_override("font", InkUI.serif(800))
	head.add_child(ht)
	var ch: Dictionary = cpn.current() if cpn else {}
	var sub := InkUI.label("제 %d 장 · %s" % [int(cpn.chapter) + 1 if cpn else 1,
		String(ch.get("battle_title", ch.get("title", "")))], 20, InkUI.INK_SOFT)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(sub)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_gold = InkUI.label("", 22, InkUI.RED)
	head.add_child(_gold)
	v.add_child(_rule())
	# body: cards | storehouse + detail
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	v.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sc)
	_cards = GridContainer.new()
	_cards.columns = 2
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("h_separation", 12)
	_cards.add_theme_constant_override("v_separation", 12)
	sc.add_child(_cards)
	_extra_lbl = InkUI.label("", 16, InkUI.INK_SOFT)
	_extra_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_extra_lbl)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(500, 0)
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	right.add_child(tabs)
	for t in TABS:
		if read_only and t[0] in ["equip", "skill", "shop"]:
			continue
		var b := Button.new()
		b.name = "Tab_" + String(t[0])
		b.text = t[1]
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_stylebox_override("pressed", InkUI.box(InkUI.RED, InkUI.INK, 2, 4, 8))
		b.add_theme_color_override("font_pressed_color", Color(0.98, 0.95, 0.9))
		b.add_theme_color_override("font_hover_pressed_color", Color(0.98, 0.95, 0.9))
		b.pressed.connect(show_tab.bind(String(t[0])))
		tabs.add_child(b)
		_tab_btns[t[0]] = b
	if not read_only:                        # 보물도감은 화면 전체로 열린다
		var cb := Button.new()
		cb.name = "Codex"
		cb.text = "도감"
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.add_theme_font_size_override("font_size", 19)
		cb.tooltip_text = "보물도감"
		cb.pressed.connect(open_codex)
		tabs.add_child(cb)
	_equip_box = VBoxContainer.new()
	_equip_box.add_theme_constant_override("separation", 6)
	_store_panel = PanelContainer.new()
	_store_panel.add_theme_stylebox_override("panel", InkUI.box(InkUI.PAPER_DARK, InkUI.INK_SOFT, 2, 4, 10))
	_store_panel.custom_minimum_size = Vector2(0, 130)
	_store_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_store_panel.gui_input.connect(_target_click.bind(""))
	_store_panel.set_drag_forwarding(Callable(), _can_drop, _drop.bind(""))
	_equip_box.add_child(InkUI.label("장비 창고", 18, InkUI.INK_SOFT))
	_equip_box.add_child(_store_panel)
	_item_info = _rich("", 15)
	_item_info.fit_content = false
	_item_info.scroll_active = true
	_item_info.mouse_filter = Control.MOUSE_FILTER_STOP
	_item_info.custom_minimum_size = Vector2(0, 118)
	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", 10)
	_item_pic = Control.new()
	_item_pic.custom_minimum_size = Vector2(104, 104)
	_item_pic.visible = false
	ih.add_child(_item_pic)
	_item_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ih.add_child(_item_info)
	_equip_box.add_child(ih)
	var ssc := ScrollContainer.new()
	ssc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ssc.mouse_filter = Control.MOUSE_FILTER_PASS
	_store_panel.add_child(ssc)
	_store = HFlowContainer.new()
	_store.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_store.add_theme_constant_override("h_separation", 6)
	_store.add_theme_constant_override("v_separation", 6)
	_store.mouse_filter = Control.MOUSE_FILTER_PASS
	ssc.add_child(_store)
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", InkUI.box(Color(0.96, 0.94, 0.88), InkUI.INK_SOFT, 1, 4, 12))
	dp.custom_minimum_size = Vector2(0, 200)
	dp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(dp)
	var dsc := ScrollContainer.new()
	_dscroll = dsc
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dp.add_child(dsc)
	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 6)
	dsc.add_child(dv)
	_detail = RichTextLabel.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.bbcode_enabled = true
	_detail.fit_content = true
	_detail.add_theme_font_size_override("normal_font_size", 17)
	_detail.add_theme_font_size_override("bold_font_size", 21)
	_detail.add_theme_color_override("default_color", InkUI.INK)
	_detail.add_theme_font_override("bold_font", InkUI.font())
	dv.add_child(_detail)
	_skills_box = VBoxContainer.new()
	_skills_box.name = "Skills"
	_skills_box.add_theme_constant_override("separation", 3)
	dv.add_child(_skills_box)
	right.add_child(_equip_box)
	# footer
	v.add_child(_rule())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	_hint = InkUI.label("", 16, InkUI.INK_SOFT)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_hint)
	var close := Button.new()
	close.text = "닫기 (Esc)" if not go_mode else "지도 보기 (Esc)"
	close.custom_minimum_size = Vector2(170, 52)
	close.add_theme_font_size_override("font_size", 20)
	close.pressed.connect(func(): _close(false))
	foot.add_child(close)
	if go_mode:
		var go := Button.new()
		go.name = "Go"
		go.text = "출진"
		go.custom_minimum_size = Vector2(200, 52)
		go.add_theme_font_size_override("font_size", 24)
		InkUI.seal(go)
		go.pressed.connect(func(): _close(true))
		foot.add_child(go)
	for a in OS.get_cmdline_user_args():         # preview: --formpick=<item id> shows it picked
		if a.begins_with("--formpick="):
			selected = a.get_slice("=", 1)
		if a.begins_with("--formfocus="):
			focus = a.get_slice("=", 1)
		if a.begins_with("--formtab="):          # preview: --formtab=gen|equip|skill|shop|battle
			tab = a.get_slice("=", 1)
		if a == "--formshop":
			tab = "shop"
	if read_only:
		tab = "battle"
	elif not cpn.roster.has(focus) and not order().is_empty():
		focus = order()[0]
	_refresh()
	for a in OS.get_cmdline_user_args():         # preview: --formscroll=<px> scrolls the info pane (skills list)
		if a.begins_with("--formscroll="):
			await get_tree().process_frame
			await get_tree().process_frame
			_dscroll.scroll_vertical = int(a.get_slice("=", 1))


func _rule() -> Control:
	var r := ColorRect.new()
	r.color = Color(InkUI.INK.r, InkUI.INK.g, InkUI.INK.b, 0.55)
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _close(go: bool) -> void:
	closed.emit(go)
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			if selected != "":
				selected = ""
				selected_from = "?"
				_refresh()
			else:
				_close(false)
		get_viewport().set_input_as_handled()     # the world map underneath must not react (Tab, Space)


# ------------------------------------------------------------------ content

## Roster ids in display order: deployed (map order) first, then the rest by level.
func order() -> Array:
	var out: Array = []
	for gid in deployed:
		if cpn.roster.has(gid):
			out.append(gid)
	var rest: Array = []
	for gid in cpn.roster:
		if not gid in out:
			rest.append(gid)
	rest.sort_custom(func(a, b): return int(cpn.roster[a].get("glv", 1)) > int(cpn.roster[b].get("glv", 1)))
	out.append_array(rest)
	return out


func _refresh() -> void:
	if _cards == null or cpn == null:
		return
	for box in [_cards, _store]:
		for c in box.get_children():
			box.remove_child(c)          # free the names now (rebuilt cards keep Card_<gid> / Item_<id>)
			c.queue_free()
	_gold.text = "금 %d" % int(cpn.gold)
	if read_only:
		for d in map_units:
			var gid := TroopRules.general_id(d)
			if gid != "":
				_cards.add_child(_card_readonly(d, gid))
		_hint.text = "이 이야기에는 장수 명부가 없어, 전투맵의 기본 편성으로 싸운다. Esc 닫기"
		_store.add_child(InkUI.label("(명부 없음)", 16, InkUI.INK_SOFT))
	else:
		for gid in order():
			_cards.add_child(_card(gid))
		for id in cpn.storehouse:
			_store.add_child(_chip(String(id), ""))
		if cpn.storehouse.is_empty():
			var l := InkUI.label("비어 있음", 16, InkUI.INK_SOFT)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_store.add_child(l)
		_hint.text = ("「%s」을(를) 줄 장수 카드나 창고를 누르세요. (Esc 취소)" % InkUI.item_name(selected)) if selected != "" \
			else "장수 카드를 누르고 오른쪽 탭에서 정보를 보거나 장비·스킬을 바꾼다. 장비는 끌어 옮겨도 된다."
	var ex := {}
	for n in extras:
		ex[n] = int(ex.get(n, 0)) + 1
	var parts: Array[String] = []
	for n in ex:
		parts.append(n + ("" if ex[n] == 1 else " ×%d" % ex[n]))
	_extra_lbl.text = ("함께 나가는 부대: " + ", ".join(parts)) if not parts.is_empty() else ""
	_extra_lbl.visible = not parts.is_empty()
	if selected != "":
		_show_item(selected)
	elif _item_info.text == "":
		_item_info.text = "[color=#6b5a4a]장비에 마우스를 올리면 효과가 보인다.[/color]"
	_render_tab()


func _card_shell(deployed_here: bool) -> PanelContainer:
	var card := PanelContainer.new()
	var hot := selected != "" and not read_only
	card.add_theme_stylebox_override("panel", InkUI.box(Color(0.97, 0.95, 0.9) if not hot else Color(0.99, 0.93, 0.86),
		InkUI.RED if deployed_here else InkUI.INK_SOFT, 2 if deployed_here else 1, 5, 10))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(440, 190)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	return card


func _portrait(name: String) -> Control:
	var tex := Portraits.for_name(name)
	if tex:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.custom_minimum_size = Vector2(104, 136)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return t
	var p := PanelContainer.new()            # no portrait: a seal with the first character
	p.add_theme_stylebox_override("panel", InkUI.box(Color(0.88, 0.84, 0.74), InkUI.INK_SOFT, 1, 4, 0))
	p.custom_minimum_size = Vector2(104, 136)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := InkUI.label(name.left(1), 54, InkUI.INK_SOFT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


func _stamp(on: bool) -> Label:
	var l := InkUI.label("출전" if on else "대기", 15, Color(0.98, 0.95, 0.9) if on else InkUI.INK_SOFT)
	l.add_theme_stylebox_override("normal", InkUI.box(InkUI.RED if on else Color(0, 0, 0, 0),
		InkUI.RED if on else InkUI.INK_SOFT, 1, 3, 3))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _troop_line(d: Dictionary, tier: int) -> String:
	var kind := String(d.get("troop", ""))
	var info := TroopRules.level_info(kind, tier)
	var nm := String(info.get("name", TroopRules.troop(kind).get("name", kind)))
	var top := TroopRules.levels(kind).size()
	return "병종 %s · %d단계%s" % [nm, tier, (" / %d" % top) if top > 0 else ""]


func _card(gid: String) -> Control:
	var r: Dictionary = cpn.roster[gid]
	var on := deployed.has(gid)
	var card := _card_shell(on)
	card.name = "Card_" + gid
	if gid == focus and tab in ["gen", "equip", "skill"]:    # 오른쪽에 보이는 장수
		card.add_theme_stylebox_override("panel", InkUI.box(Color(0.99, 0.92, 0.8), InkUI.RED if on else InkUI.INK, 4, 5, 8))
	card.gui_input.connect(_target_click.bind(gid))
	card.set_drag_forwarding(Callable(), _can_drop, _drop.bind(gid))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(h)
	var nm := InkUI.gen_name(gid)
	h.add_child(_portrait(nm))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(top)
	top.add_child(InkUI.label(nm, 24))
	top.add_child(_stamp(on))
	# 장수 레벨 + 다음 레벨까지
	var glv := int(r.get("glv", 1))
	var total := int(r.get("total", 0))
	var lo := Growth.exp_for_level(glv)
	var hi := Growth.exp_for_level(glv + 1)
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	lv.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(lv)
	lv.add_child(InkUI.label("장수 Lv %d" % glv, 18))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(130, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if glv >= Growth.MAX_LV:
		bar.max_value = 1
		bar.value = 1
	else:
		bar.max_value = hi - lo
		bar.value = clampi(total - lo, 0, hi - lo)
	lv.add_child(bar)
	lv.add_child(InkUI.label("최고" if glv >= Growth.MAX_LV else "%d / %d" % [total - lo, hi - lo], 15, InkUI.INK_SOFT))
	# 병종 단계
	var tier := int(r.get("tier", 1))
	v.add_child(InkUI.label(_troop_line(deployed[gid], tier) if on else "병종 %d단계 (이번 전투엔 나가지 않음)" % tier,
		16, InkUI.INK_SOFT))
	# 특성 (고유 붉게) · 성장 등급
	var tl := _rich(traits_bb(gid, glv), 15)
	v.add_child(tl)
	v.add_child(_rich(growth_bb(gid), 14))
	# 장비 세 칸
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4)
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(flow)
	var eq: Dictionary = r.get("equip", {})
	for slot in Growth.SLOTS:
		var id := String(eq.get(slot, ""))
		if id != "":
			flow.add_child(_chip(id, gid))
		else:
			var l := InkUI.label("%s —" % Growth.SLOT_NAME[slot], 15, Color(0.55, 0.5, 0.45))
			l.add_theme_stylebox_override("normal", InkUI.box(Color(0, 0, 0, 0), Color(0.7, 0.65, 0.58), 1, 4, 5))
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.add_child(l)
	# 장착 스킬
	var sk: Array = r.get("skills_equipped", [])
	var names: Array[String] = []
	for id in sk:
		names.append(("◆" if SkillDB.is_passive(String(id)) else "▶") + SkillDB.name_of(String(id)))
	v.add_child(_rich("[color=#6b5a4a]스킬[/color] %s  [color=#8a7a6a](%d/%d 배움)[/color]" % [
		" · ".join(names) if not names.is_empty() else "—", sk.size(), (r.get("skills_learned", []) as Array).size()], 15))
	return card


func _rich(bb: String, size := 15) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_font_size_override("normal_font_size", size)
	t.add_theme_font_size_override("bold_font_size", size)
	t.add_theme_font_override("bold_font", InkUI.font())
	t.add_theme_color_override("default_color", InkUI.INK)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.text = bb
	return t


## "[고유 무성★] 신속(상) 위풍(중)" — the unique in red (★ = awakened), generics with their grade.
static func traits_bb(gid: String, glv: int) -> String:
	var ts := Growth.trait_state(gid, glv)
	var parts: Array[String] = []
	if String(ts["unique"]) != "":
		parts.append("[b][color=#a3271c]%s%s[/color][/b]" % [String(TroopRules.traits.get(String(ts["unique"]), {}).get("name", ts["unique"])),
			"★" if bool(ts["awakened"]) else ""])
	for t in ts["order"]:
		parts.append("%s[color=#8a7a6a](%s)[/color]" % [String(TroopRules.traits.get(String(t), {}).get("name", t)), String(ts["generic"][t])])
	return "[color=#6b5a4a]특성[/color] " + (" ".join(parts) if not parts.is_empty() else "—")


## "성장 통A 무S 지C 정D 매B" coloured by grade.
static func growth_bb(gid: String) -> String:
	const COL := {"S": "a3271c", "A": "b5651d", "B": "4a3c30", "C": "6b5a4a", "D": "9a8a7a"}
	var g := Growth.grades(gid)
	var parts: Array[String] = []
	for k in Growth.STATS:
		var gr := String(g.get(k, "B"))
		parts.append("%s[color=#%s][b]%s[/b][/color]" % [String(Growth.STAT_NAME[k]).left(1), COL.get(gr, "4a3c30"), gr])
	return "[color=#6b5a4a]성장[/color] " + " ".join(parts)


func _card_readonly(d: Dictionary, gid: String) -> Control:
	var card := _card_shell(true)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var nm := String(d.get("name", InkUI.gen_name(gid)))
	h.add_child(_portrait(nm))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	top.add_child(InkUI.label(nm, 24))
	top.add_child(_stamp(true))
	v.add_child(InkUI.label(_troop_line(d, int(d.get("level", 1))), 16, InkUI.INK_SOFT))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	v.add_child(flow)
	for id in TroopRules.items_for(d, gid):
		var c := _chip(String(id), gid)
		c.disabled = true
		flow.add_child(c)
	return card


func _chip(id: String, holder: String) -> Button:
	var e: Dictionary = TroopRules.items.get(id, {})
	var b := Button.new()
	b.name = "Item_" + id
	b.text = InkUI.item_name(id)
	b.add_theme_font_size_override("font_size", 16)
	var col: Color = InkUI.RARITY_COL.get(String(e.get("rarity", "common")), InkUI.INK)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_disabled_color", col)
	b.add_theme_stylebox_override("disabled", InkUI.box(Color(0.95, 0.92, 0.85), Color(0.6, 0.55, 0.48), 1, 4, 6))
	if id == selected:
		b.add_theme_stylebox_override("normal", InkUI.box(Color(0.98, 0.86, 0.78), InkUI.RED, 3, 4, 6))
	else:
		b.add_theme_stylebox_override("normal", InkUI.box(Color(0.98, 0.96, 0.91), col, 1, 4, 6))
	if holder != "" and not read_only and not TroopRules.item_fits(id, _cls_of(holder)):
		b.text += " (부적합)"
	b.tooltip_text = "%s — %s" % [b.text, InkUI.bonus_text(id)]
	b.mouse_entered.connect(func(): if selected == "": _show_item(id))
	if not read_only:
		b.pressed.connect(func():
			if selected != "" and selected != id:      # something picked: clicking any chip of a holder gives it there
				move_item(selected, holder)
				return
			selected = "" if selected == id else id
			selected_from = holder if selected != "" else "?"
			_refresh.call_deferred())
		b.set_drag_forwarding(_drag_item.bind(id, holder), _can_drop, _drop.bind(holder))
	return b


func _show_item(id: String) -> void:
	var e: Dictionary = TroopRules.items.get(id, {})
	var who := ""
	for g in cpn.roster:
		if id in Growth.items_of(cpn.roster[g]):
			who = InkUI.gen_name(g)
	var col: Color = InkUI.RARITY_COL.get(String(e.get("rarity", "common")), InkUI.INK)
	for c in _item_pic.get_children():
		c.queue_free()
	_item_pic.visible = Growth.is_named(id)
	if _item_pic.visible:
		_item_pic.add_child(Treasures.picture(id, 104))
	_item_info.text = "[b][color=#%s]%s[/color][/b]  %s\n[color=#6b5a4a]%s · %s%s%s[/color]\n%s%s\n\n[color=#4a3c30]%s[/color]%s" % [
		col.to_html(false), String(e.get("name", id)), String(e.get("hanja", "")),
		String(InkUI.KIND_NAME.get(String(e.get("kind", "")), Growth.SLOT_NAME.get(Growth.slot_of(id), "보물"))),
		String(e.get("grade", InkUI.RARITY_NAME.get(String(e.get("rarity", "")), ""))),
		(" · 지닌 이: " + who) if who != "" else (" · 창고" if id in cpn.storehouse else ""),
		(" · 값 %d" % int(e.get("price", 0))) if int(e.get("price", 0)) > 0 else "",
		InkUI.bonus_text(id), Treasures.trait_lines(id), String(e.get("description", "")),
		("\n[color=#8a7a6a]%s[/color]" % Treasures.fits_line(id)) if Treasures.fits_line(id) != "" else ""]


func _cls_of(gid: String) -> String:
	var d: Dictionary = deployed.get(gid, {})
	if d.is_empty():
		var g: Dictionary = TroopRules.gens.get(gid, {})
		return TroopRules.klass(String(g.get("troop", "infantry")))
	return TroopRules.klass(TroopBlock.troop_for(d))


func _clear_skills() -> void:
	for c in _skills_box.get_children():
		_skills_box.remove_child(c)
		c.queue_free()


# ------------------------------------------------------------------ 오른쪽 탭

func show_tab(id: String) -> void:
	if not _tab_btns.has(id):
		return
	tab = id
	skill_slot = 0
	_dscroll.scroll_vertical = 0
	_refresh.call_deferred()


## 장수를 고른다 (카드). 상점·전황을 보던 중이면 장수 탭으로.
func show_gen(gid: String) -> void:
	if not cpn.roster.has(gid):
		return
	if gid != focus:
		skill_slot = 0
		_dscroll.scroll_vertical = 0
	focus = gid
	if not tab in ["gen", "equip", "skill"]:
		tab = "gen"
	_refresh.call_deferred()


func open_codex() -> TreasureCodex:
	return TreasureCodex.open(self, cpn)


func show_shop() -> void:
	show_tab("shop")


func _render_tab() -> void:
	for t in _tab_btns:
		(_tab_btns[t] as Button).set_pressed_no_signal(t == tab)
	_equip_box.visible = tab == "equip" or tab == "shop"
	_clear_skills()
	match tab:
		"shop": _tab_shop()
		"battle": _tab_battle()
		_:
			if not cpn.roster.has(focus):
				_detail.text = "[color=#6b5a4a]장수 카드를 누르세요.[/color]"
				return
			match tab:
				"equip": _tab_equip(focus)
				"skill": _tab_skill(focus)
				_: _tab_gen(focus)


func _head(gid: String) -> String:
	return "[b]%s[/b]  [color=#6b5a4a]장수 Lv %d[/color]" % [InkUI.gen_name(gid), int(cpn.roster[gid].get("glv", 1))]


## 장수: 내력·능력치·특성(설명)·성장·숙련.
func _tab_gen(gid: String) -> void:
	var r: Dictionary = cpn.roster[gid]
	var rec: Dictionary = TroopRules.gens.get(gid, {})
	var glv := int(r.get("glv", 1))
	var ts := Growth.trait_state(gid, glv)
	var lines: Array[String] = [_head(gid)]
	var who: Array[String] = []
	for k in ["hanja", "zi", "years"]:
		if String(rec.get(k, "")) != "":
			who.append(String(rec[k]))
	if not who.is_empty():
		lines.append("[color=#6b5a4a]%s[/color]" % " · ".join(who))
	var st := Growth.grown_stats(gid, glv)
	var g := Growth.grades(gid)
	var sp: Array[String] = []
	for k in Growth.STATS:
		sp.append("%s [b]%d[/b][color=#a3271c]%s[/color]" % [Growth.STAT_NAME[k], int(st.get(k, 0)), String(g.get(k, "B"))])
	lines.append("\n" + "   ".join(sp) + "\n[color=#8a7a6a]글자는 성장 등급 (S가 가장 빨리 자란다)[/color]\n")
	if String(ts["unique"]) != "":
		var u: Dictionary = TroopRules.traits.get(String(ts["unique"]), {})
		lines.append("[b][color=#a3271c]고유 · %s[/color][/b] %s\n%s" % [String(u.get("name", "")),
			"[color=#a3271c](각성)[/color]" if bool(ts["awakened"]) else "[color=#8a7a6a](Lv%d 각성)[/color]" % int(RulesData.num("growth", "unique_awaken", 15)),
			String(u.get("description", ""))])
		if String(u.get("awaken_desc", "")) != "":
			lines.append("[color=#8a7a6a]각성: %s[/color]" % String(u["awaken_desc"]))
	for t in ts["order"]:
		var td: Dictionary = TroopRules.traits.get(String(t), {})
		lines.append("[b]%s[/b] [color=#8a7a6a]%s급 ×%.2f[/color] — %s" % [String(td.get("name", t)), String(ts["generic"][t]),
			Growth.trait_mult(String(ts["generic"][t])), String(td.get("description", ""))])
	var ap: Array[String] = []
	for fam in (r.get("mastery", {}) as Dictionary):
		ap.append("%s %d" % [String(TroopRules.APT_FAMILY_NAME.get(fam, fam)), int(r["mastery"][fam])])
	if not ap.is_empty():
		lines.append("\n[color=#6b5a4a]병종 숙련[/color] " + ", ".join(ap))
	if String(rec.get("career", "")) != "":
		lines.append("\n[b]내력[/b]\n[color=#4a3c30]%s[/color]" % String(rec["career"]))
	_detail.text = "\n".join(lines)


## 장비: 칸마다 지금 낀 것(벗기기)과 창고에서 그 칸에 맞는 것(끼우기).
func _tab_equip(gid: String) -> void:
	_detail.text = _head(gid) + "\n[color=#6b5a4a]창고의 장비를 누르면 바로 갈아 낀다. 끼던 것은 창고로 돌아간다.[/color]"
	var eq: Dictionary = cpn.roster[gid].get("equip", {})
	for slot in Growth.SLOTS:
		var cur := String(eq.get(slot, ""))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var l := InkUI.label("%s  %s" % [Growth.SLOT_NAME[slot], InkUI.item_name(cur) if cur != "" else "— 비었음"], 18, InkUI.RED if cur != "" else InkUI.INK_SOFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		if cur != "":
			var off := Button.new()
			off.name = "Off_" + slot
			off.text = "벗기기"
			off.add_theme_font_size_override("font_size", 15)
			off.pressed.connect(func(): give(cur, "", gid))
			off.mouse_entered.connect(_show_item.bind(cur))
			h.add_child(off)
		_skills_box.add_child(h)
		if cur != "":
			_skills_box.add_child(_small("    " + InkUI.bonus_text(cur)))
		var seen := {}
		for id in cpn.storehouse:
			var sid := String(id)
			if Growth.slot_of(sid) != slot or seen.has(sid):
				continue
			seen[sid] = true
			var b := _list_button("Give_" + sid, "→ %s%s   %s" % [InkUI.item_name(sid), "" if TroopRules.item_fits(sid, _cls_of(gid)) else " (부적합: 효과 절반)", InkUI.bonus_text(sid)])
			b.pressed.connect(func(): give(sid, gid, ""))
			b.mouse_entered.connect(_show_item.bind(sid))
			_skills_box.add_child(b)
		if seen.is_empty():
			_skills_box.add_child(_small("    창고에 이 칸에 낄 것이 없다"))


## 장비 한 점을 옮기고 다시 그린다 (지금 탭 그대로).
func give(id: String, to: String, from: String) -> void:
	selected_from = from
	move_item(id, to)


## 스킬: 장착 칸 셋을 눌러 고르고, 배운 스킬을 누르면 그 칸에 들어간다.
func _tab_skill(gid: String) -> void:
	var r: Dictionary = cpn.roster[gid]
	var eqd: Array = r.get("skills_equipped", [])
	var n := int(RulesData.num("growth", "skill_slots", 3))
	_detail.text = _head(gid) + "\n[color=#6b5a4a]바꿀 칸을 누른 뒤 아래에서 새 스킬을 누른다. 낀 스킬을 다시 누르면 빠진다.  ◆패시브(늘 발동) ▶액티브(직접 사용)[/color]"
	if eqd.size() < n and skill_slot > eqd.size():
		skill_slot = eqd.size()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	_skills_box.add_child(h)
	for i in n:
		var b := Button.new()
		b.name = "Slot_%d" % i
		b.text = "%d. %s" % [i + 1, _skill_label(String(eqd[i])) if i < eqd.size() else "빈 칸"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 46)
		b.add_theme_font_size_override("font_size", 17)
		if i == skill_slot:
			b.add_theme_stylebox_override("normal", InkUI.box(Color(0.99, 0.9, 0.78), InkUI.RED, 3, 4, 6))
		if i < eqd.size():
			b.tooltip_text = SkillDB.line(String(eqd[i]))
		b.pressed.connect(func():
			skill_slot = mini(i, (cpn.roster[gid]["skills_equipped"] as Array).size())
			_refresh.call_deferred())
		h.add_child(b)
	var learned: Array = r.get("skills_learned", [])
	for kind in [["고유", func(s): return String(SkillDB.get_s(s).get("owner", "")) != ""],
			["액티브", func(s): return String(SkillDB.get_s(s).get("owner", "")) == "" and not SkillDB.is_passive(s)],
			["패시브", func(s): return String(SkillDB.get_s(s).get("owner", "")) == "" and SkillDB.is_passive(s)]]:
		var ids := learned.map(func(x): return String(x)).filter(kind[1])
		if ids.is_empty():
			continue
		_skills_box.add_child(InkUI.label("%s (%d)" % [kind[0], ids.size()], 17, InkUI.RED))
		for sid in ids:
			var b := _list_button("Skill_" + sid, ("● " if sid in eqd else "") + _skill_label(sid))
			if sid in eqd:
				b.add_theme_stylebox_override("normal", InkUI.box(Color(0.99, 0.92, 0.82), InkUI.RED, 2, 4, 5))
			b.pressed.connect(pick_skill.bind(gid, sid))
			_skills_box.add_child(b)
			_skills_box.add_child(_small("    " + SkillDB.line(sid)))


func _skill_label(sid: String) -> String:
	return ("◆ " if SkillDB.is_passive(sid) else "▶ ") + SkillDB.name_of(sid)


## 고른 칸에 스킬을 넣는다. 이미 낀 스킬이면 뺀다.
func pick_skill(gid: String, sid: String) -> void:
	var cur: Array = (cpn.roster[gid].get("skills_equipped", []) as Array).duplicate()
	if sid in cur:
		cur.erase(sid)
		skill_slot = cur.size()               # 빈 칸이 다음 자리
	elif skill_slot < cur.size():
		cur[skill_slot] = sid
	else:
		cur.append(sid)
		skill_slot = mini(cur.size(), int(RulesData.num("growth", "skill_slots", 3)) - 1)
	cpn.set_skills(gid, cur)
	Sfx.play("equip")
	_refresh.call_deferred()


## 상점: 이 장에 파는 범용 장비.
func _tab_shop() -> void:
	_detail.text = "[b]상점[/b]  [color=#6b5a4a]범용 장비를 금으로 산다 (산 것은 창고로). 금 %d[/color]" % int(cpn.gold)
	for id in cpn.shop_items():
		var sid := String(id)
		var e: Dictionary = TroopRules.items[sid]
		var b := _list_button("Buy_" + sid, "%s  %s · %s — 금 %d" % [String(e.get("name", sid)), Growth.SLOT_NAME.get(Growth.slot_of(sid), ""), InkUI.bonus_text(sid), int(e.get("price", 0))])
		b.disabled = int(cpn.gold) < int(e.get("price", 0))
		b.mouse_entered.connect(_show_item.bind(sid))
		b.pressed.connect(func():
			if cpn.buy(sid):
				Sfx.play("coin")
				_refresh.call_deferred())
		_skills_box.add_child(b)


## 전황: 이번 전투의 목표·제한 턴·적 부대.
func _tab_battle() -> void:
	if map_data.is_empty():
		_detail.text = "[color=#6b5a4a]이 장에는 전투가 없다.[/color]"
		return
	var rules: Dictionary = map_data.get("rules", {})
	var lines: Array[String] = ["[b]%s[/b]" % String(map_data.get("name", "")), String(map_data.get("objective", ""))]
	var map_id := String(cpn.current().get("battle", ""))
	if "plans" in cpn and cpn.plans.has(map_id):
		lines.append("[color=#a3271c]계책[/color]  " + BattlePlan.summary(map_id, cpn.plans[map_id]))
	var info: Array[String] = []
	if int(rules.get("turn_limit", 0)) > 0:
		info.append("제한 %d턴" % int(rules["turn_limit"]))
	var wx := String(rules.get("weather", ""))
	if wx != "":
		info.append("날씨 " + String({"clear": "맑음", "rain": "비", "snow": "눈", "heat": "폭염", "night": "밤", "sandstorm": "모래바람"}.get(wx, wx)))
	if not info.is_empty():
		lines.append("[color=#6b5a4a]%s[/color]" % " · ".join(info))
	var named: Array[String] = []
	var plain := {}
	for d in map_data.get("units", []):
		if String(d.get("side", "")) != "enemy":
			continue
		var gid := TroopRules.general_id(d)
		var kind := String(d.get("troop", ""))
		var troop := String(TroopRules.level_info(kind, int(d.get("level", 1))).get("name", TroopRules.troop(kind).get("name", kind)))
		if gid == "":
			var k := "%s (%s)" % [String(d.get("name", "?")), troop]
			plain[k] = int(plain.get(k, 0)) + 1
			continue
		var t := "[b]%s[/b]%s  [color=#6b5a4a]%s[/color]" % [String(d.get("name", gid)), " [color=#a3271c]두목[/color]" if bool(d.get("boss", false)) else "", troop]
		var rec: Dictionary = TroopRules.gens.get(gid, {})
		if not rec.is_empty():
			t += "  무력 %d · 통솔 %d · 지력 %d" % [int(rec.get("war", 0)), int(rec.get("lead", 0)), int(rec.get("int", 0))]
		var u: Dictionary = TroopRules.traits.get(String(TroopRules.gtraits.get(gid, {}).get("unique", "")), {})
		if not u.is_empty():
			t += "\n    [color=#a3271c]%s[/color] [color=#4a3c30]%s[/color]" % [String(u.get("name", "")), String(u.get("description", ""))]
		named.append(t)
	lines.append("\n[b]적장 %d명[/b]" % named.size())
	lines.append_array(named)
	if not plain.is_empty():
		lines.append("\n[b]적 부대[/b]")
		for k in plain:
			lines.append("%s%s" % [k, " ×%d" % plain[k] if plain[k] > 1 else ""])
	_detail.text = "\n".join(lines)


func _small(text: String) -> Label:
	var l := InkUI.label(text, 14, InkUI.INK_SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(440, 0)
	return l


func _list_button(nm: String, text: String) -> Button:
	var b := Button.new()
	b.name = nm
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(440, 0)
	b.add_theme_font_size_override("font_size", 16)
	return b


# ------------------------------------------------------------------ moving treasures

func _drag_item(_at: Vector2, id: String, holder := "?") -> Variant:
	var l := InkUI.label(InkUI.item_name(id), 18, InkUI.RED)
	l.add_theme_stylebox_override("normal", InkUI.box(InkUI.PAPER, InkUI.RED, 2, 4, 6))
	set_drag_preview(l)
	return {"item": id, "from": holder}


func _can_drop(_at: Vector2, data: Variant) -> bool:
	return not read_only and data is Dictionary and data.has("item")


func _drop(_at: Vector2, data: Variant, to: String) -> void:
	selected_from = String(data.get("from", "?"))
	move_item(String(data["item"]), to)


func _target_click(e: InputEvent, to: String) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	if selected != "":
		move_item(selected, to)
		accept_event()
	elif to != "" and not read_only:
		show_gen(to)
		accept_event()


## Give treasure `id` to general `to` ("" = storehouse) and redraw.
func move_item(id: String, to: String) -> void:
	if read_only or id == "":
		return
	cpn.equip(id, to, selected_from)
	Sfx.play("equip")
	selected = ""
	selected_from = "?"
	_show_item(id)
	_refresh.call_deferred()


# ------------------------------------------------------------------ preview helpers (--fakegrowth, --notice)

## Plausible levels/tiers for a roster jumped into mid-campaign (deterministic by `seed_n`).
static func debug_growth(roster: Dictionary, seed_n := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	for gid in roster:
		var r: Dictionary = roster[gid]
		var glv := rng.randi_range(2, 7)
		var lo := Growth.exp_for_level(glv)
		r["glv"] = glv
		r["total"] = lo + rng.randi_range(0, Growth.exp_for_level(glv + 1) - lo - 1)
		r["tier"] = rng.randi_range(1, 3)
		Growth.refresh_skills(gid, r)


## A fake Growth.record log for the result notice preview.
static func debug_growth_log(roster: Dictionary) -> Array:
	var out: Array = []
	var i := 0
	for gid in roster:
		var r: Dictionary = roster[gid]
		var lv := int(r.get("glv", 1))
		var tier := int(r.get("tier", 1))
		var up := 1 if i % 2 == 0 else (5 if i == 1 else 0)
		var tl: Array = Growth.trait_changes(gid, lv, lv + up)
		var learned: Array = []
		for sid in SkillDB.learnable(gid, lv + up):
			if not sid in SkillDB.learnable(gid, lv):
				learned.append(SkillDB.name_of(String(sid)))
		out.append([InkUI.gen_name(gid), lv, lv + up, tier, mini(3, tier + (1 if i % 3 == 0 else 0)),
			40 + 17 * i, tl, Growth._stat_gains(gid, lv, lv + up), learned, "기병 적성 A→S" if i == 2 else ""])
		i += 1
		if i >= 6:
			break
	return out
