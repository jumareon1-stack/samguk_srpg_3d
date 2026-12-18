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
	print("fails=%d" % fails)
	quit()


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
