extends SceneTree
## 월드맵 데이터·캠페인 검사: 지명·길 연결, 캠페인 단계가 가리키는 지명·세력·전투맵이 모두 있는지.
func _init() -> void:
	var fails := 0
	var places := {}
	for p in BattleGrid.read_json("res://data/world/places.json"):
		places[String(p["id"])] = p
	var routes: Array = BattleGrid.read_json("res://data/world/routes.json")
	var factions: Dictionary = BattleGrid.read_json("res://data/world/factions.json")
	var adj := {}
	for r in routes:
		for pr in [[r["a"], r["b"]], [r["b"], r["a"]]]:
			if not adj.has(pr[0]):
				adj[pr[0]] = []
			adj[pr[0]].append(pr[1])
	# connectivity from 낙양
	var seen := {"luoyang": true}
	var q := ["luoyang"]
	while not q.is_empty():
		var c = q.pop_front()
		for n in adj.get(c, []):
			if not seen.has(n):
				seen[n] = true
				q.append(n)
	var ok: bool = seen.size() == places.size()
	print(("OK   " if ok else "FAIL ") + "길로 모든 지명 연결 (%d/%d)" % [seen.size(), places.size()])
	fails += 0 if ok else 1
	var camp: Dictionary = BattleGrid.read_json("res://data/campaign/yeonui.json")
	var bad := []
	for k in camp["start_control"]:
		if not places.has(k) or not factions.has(camp["start_control"][k]):
			bad.append(k)
	for ch in camp["chapters"]:
		if ch.has("battle") and not FileAccess.file_exists("res://data/maps/%s.json" % ch["battle"]):
			bad.append(ch["battle"])
		for part in ["intro", "win", "lose"]:
			for st in ch.get(part, []):
				if st.has("focus") and typeof(st["focus"]) == TYPE_STRING and not places.has(st["focus"]):
					bad.append(st["focus"])
				if st.has("mark") and not places.has(st["mark"]["place"]):
					bad.append(st["mark"]["place"])
				if st.has("control"):
					for k in st["control"]:
						if not places.has(k) or not factions.has(st["control"][k]):
							bad.append(k)
				if st.has("march"):
					for k in st["march"]["path"]:
						if not places.has(k):
							bad.append(k)
					if not factions.has(st["march"].get("faction", "")):
						bad.append(st["march"].get("faction", ""))
					if MarchColumn.tex(String(st["march"].get("troop", "spear"))) == null or MarchColumn.tex(String(st["march"].get("lead", "hero_horse"))) == null:
						bad.append("행군 그림 없음: " + str(st["march"]))
					for nm in st["march"].get("who", []):
						if Portraits.face_for(String(nm)) == null:
							bad.append("행군 얼굴 없음: " + String(nm))
				if st.has("say") and st.get("who", "") != "" and Portraits.id_for(String(st["who"])) == "":
					bad.append("초상화 없음: " + String(st["who"]))
	print(("OK   " if bad.is_empty() else "FAIL ") + "캠페인 %d장 참조 %s" % [camp["chapters"].size(), str(bad)])
	fails += 0 if bad.is_empty() else 1
	var order := _order(BattleGrid.read_json("res://data/campaign/liubei.json"))
	print(("OK   " if order.is_empty() else "FAIL ") + "유비전 이야기 순서 %s" % str(order))
	fails += 0 if order.is_empty() else 1
	ok = ResourceLoader.exists("res://assets/world/height.png") and ResourceLoader.exists("res://assets/world/map_2d.png")
	print(("OK   " if ok else "FAIL ") + "구운 지도 그림")
	fails += 0 if ok else 1
	fails += _march_check()
	fails += _theater_check()
	fails += _plan_check()
	print("fails=%d" % fails)
	quit()


## 행군 대열: 길이·물길·도착 자리가 맞는가
func _march_check() -> int:
	var c := MarchColumn.new()
	c.setup({"troop": "spear", "size": "l"}, PackedVector2Array([Vector2(0, 0), Vector2(400, 0), Vector2(400, 300)]), PackedByteArray([0, 1]), Color.RED)
	var good: bool = c.length > 650.0 and c.length < 700.0 and not c.at(50.0)[2] and c.at(600.0)[2] and (c.at(c.length)[0] as Vector2).is_equal_approx(Vector2(400, 300))
	good = good and c._figures().size() == 1 + 30 + 4
	c.free()
	print(("OK   " if good else "FAIL ") + "행군 대열")
	return 0 if good else 1


## 연표가 거꾸로 가지 않고, 나눈 만화가 첫 쪽부터 끝 쪽까지 빠짐·겹침 없이 이어지는가.
func _order(camp: Dictionary) -> Array:
	var bad := []
	var year := 0
	for ch in camp["chapters"]:
		for part in ["intro", "win"]:
			var next := {}
			for st in ch.get(part, []):
				if st.has("year"):
					if int(st["year"]) < year:
						bad.append("%s %s: %d년 뒤에 %d년" % [ch["id"], part, year, int(st["year"])])
					year = int(st["year"])
				if st.has("comic") and st.has("pages"):
					var f := String(st["comic"])
					if int(st["pages"][0]) != int(next.get(f, 1)):
						bad.append("%s: %d쪽이 이어지지 않음" % [f.get_file(), int(st["pages"][0])])
					next[f] = int(st["pages"][1]) + 1
			for f in next:
				var d := DirAccess.open(String(f) + "/book")
				if d:
					var n := Array(d.get_files()).filter(func(x): return x.begins_with("page_") and x.ends_with(".import")).size()
					if n != int(next[f]) - 1:
						bad.append("%s: 그림 %d쪽, 이야기 %d쪽" % [String(f).get_file(), n, int(next[f]) - 1])
			if part == "intro":
				year = maxi(year, int(ch.get("year", 0)))
	return bad


