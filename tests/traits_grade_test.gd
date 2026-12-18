extends SceneTree
## 특성 개편 (docs/성장_특성_스킬_장비.md 1장): 상위 장수 = 고유 1 + 범용 2, 그 밖 = 범용 3 (등급 하/중/상/극),
## 등급 배율, 레벨 5·10·15 등급 상승·새 특성, 고유 특성의 큰 효과(천하무쌍·인덕·장판·일신시담…).
## 실행: godot --headless --path . --script tests/traits_grade_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	TroopRules.load_data()
	var uniq := 0
	var hand := 0
	var gen := 0
	var item := 0
	var bad: Array = []
	for id in TroopRules.traits:
		var t: Dictionary = TroopRules.traits[id]
		match String(t.get("kind", "generic")):
			"unique":
				uniq += 1
				if String(t.get("owner", "")) == "" or not TroopRules.gens.has(String(t["owner"])):
					bad.append(id)
				if not String(t.get("template", "")) != "" and (t.get("effect", []) as Array).size() >= 2:
					hand += 1
				if (t.get("awaken", []) as Array).is_empty():
					bad.append(id + ":awaken")
			"generic":
				gen += 1
			"item":
				item += 1
		if String(t.get("name", "")) == "" or String(t.get("description", "")) == "":
			bad.append(id + ":text")
	check(uniq >= 100 and gen >= 54 and item >= 20, "특성: 고유 %d · 범용 %d · 장비 %d" % [uniq, gen, item])
	check(bad.is_empty(), "고유: 주인·각성·한국어 설명 %s" % [bad.slice(0, 10)])
	# 상위 장수 판정 ↔ 고유 보유
	var miss: Array = []
	var slot_bad: Array = []
	for gid in TroopRules.gtraits:
		var g: Dictionary = TroopRules.gens.get(gid, {})
		if g.is_empty():
			continue
		var top := false
		var sm := 0
		for k in Growth.STATS:
			sm += int(g.get(k, 0))
			top = top or int(g.get(k, 0)) >= 90
		top = top or sm >= 400
		var e: Dictionary = TroopRules.gtraits[gid]
		var has_u := String(e.get("unique", "")) != ""
		if top and not has_u:
			miss.append(gid)
		var n := (e.get("traits", []) as Array).size()
		if n > (2 if has_u else 3):
			slot_bad.append(gid)
		for t in e.get("traits", []):
			if not String(e.get("grades", {}).get(t, "")) in Growth.TGRADES:
				slot_bad.append(gid + ":" + String(t))
	check(miss.is_empty(), "능력치 90+ 또는 합 400+ 장수는 모두 고유 %s" % [miss.slice(0, 10)])
	check(slot_bad.is_empty(), "칸: 고유 장수 범용 ≤2, 그 밖 ≤3, 모두 등급 %s" % [slot_bad.slice(0, 10)])
	# 등급 배율
	check(Growth.trait_mult("하") == 0.5 and Growth.trait_mult("중") == 0.75 and Growth.trait_mult("상") == 1.0 and Growth.trait_mult("극") == 1.25, "등급 배율 0.5/0.75/1.0/1.25")
	# 같은 특성, 다른 등급 → 효과 크기
	var tid := ""
	for t in TroopRules.traits:
		var ef: Array = TroopRules.traits[t].get("effect", [])
		if String(TroopRules.traits[t].get("kind", "generic")) == "generic" and ef.size() == 1 and String(ef[0].get("stat", "")) == "atk" \
				and String(ef[0].get("op", "")) == "mul" and (ef[0].get("when", {}) as Dictionary).is_empty():
			tid = t
			break
	if tid != "":
		var e: Dictionary = TroopRules.traits[tid]["effect"][0]
		check(TroopRules.scaled(e, 0.5) < TroopRules.scaled(e, 1.25), "%s: 하급 ×%.3f < 극급 ×%.3f" % [tid, TroopRules.scaled(e, 0.5), TroopRules.scaled(e, 1.25)])
	# 고유: 큰 효과
	var lb := _u("lvbu", "cavalry", "enemy")
	var lb_base := float(TroopRules.gens["lvbu"]["war"])
	check(float(lb.get_meta("stats")["war"]) >= lb_base * 1.24, "여포 천하무쌍: 능력치 ×1.25 (%.0f→%.1f)" % [lb_base, float(lb.get_meta("stats")["war"])])
	check(not TroopRules.mods(lb, "aura_status", {}).is_empty(), "여포: 공포 오라")
	var lbe := _u("liubei", "spear")
	check(not TroopRules.mods(lbe, "aura_pulse", {}).is_empty(), "유비 인덕: 주기 회복 오라")
	var zf := _u("zhangfei", "spear")
	check(not TroopRules.traits.get(String(TroopRules.gtraits["zhangfei"]["unique"]), {}).is_empty(), "장비 고유 %s" % TroopRules.gtraits["zhangfei"]["unique"])
	var zy := _u("zhaoyun", "cavalry")
	check(TroopRules.has_flag(zy, "ranged_immune", {"adj_allies": 0, "map": "changban"}) and TroopRules.has_flag(zy, "skill_immune", {"adj_allies": 0, "map": "changban"}), "조운: 장판파에서 홀로면 원거리·스킬 무효")
	check(not TroopRules.has_flag(zy, "ranged_immune", {"adj_allies": 0, "map": "hulao_liubei"}), "조운: 장판파 밖에서는 무효 없음")
	var names := {}
	for g in ["guanyu", "zhugeliang", "caocao", "simayi", "sunquan", "zhouyu", "luxun", "huangzhong", "machao", "xuchu", "dianwei", "zhangliao"]:
		var u := String(TroopRules.gtraits.get(g, {}).get("unique", ""))
		names[g] = String(TroopRules.traits.get(u, {}).get("name", ""))
	check(names.values().all(func(n): return n != ""), "주요 장수 고유 %s" % [names])
	# 레벨로 오르는 범용 특성
	var changes := 0
	for gid in ["r089", "r004", "guanyu"]:
		if TroopRules.gtraits.has(gid):
			changes += Growth.trait_changes(gid, 1, 15).size()
	check(changes >= 3, "Lv1→15 특성 변화 %d줄" % changes)
	for x in [lb, lbe, zf, zy]:
		x.free()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _u(gid: String, troop: String, side := "player") -> BattleUnit:
	var u := BattleUnit.new()
	u.troop = troop
	u.side = side
	TroopRules.apply_unit(u, {"general_id": gid, "name": String(TroopRules.gens.get(gid, {}).get("name", gid)), "items": [], "skills": []})
	return u
