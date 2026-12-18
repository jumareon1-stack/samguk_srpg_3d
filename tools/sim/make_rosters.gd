extends SceneTree
## 장마다 그때쯤의 아군 명부를 만든다 (시뮬레이션용): 캠페인의 합류·보상을 그대로 따르고, 레벨·병종 단계는
## docs/유비전_시나리오.md 의 예상 육성, 빈 칸은 그때 상점에서 살 수 있는 레벨의 범용 장비(Loadout.grade_for_level).
## 실행: godot --headless --path . --script tools/sim/make_rosters.gd -- --out=<폴더>   → ch01.json …
## 쓰기: tools/sim/batch.py --per_map "zhuo_yt=roster=<폴더>/ch01.json;…"
const LV := [1, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 8, 8]
const TIER := [1, 1, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3]


func _initialize() -> void:
	_run.call_deferred()


## 이 장의 맵에서 맡은 병과 (나오지 않으면 그 장수의 기본 병종).
func _cls(gid: String, ch: Dictionary) -> String:
	for d in BattleGrid.read_json("res://data/maps/%s.json" % ch["battle"])["units"]:
		if String(d.get("side", "")) == "player" and TroopRules.general_id(d) == gid:
			return TroopRules.klass(TroopBlock.troop_for(d))
	return TroopRules.klass(TroopBlock.troop_for({"general_id": gid, "name": InkUI.gen_name(gid)}))


func _run() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var C: Node = load("res://scripts/campaign.gd").new()
	root.add_child(C)
	C.start("liubei")
	while not C.finished():
		for st in C.current().get("intro", []):
			if st.has("join"):
				C.grant(st)
		var lv: int = LV[C.chapter]
		for s in C.storehouse.duplicate():              # 창고의 보물: 빈 칸이 있는 첫 장수에게
			for g in C.roster:
				var cls := _cls(g, C.current())
				if Growth.is_named(s) and String(C._eq(g).get(Growth.slot_of(s), "")) == "" and TroopRules.item_fits(s, cls):
					C.equip(s, g, "")
					break
		var rost := {}
		for g in C.roster:
			var r: Dictionary = (C.roster[g] as Dictionary).duplicate(true)
			r["glv"] = lv
			r["total"] = Growth.exp_for_level(lv)
			r["tier"] = TIER[C.chapter]
			Growth.refresh_skills(g, r)
			var kind := _cls(g, C.current())
			r["equip"] = Growth.pick_slots(Loadout.fill(Growth.items_of(r), kind, Loadout.grade_for_level(lv)))[0]
			rost[g] = r
		var f := FileAccess.open(out.path_join("ch%02d.json" % (C.chapter + 1)), FileAccess.WRITE)
		f.store_string(JSON.stringify({"roster": rost}, " "))
		f.close()
		print("ch%02d Lv%d  %s" % [C.chapter + 1, lv, ", ".join(rost.keys().map(func(g): return "%s(%s)" % [InkUI.gen_name(g), "/".join(Growth.items_of(rost[g]).map(func(i): return InkUI.item_name(i)))]))])
		for g in C.current().get("recruit", []):
			C.join(String(g))
		C.apply_rewards(C.current())
		C.chapter += 1
	quit()
