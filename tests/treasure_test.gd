extends SceneTree
## 보물도감 (scripts/treasures.gd, treasure_codex.gd, treasure_reveal.gd · Campaign.found): 자료, 얻는 곳, 기록·저장,
## 도감 화면의 세 상태, 획득 두루마리.
## 실행: godot --headless --path . --script tests/treasure_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	TroopRules.load_data()
	var ids := Treasures.ids()
	var named := TroopRules.items.keys().filter(func(i): return Growth.is_named(String(i)))
	check(ids.size() == named.size() and ids.size() >= 44, "도감은 명품 전부를 한 번씩 %d" % ids.size())
	check(ids.all(func(i): return String(TroopRules.items[i].get("hint", "")) != ""), "모든 명품에 단서")
	check(ids.all(func(i): return InkUI.bonus_text(i) != "효과 없음"), "모든 명품의 효과가 글로 보인다")
	check(InkUI.item_name("shuanggu_jian") == "자웅일대검" and InkUI.item_name("qinggang_jian") == "청공검", "이름: 자웅일대검·청공검")

	var C: Node = load("res://scripts/campaign.gd").new()
	root.add_child(C)
	C.start("liubei")
	check(C.found.is_empty() and C.take_fresh().is_empty(), "새로 시작: 도감은 비었다 %s" % [C.found])
	check(Treasures.source(C.data, "qinglong_yanyue") == 0 and Treasures.source(C.data, "qinggang_jian") == 4 and Treasures.source(C.data, "baodiao_gong") == 6
		and Treasures.source(C.data, "taiping_yaoshu") == -1, "얻는 곳: 1장·5장·황충 합류 7장·없음")
	C.apply_rewards(C.current())
	var fr: Array = C.take_fresh()
	check(fr.size() == 3 and C.found.get("qinglong_yanyue") == 0 and C.take_fresh().is_empty(), "1장 보상 셋이 새 보물 %s" % [fr])
	C.grant({"items": [{"id": "w_sword_1", "to": ""}]})
	check(C.take_fresh().is_empty() and not C.found.has("w_sword_1"), "범용 장비는 도감에 들지 않는다")

	# 화면: 얻은 것 / 단서 / 전해 오는 것
	var cx := TreasureCodex.open(root, C)
	await process_frame
	var n := TreasureCodex.counts(C)
	check(n[0] == 3 and n[1] > 20 and n[1] < ids.size(), "모은 수 %s" % [n])
	check(cx.state_of("qinglong_yanyue") == "found" and cx.state_of("chitu") == "hidden" and cx.state_of("taiping_yaoshu") == "lore", "세 상태")
	var text := func() -> String:
		var out := ""
		for c in cx._detail.get_children():
			if c is Label or c is RichTextLabel:
				out += c.text + "\n"
		return out
	cx.select("chitu")
	var tx: String = text.call()
	check(tx.contains(String(TroopRules.items["chitu"]["hint"])) and not tx.contains("적토"), "못 얻은 보물: 단서만, 이름은 숨긴다")
	cx.select("qinglong_yanyue")
	tx = text.call()
	check(tx.contains("청룡언월도") and tx.contains("제 1 장") and tx.contains("관우"), "얻은 보물: 이름·얻은 장·지닌 이")
	cx.select("taiping_yaoshu")
	check((text.call() as String).contains("태평요술"), "전해 오는 보물은 내용이 보인다")
	for g in Treasures.GROUPS:
		cx.show_kind(String(g[0]))
		check(cx._grid.get_child_count() + cx._lore.get_child_count() == Treasures.ids(String(g[0])).size() and cx.focus in Treasures.ids(String(g[0])), "종류 %s %d점" % [g[1], Treasures.ids(String(g[0])).size()])
	cx.queue_free()

	# 이야기 끝까지: 얻을 길이 있는 것은 모두 모인다, 얻은 장도 맞는다
	while not C.finished():
		for g in C.current().get("recruit", []):
			C.join(String(g))
		C.apply_rewards(C.current())
		C.chapter += 1
	n = TreasureCodex.counts(C)
	check(n[0] == n[1], "끝까지 하면 다 모인다 %s" % [n])
	var off: Array = C.found.keys().filter(func(i): return int(C.found[i]) != Treasures.source(C.data, String(i)))
	check(off.is_empty(), "얻은 장 = 얻는 곳 %s" % [off])
	check(String(C.roster["guanyu"]["equip"]["accessory"]) == "chitu", "관우가 적토마를 탄다")

	# 저장과 예전 저장
	C.chapter = 12
	C.save("treasure")
	var D: Node = load("res://scripts/campaign.gd").new()
	root.add_child(D)
	check(D.load_save("liubei", "treasure") and D.found == C.found and D.take_fresh().is_empty(), "저장·이어하기")
	var p: String = C.SAVE_DIR + "liubei_treasure.json"
	var s: Dictionary = BattleGrid.read_json(p)
	s.erase("found")
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify(s))
	f.close()
	check(D.load_save("liubei", "treasure") and D.found.size() == C.found.size() and D.found["qinggang_jian"] == 4, "도감이 없던 저장: 지닌 것으로 채운다 %d" % D.found.size())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	# 두루마리 (자동으로 닫힌다)
	var t0 := Time.get_ticks_msec()
	await TreasureReveal.play(root, ["qinglong_yanyue", "zhangba_shemao", "shuanggu_jian", "chitu"], C.roster, true)
	await process_frame
	check(Time.get_ticks_msec() - t0 < 12000 and root.find_child("TreasureReveal*", true, false) == null, "두루마리 둘이 차례로 열리고 닫힌다")
	C.free()
	D.free()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
