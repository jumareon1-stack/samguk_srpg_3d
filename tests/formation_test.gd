extends SceneTree
## 편성·육성 창 (FormationPanel): 가짜 명부로 띄워 출전/대기·카드·보물 옮기기(드래그·클릭)·닫기를 본다.
## godot --headless --path . --script res://tests/formation_test.gd

var fails := 0


func _ok(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func _cpn(roster_ids: Array) -> Node:
	var C: Node = load("res://scripts/campaign.gd").new()
	C.data = {"id": "formation_test", "chapters": [{"id": "a", "title": "탁현", "battle": "zhuo_yt"}]}
	C.chapter = 0
	C.roster = {}
	C.storehouse = []
	for g in roster_ids:
		C.join(g)
	return C


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var C := _cpn(["liubei", "guanyu", "zhangfei", "zhaoyun"])
	C.storehouse = ["dilu"]
	C.gold = 300
	var p := FormationPanel.new()
	p.setup(C, true)
	root.add_child(p)
	await process_frame
	await process_frame
	_ok(p.deployed.has("liubei") and p.deployed.has("guanyu") and p.deployed.has("zhangfei") and not p.deployed.has("zhaoyun"),
		"탁현 맵: 유비·관우·장비 출전, 조운 대기 %s" % [p.deployed.keys()])
	_ok("의용군" in p.extras, "명부 밖 아군 부대(의용군) %s" % [p.extras])
	_ok(p.order().slice(0, 3) == ["liubei", "guanyu", "zhangfei"] and p.order()[3] == "zhaoyun", "출전 장수 먼저 %s" % [p.order()])
	_ok(p._cards.get_child_count() == 4, "카드 4장")
	_ok(p._gold.text == "금 300", "금 표시")
	_ok(p._store.get_node_or_null("Item_dilu") != null, "창고에 적로")
	# drag & drop path: storehouse → 조운
	_ok(p._can_drop(Vector2.ZERO, {"item": "dilu"}), "드롭 가능")
	p._drop(Vector2.ZERO, {"item": "dilu"}, "zhaoyun")
	await process_frame
	await process_frame
	_ok("dilu" in Growth.items_of(C.roster["zhaoyun"]) and C.storehouse.is_empty(), "끌어 옮기기: 적로 → 조운")
	var card := p._cards.get_node_or_null("Card_zhaoyun")
	_ok(card != null and card.find_child("Item_dilu", true, false) != null, "조운 카드에 적로 칩")
	# click path: pick 청룡언월도 on 관우's card, then click the storehouse
	var gcard := p._cards.get_node_or_null("Card_guanyu")
	var chip: Button = gcard.find_child("Item_qinglong_yanyue", true, false) if gcard else null
	_ok(chip != null, "관우 카드에 청룡언월도 칩")
	if chip:
		chip.pressed.emit()
		await process_frame
		_ok(p.selected == "qinglong_yanyue", "눌러 고르기")
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		p._target_click(ev, "")
		await process_frame
		await process_frame
		_ok("qinglong_yanyue" in C.storehouse and not ("qinglong_yanyue" in Growth.items_of(C.roster["guanyu"])) and p.selected == "",
			"창고를 눌러 넣기")
	# click path onto another general's chip: picks → gives to that holder
	var schip: Button = p._store.get_node_or_null("Item_qinglong_yanyue")
	var zchip: Button = p._cards.get_node("Card_zhangfei").find_child("Item_zhangba_shemao", true, false)
	if schip and zchip:
		schip.pressed.emit()
		await process_frame
		zchip = p._cards.get_node("Card_zhangfei").find_child("Item_zhangba_shemao", true, false)
		zchip.pressed.emit()
		await process_frame
		await process_frame
	_ok("qinglong_yanyue" in Growth.items_of(C.roster["zhangfei"]), "고른 보물을 다른 장수 칩을 눌러 주기")
	# 카드: 특성(고유)·성장 등급·장비 칸·스킬
	var gc: Node = p._cards.get_node("Card_guanyu")
	var txt := ""
	for rt in gc.find_children("*", "RichTextLabel", true, false):
		txt += (rt as RichTextLabel).text
	_ok(txt.contains("무성") and txt.contains("성장") and txt.contains("스킬"), "카드에 고유 특성·성장 등급·스킬")
	# 장수 탭
	p.show_gen("guanyu")
	await process_frame
	_ok(p.tab == "gen" and p._detail.text.contains("고유") and p._detail.text.contains("내력"), "장수 탭: 고유 특성·내력")
	# 스킬 탭: 칸을 고르고 눌러 바꾼다
	p.show_tab("skill")
	await process_frame
	var ids := p._skills_box.get_children().filter(func(c): return String(c.name).begins_with("Skill_"))
	var eq0: Array = (C.roster["guanyu"]["skills_equipped"] as Array).duplicate()
	_ok(ids.size() == (C.roster["guanyu"]["skills_learned"] as Array).size() and eq0.size() == 3, "스킬 탭: 배운 스킬 %d, 장착 3" % ids.size())
	(p._skills_box.find_child("Slot_1", true, false) as Button).pressed.emit()
	await process_frame
	var fresh := ""
	for b in p._skills_box.get_children():
		if String(b.name).begins_with("Skill_") and not String(b.name).trim_prefix("Skill_") in eq0:
			fresh = String(b.name).trim_prefix("Skill_")
			(b as Button).pressed.emit()
			break
	await process_frame
	var eq1: Array = C.roster["guanyu"]["skills_equipped"]
	_ok(eq1.size() == 3 and eq1[1] == fresh and eq1[0] == eq0[0] and eq1[2] == eq0[2], "2번 칸만 바뀐다 %s → %s" % [eq0, eq1])
	p.pick_skill("guanyu", fresh)
	_ok((C.roster["guanyu"]["skills_equipped"] as Array).size() == 2, "낀 스킬을 다시 누르면 빠진다")
	p.pick_skill("guanyu", fresh)
	_ok((C.roster["guanyu"]["skills_equipped"] as Array).size() == 3, "빈 칸에 다시 들어간다")
	# 장비 탭: 벗기기·끼우기
	p.show_tab("equip")
	p.show_gen("zhangfei")
	await process_frame
	_ok(p.tab == "equip" and p._equip_box.visible, "장수를 바꿔도 장비 탭 그대로")
	(p._skills_box.find_child("Off_weapon", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	_ok("qinglong_yanyue" in C.storehouse and String(C.roster["zhangfei"]["equip"]["weapon"]) == "", "벗기기 → 창고")
	(p._skills_box.find_child("Give_zhangba_shemao", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	_ok(String(C.roster["zhangfei"]["equip"]["weapon"]) == "zhangba_shemao", "창고에서 끼우기")
	# 전황 탭
	p.show_tab("battle")
	await process_frame
	_ok(p._detail.text.contains("적장") and p._detail.text.contains("정원지"), "전황: 목표·적장")
	# 상점
	p.show_shop()
	await process_frame
	var buy: Button = p._skills_box.get_children().filter(func(c): return c is Button and not c.disabled)[0]
	var g0 := int(C.gold)
	var bid := String(buy.name).trim_prefix("Buy_")
	buy.pressed.emit()
	await process_frame
	_ok(int(C.gold) < g0 and bid in C.storehouse, "상점에서 사면 창고로 (%s, 금 %d→%d)" % [bid, g0, int(C.gold)])
	_ok(InkUI.bonus_text("dilu").contains("이동"), "보물 효과 요약: " + InkUI.bonus_text("dilu"))
	p._show_item("dilu")
	_ok(p._item_info.text.contains("적로") and p._item_info.text.contains("조운"), "보물 정보에 지닌 이")
	# close via 출진
	var got := []
	p.closed.connect(func(go): got.append(go))
	(p.find_child("Go", true, false) as Button).pressed.emit()
	await process_frame
	_ok(got == [true], "출진 단추 → closed(true)")
	# empty roster: map line-up, read-only
	var E := _cpn([])
	var q := FormationPanel.new()
	q.setup(E, false)
	root.add_child(q)
	await process_frame
	await process_frame
	_ok(q.read_only and q._cards.get_child_count() == 3, "빈 명부: 맵 장수 3명 읽기 전용 (%d)" % q._cards.get_child_count())
	q._drop(Vector2.ZERO, {"item": "dilu"}, "liubei")
	_ok(not q._can_drop(Vector2.ZERO, {"item": "dilu"}) and E.roster.is_empty(), "읽기 전용은 옮기지 않는다")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var closed_q := []
	q.closed.connect(func(go): closed_q.append(go))
	q._unhandled_input(esc)
	_ok(closed_q == [false], "Esc 로 닫기")
	# title forwarding (battle-only runs stay battle-only)
	var T: GDScript = load("res://scripts/title.gd")
	_ok(T.forward_scene({"map": "yingchuan"}) == T.BATTLE_SCENE and T.forward_scene({"autoplay": "1"}) == T.BATTLE_SCENE
		and T.forward_scene({"campaign": "liubei"}) == T.WORLD_SCENE and T.forward_scene({}) == "" and T.forward_scene({"tshot": "x"}) == "",
		"타이틀 인자 넘기기")
	_ok(T.campaigns().size() >= 1, "캠페인 목록 %s" % [T.campaigns()])
	C.free()
	E.free()
	print("fails=%d" % fails)
	quit(fails)