## 전역도: 그림·진영 그림·세력이 있고, beats 가 있는 것만 부르며, 이야기 단계가 있는 전역도를 부른다.
func _theater_check() -> int:
	var bad := []
	var fac: Dictionary = BattleGrid.read_json("res://data/world/factions.json")
	for id in ScenarioModel.theaters():
		var d: Dictionary = BattleGrid.read_json(TheaterView.DIR + id + ".json")
		if not ResourceLoader.exists(String(d["image"])):
			bad.append("%s: 그림 없음" % id)
		var sheet := Rect2(Vector2.ZERO, TheaterView._v(d["size"]))
		for part in ["camps", "armies", "fleets"]:
			for k in d.get(part, {}):
				var e: Dictionary = d[part][k]
				if e.has("faction") and not fac.get("factions", fac).has(e["faction"]):
					bad.append("%s %s: 세력 %s" % [id, k, e["faction"]])
				for p in [e.get("at"), e.get("form", {}).get("at")] + Array(e.get("line", [])):
					if p != null and not sheet.has_point(TheaterView._v(p)):
						bad.append("%s %s: 지도 밖" % [id, k])
		for c in d.get("camps", {}).values():
			if not ResourceLoader.exists("res://assets/world/2d/icons/%s.png" % c["icon"]):
				bad.append("%s: 진영 그림 %s" % [id, c["icon"]])
		for b in d["beats"]:
			for pair in [["army", "armies"], ["fleet", "fleets"]]:
				for k in TheaterView._list(b.get(pair[0])):
					if not d[pair[1]].has(k):
						bad.append("%s: beats 의 %s" % [id, k])
			for c in b.get("camps", []):
				if not d["camps"].has(c):
					bad.append("%s: beats 의 진영 %s" % [id, c])
	for f in ["liubei", "yeonui"]:
		for ch in BattleGrid.read_json("res://data/campaign/%s.json" % f)["chapters"]:
			for st in ch.get("intro", []) + ch.get("win", []):
				if st.has("theater") and not TheaterView.exists(String(st["theater"])):
					bad.append("%s %s: 전역도 %s 없음" % [f, ch["id"], st["theater"]])
	print(("OK   " if bad.is_empty() else "FAIL ") + "전역도 " + "; ".join(bad))
	return 0 if bad.is_empty() else 1


## 계책: 첫 선택지는 맵 그대로이고, patch 는 있는 부대·구조물·이벤트·적 그룹만 건드리며, 아군이 설 수 있는 칸에 선다.
func _plan_check() -> int:
	var bad := []
	for id in ScenarioModel.theaters():
		var path := "res://data/maps/%s.json" % id
		var raw: Dictionary = BattleGrid.read_json(path)
		var ss := BattlePlan.steps(id)
		if ss.is_empty():
			continue
		if not raw.has("events"):
			raw["events"] = []
		if JSON.stringify(BattlePlan.patched(path, BattlePlan.default_picks(id))) != JSON.stringify(raw):
			bad.append("%s: 첫 선택지가 맵을 바꾼다" % id)
		var ids: Array = raw["units"].map(func(u): return u["id"])
		var evs: Array = raw["events"].map(func(e): return e.get("id", ""))
		var grp: Array = raw["rules"].get("ai", {}).get("groups", []).map(func(g): return g["id"])
		var all := [[]]                              # 모든 조합
		for s in ss:
			var next := []
			for a in all:
				for o in s["options"]:
					next.append(a + [String(o["id"])])
			all = next
			for o in s["options"]:
				var p: Dictionary = o["patch"]
				for pair in [["units", ids], ["events", evs], ["groups", grp]]:
					for k in p.get(pair[0], {}):
						if not k in pair[1]:
							bad.append("%s %s: %s 의 %s 가 맵에 없음" % [id, o["id"], pair[0], k])
				for m in p.get("structures", []):
					if not raw["structures"].any(func(x): return x["kind"] == m["kind"] and BattlePlan._same(x["cell"], m["from"])):
						bad.append("%s %s: 옮길 %s %s 없음" % [id, o["id"], m["kind"], m["from"]])
		for picks in all:
			var g := BattlePlan.load_map(path, picks)
			var at := {}
			for u in g.units:
				if u.get("hidden", false):
					continue
				var c := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
				if at.has(c):
					bad.append("%s %s: %s 와 %s 가 한 칸" % [id, picks, at[c], u["name"]])
				if not g.passable(c) and not (g.in_bounds(c) and TroopRules.troop(String(u.get("troop", ""))).get("abilities", {}).get("swim", {}).get("costs", {}).has(String(g.tile(c)["type"]))):   # 수군은 물을 헤엄친다
					bad.append("%s %s: %s 가 못 서는 칸 %s" % [id, picks, u["name"], c])
				at[c] = u["name"]
		print("     계책 조합 %d가지" % all.size())
	print(("OK   " if bad.is_empty() else "FAIL ") + "계책 " + "; ".join(bad))
	return 0 if bad.is_empty() else 1
