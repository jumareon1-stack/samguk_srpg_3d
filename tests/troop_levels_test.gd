extends SceneTree
## 병종 단계 (1·2·3단계): 1단계 = 예전 수치, 단계마다 HP·공격 ↑, 단계 능력 병합(공유 데이터는 그대로),
## 경험치 문턱에서 승급, 모든 병종 3단계와 단계별 모델. 설계: docs/병종_특성.md 9장.


func _unit(troop: String, lv := 0, extra := {}) -> BattleUnit:
	var u := BattleUnit.new()
	u.display_name = troop + "대"
	u.troop = troop
	u.side = "player"
	var d := {"name": u.display_name, "troop": troop}
	if lv > 0:
		d["level"] = lv
	d.merge(extra, true)
	if d.has("hp"):
		u.max_hp = int(d["hp"])
		u.hp = u.max_hp
		u.atk = int(d["atk"])
	TroopRules.apply_unit(u, d)
	return u


## The pre-level formula of TroopRules.apply_unit for a unit without a general (stats 50/50/50).
func _old_numbers(kind: String) -> Array:
	var T := TroopRules.troop(kind)
	var S: Dictionary = T["stats"]
	var cls := String(T["class"])
	var stat := 0.6 + 50.0 / 250.0 + 50.0 / 500.0
	if cls in ["support", "vip"]:
		stat = 0.6 + 50.0 / 500.0
	var hp := int(round(float(S["hp"])))
	var atk := int(round(3.0 * float(S["atk"]) * stat))
	return [hp, atk, int(S["move"]), float(S["def"])]


