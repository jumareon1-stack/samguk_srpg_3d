extends SceneTree
## 장수 모델: every model in data/hero_models.json loads with an AnimationPlayer holding idle/walk/attack/hit,
## every mapping target exists, and every named general on every data/maps/*.json map resolves to a
## loadable model (heroes, signature glbs or the map's own kept glb); famous generals get their weapon.
const CLIPS := ["idle", "walk", "attack", "hit"]


func _anim(n: Node) -> AnimationPlayer:
	var l := n.find_children("*", "AnimationPlayer", true, false)
	return l[0] if l.size() > 0 else null


func _init() -> void:
	var checks := []
	var D := HeroModels.data()
	var models: Array = D.get("models", [])
	checks.append(["hero_models.json has 12 models", models.size() == 12])
	# 이름에 병·대·군이 들어도 명단의 이름이면 장수, "위군 정병"·"보병 장수"는 장수 정병·장수(張繡)가 아니다
	for nm in ["정병", "마대", "진군", "여통"]:
		checks.append(["%s 는 장수이고 얼굴이 있다" % nm, TroopBlock.is_general({"name": nm}) and Portraits.face_for(nm) != null and Portraits.for_name(nm) != null])
	for nm in ["위군 정병", "동탁군 정병"]:
		checks.append(["%s 는 일반 부대이고 얼굴이 없다" % nm, not TroopBlock.is_general({"name": nm}) and Portraits.face_for(nm) == null])
	checks.append(["보병 장수 는 장수(張繡)의 얼굴을 쓰지 않는다", Portraits.face_for("보병 장수") == null and Portraits.face_for("장수") != null])
	for m in models:
		var path := "res://assets/units/heroes/%s.glb" % m
		var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
		if ps == null:
			checks.append(["%s loads" % m, false])
			continue
		var n := ps.instantiate()
		var ap := _anim(n)
		var ok := ap != null
		var miss := []
		if ok:
			for c in CLIPS:
				if not ap.has_animation(c) or ap.get_animation(c).get_track_count() == 0:
					miss.append(c)
		checks.append(["%s loads, clips %s" % [m, "ok" if ok and miss.is_empty() else "missing " + str(miss)], ok and miss.is_empty()])
		n.free()
	# every mapping target is a known model or an existing glb
	var targets := []
	for k in ["by_class", "by_troop", "signature"]:
		targets.append_array(D.get(k, {}).values())
	for v in D.get("generals", {}).values():
		targets.append_array(v.values() if v is Dictionary else [v])
	var bad := []
	for t in targets:
		var s := String(t)
		if not (s in models or (s.ends_with(".glb") and ResourceLoader.exists("res://assets/units/" + s))):
			bad.append(s)
	checks.append(["mapping targets exist %s" % str(bad), bad.is_empty()])
	TroopRules.load_data()
	var classes := []
	for t in TroopRules.types:
		if not String(t).begins_with("_"):
			var cls := TroopRules.klass(String(t))
			if not cls in classes:
				classes.append(cls)
	var nocls := classes.filter(func(c): return not D.get("by_class", {}).has(c))
	checks.append(["every troop class mapped %s" % str(nocls), nocls.is_empty()])
	# every named general on every map resolves to a loadable model
	var dir := DirAccess.open("res://data/maps")
	var count := 0
	var fails := []
	var famous := {}
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var mp: Variant = BattleGrid.read_json("res://data/maps/" + f)
		if not (mp is Dictionary):
			continue
		for d in mp.get("units", []):
			if not TroopBlock.is_general(d):
				continue
			count += 1
			var g := HeroModels.glb_for(d)
			var own := String(d.get("glb", ""))
			var use := g if g != "" else own
			if use == "" and g == "":
				# no glb and not remapped: only allowed for kept / no-model units
				fails.append("%s/%s: no model" % [f, d.get("name", "?")])
				continue
			if not ResourceLoader.exists("res://assets/units/" + use):
				fails.append("%s/%s: %s missing" % [f, d.get("name", "?"), use])
			var gid := HeroModels.general_of(d)
			var yt := gid == "" or String(TroopRules.gens.get(gid, {}).get("faction", "yellow")) == "yellow"
			if own in D.get("keep_glb", []) and g != "" and yt:
				fails.append("%s/%s: kept glb replaced" % [f, d.get("name", "?")])
			famous["%s|%s" % [f.get_basename(), String(d.get("name", ""))]] = use
	checks.append(["%d named generals on maps resolve %s" % [count, str(fails.slice(0, 5))], fails.is_empty() and count > 50])
	var expect := {
		"dingjun_mountain|황충": "heroes/hero_foot_bow.glb",
		"dingjun_mountain|하후연": "heroes/hero_foot_bow.glb",
		"dingjun_mountain|유비": "heroes/hero_foot_twin.glb",
		"dingjun_mountain|조운": "heroes/hero_foot_spear.glb",   # 정군산에선 보병을 이끈다 → 도보 창
		"changban|장비": "heroes/hero_foot_spear.glb",   # 장판에선 도보(도부수) 부대를 이끈다 → 장팔사모 도보
		"changban|조조": "unit_caocao.glb",
		"changban|허저": "heroes/hero_foot_heavy.glb",
		"changban|간옹": "heroes/hero_foot_fan.glb",          # 문관 — 황건 모형 대신 부채
		"chibi|제갈량": "heroes/hero_foot_fan.glb",
		"chibi|감녕": "heroes/hero_foot_sword_shield.glb",
		"chibi|태사자": "heroes/hero_foot_bow.glb",   # 배 위 궁병 → 도보 궁
		"fancheng_flood|관우": "unit_guanyu.glb",
		"forest_ambush|하후돈": "unit_xiahoudun.glb",
		"forest_ambush|전위": "heroes/hero_foot_halberd.glb",
		"great_field|마초": "heroes/hero_horse_spear.glb",
		"great_field|방통": "heroes/hero_foot_fan.glb",
		"hero_showcase|여포": "heroes/hero_horse_halberd.glb",
		"tongguan|양추": "heroes/hero_horse_bow.glb",
		"hulao_pass|화웅": "heroes/hero_foot_heavy.glb",       # 동탁군 맹장: 중갑 대도
	}
	for k in expect:
		checks.append(["%s -> %s (got %s)" % [k, expect[k], famous.get(k, "-")], famous.get(k, "") == expect[k]])
	# plain troop units keep their (hidden) model
	checks.append(["plain troop unit unchanged", HeroModels.glb_for({"name": "보병 부대", "troop": "spear", "general": false, "side": "player"}) == ""])
	checks.append(["p0 id with another name is not 조조", HeroModels.general_of({"id": "p0", "name": "황충"}) == "huangzhong"])
	var nf := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: nf += 1
	print("fails=%d" % nf)
	quit()