func _initialize() -> void:
	var checks := []
	var kinds := []
	TroopRules.load_data()
	for k in TroopRules.types:
		if not String(k).begins_with("_"):
			kinds.append(k)
	checks.append(["27 병종", kinds.size() == 27])
	for k in kinds:
		var L := TroopRules.levels(k)
		var ok3 := L.size() == 3 and int(L[0].get("exp", -1)) == 0 and int(L[1]["exp"]) < int(L[2]["exp"]) \
			and float(L[0]["hp"]) == 1.0 and float(L[0]["atk"]) == 1.0 and float(L[0]["def"]) == 0.0 and int(L[0]["move"]) == 0 \
			and (L[0]["abilities"] as Dictionary).is_empty() and String(L[2].get("name", "")) != "" and String(L[2].get("hanja", "")) != ""
		checks.append(["%s: 3단계 데이터 (%s / %s / %s)" % [k, L[0].get("name", "?") if L.size() > 0 else "?", L[1].get("name", "?") if L.size() > 1 else "?", L[2].get("name", "?") if L.size() > 2 else "?"], ok3])
		var old := _old_numbers(k)
		var u0 := _unit(k)
		var u1 := _unit(k, 1)
		var u2 := _unit(k, 2)
		var u3 := _unit(k, 3)
		var same: bool = u0.max_hp == old[0] and u0.atk == old[1] and u0.move == old[2] and is_equal_approx(float(u0.get_meta("tdef")), old[3]) \
			and u1.max_hp == u0.max_hp and u1.atk == u0.atk and TroopRules.level_of(u0) == 1
		checks.append(["%s: 1단계 = 예전 수치 (hp %d atk %d)" % [k, u0.max_hp, u0.atk], same])
		checks.append(["%s: hp %d<%d<%d, atk %d<%d<%d" % [k, u1.max_hp, u2.max_hp, u3.max_hp, u1.atk, u2.atk, u3.atk],
			u1.max_hp < u2.max_hp and u2.max_hp < u3.max_hp and (u1.atk < u2.atk and u2.atk < u3.atk
			or u1.atk <= 10 and u1.atk <= u2.atk and u2.atk <= u3.atk)])      # tiny atk (수송대 6, 어가 2) rounds flat
		checks.append(["%s: 1단계 능력 = 병종 능력" % k, TroopRules.abilities_of(u1) == TroopRules.troop(k).get("abilities", {})])
		var lv3_new := false
		for id in L[2].get("abilities", {}):
			if L[2]["abilities"][id] != null:
				lv3_new = lv3_new or TroopRules.has_ability(u3, id)
		checks.append(["%s: 3단계 능력 병합" % k, lv3_new])
		# meshes at every level, including kneel / escort variants
		var T: Dictionary = TroopBlock.TROOPS.get(k, {})
		var names := [k]
		for f in ["kneel", "escort", "escort2"]:
			if T.has(f):
				names.append(String(T[f]))
		var meshes_ok := true
		for n in names:
			for lv in [1, 2, 3]:
				if TroopBlock.soldier_mesh(n, lv) == null:
					meshes_ok = false
					print("     missing mesh %s lv%d" % [n, lv])
			if lv_mesh_same(n):
				meshes_ok = false
				print("     %s: lv2/lv3 fall back to lv1 (no variant glb)" % n)
		checks.append(["%s: 단계별 모델 %s" % [k, ",".join(names)], meshes_ok])
	# merge semantics on a known type
	var t1 := _unit("tiger_cav", 1)
	var t3 := _unit("tiger_cav", 3)
	checks.append(["호표기 3단계 돌격 bonus 0.5, 나머지 파라미터 유지",
		is_equal_approx(float(TroopRules.ability(t3, "charge")["bonus"]), 0.5) and int(TroopRules.ability(t3, "charge")["min_move"]) == 2
		and (TroopRules.ability(t3, "charge")["no_charge_terrain"] as Array).size() > 0])
	checks.append(["호표기 3단계 돌파 얻음, 1단계는 없음", TroopRules.has_ability(t3, "breakthrough") and not TroopRules.has_ability(t1, "breakthrough")])
	checks.append(["공유 데이터는 그대로", is_equal_approx(float(TroopRules.troop("tiger_cav")["abilities"]["charge"]["bonus"]), 0.4)
		and not TroopRules.troop("tiger_cav")["abilities"].has("breakthrough")])
	var q3 := _unit("qingzhou", 3)
	checks.append(["청주병 3단계: 기강 문란(unruly) 잃음", not TroopRules.has_ability(q3, "unruly") and TroopRules.has_ability(_unit("qingzhou", 1), "unruly")])
	var l3 := _unit("liannu", 3)
	checks.append(["연노병 3단계 연사 3발", int(TroopRules.ability(l3, "multi_shot")["hits"]) == 3])
	checks.append(["무당비군 3단계 이동 +1", _unit("wudang", 3).move == _unit("wudang", 1).move + 1])
	checks.append(["목우유마 3단계 군량 10", int(_unit("muniu", 3).get_meta("stock", 0)) == 10])
	# map hp/atk are level-1 values; the level scales them
	var m2 := _unit("spear", 2, {"hp": 80, "atk": 24})
	checks.append(["맵 hp 80/atk 24 → 2단계 %d/%d" % [m2.max_hp, m2.atk], m2.max_hp == 90 and m2.atk == 26])
	# experience: gain_exp promotes at the threshold, keeps wounds, merges the new abilities
	var u := _unit("cavalry", 1, {"hp": 100, "atk": 30})
	var need := int(TroopRules.level_info("cavalry", 2)["exp"])
	checks.append(["exp 시작 0, 문턱 %d" % need, int(u.get_meta("exp")) == 0 and need > 0])
	u.hp = 60
	var lv_before := TroopRules.gain_exp(u, need - 1)
	checks.append(["문턱 바로 아래: 승급 없음", not lv_before and TroopRules.level_of(u) == 1])
	var up := TroopRules.gain_exp(u, 1)
	checks.append(["문턱에서 2단계 승급 (hp %d/%d)" % [u.hp, u.max_hp], up and TroopRules.level_of(u) == 2 and u.max_hp == 112 and u.hp == 72 and u.atk == 33])
	checks.append(["승급 후 돌격 0.35", is_equal_approx(float(TroopRules.ability(u, "charge")["bonus"]), 0.35)])
	var up3 := TroopRules.gain_exp(u, 1000)
	checks.append(["큰 경험치 → 3단계, 더는 안 오름", up3 and TroopRules.level_of(u) == 3 and not TroopRules.gain_exp(u, 1000) and TroopRules.has_ability(u, "breakthrough")])
	checks.append(["exp 표시 '최고'", TroopRules.exp_text(u).contains("최고") and TroopRules.exp_text(_unit("spear")).contains("/")])
	# exp amounts
	var a := _unit("spear")
	var t := _unit("spear")
	var e_hit := TroopRules.exp_for(a, t, 25, false)
	var e_kill := TroopRules.exp_for(a, t, 25, true)
	var e_ctr := TroopRules.exp_for(a, t, 25, false, true)
	checks.append(["경험치: 타격 %d, 격파 %d, 반격 %d" % [e_hit, e_kill, e_ctr], e_hit == 16 and e_kill == 46 and e_ctr == 8])
	var t3s := _unit("spear", 3)
	checks.append(["높은 단계 상대에게 더 많이", TroopRules.exp_for(a, t3s, 25, false) > e_hit])
	# the block rebuilds at the new level
	var blk := TroopBlock.new()
	var holder := Node3D.new()
	root.add_child(holder)
	await process_frame                    # in the tree: the block snaps to its unit's global transform
	holder.add_child(blk)
	blk.setup(holder, "tiger_cav", false, Color(0.1, 0.3, 0.8), 1)
	var n1 := blk.get_child_count()
	blk.set_level(3)
	checks.append(["TroopBlock.set_level(3): level=3, 3단계 모델 (%d → %d 자식)" % [n1, blk.get_child_count()],
		blk.level == 3 and blk.get_child_count() > 0 and TroopBlock.soldier_mesh("tiger_cav", 3) != TroopBlock.soldier_mesh("tiger_cav", 1)])
	checks.append(["없는 단계 모델은 아래 단계로", TroopBlock.soldier_mesh("nope_kind", 3) == null and TroopBlock.soldier_mesh("spear", 9) == TroopBlock.soldier_mesh("spear", 3)])
	holder.free()
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()


func lv_mesh_same(n: String) -> bool:
	return TroopBlock.soldier_mesh(n, 2) == TroopBlock.soldier_mesh(n, 1) or TroopBlock.soldier_mesh(n, 3) == TroopBlock.soldier_mesh(n, 2)
