class_name BattlePlan
## 계책: 전역도(scripts/theater_view.gd)에서 고른 것이 전투의 시작을 바꾼다.
## 자료: data/world/theaters/<전투 id>.json 의 "plans" — [{id, ask, options: [{id, name, hanja, text, good, risk, draw, patch}]}]
## patch 는 전투맵 json 을 읽은 직후에 덧씌운다 (맵 파일은 그대로):
##   units      {부대 id: {tile, hidden, …}}            structures [{kind, from: [c, r], to: [c, r]}]
##   rules      {…} 덮어쓰기                              groups     {적 그룹 id: {…}}  (rules.ai.groups)
##   events     {이벤트 id: {…}}                         add_events [이벤트, …]        objective  목표 글
## 고른 것은 Campaign.plans[전투 id] = [option id, …]. 시험·시뮬레이션은 --plan=a,b,c.


static func steps(battle: String) -> Array:
	var d: Variant = BattleGrid.read_json(TheaterView.DIR + battle + ".json") if TheaterView.exists(battle) else null
	return (d as Dictionary).get("plans", []) if d is Dictionary else []


## 처음 골라 두는 것: 단계마다 첫 선택지
static func default_picks(battle: String) -> Array:
	return steps(battle).map(func(s): return String(s["options"][0]["id"]))


static func option(step: Dictionary, id: String) -> Dictionary:
	for o in step["options"]:
		if String(o["id"]) == id:
			return o
	return {}


## 고른 선택지들 (모르는 id 는 첫 선택지로)
static func options(battle: String, picks: Array) -> Array:
	var out := []
	var ss := steps(battle)
	for i in ss.size():
		var o := option(ss[i], String(picks[i]) if i < picks.size() else "")
		out.append(o if not o.is_empty() else ss[i]["options"][0])
	return out


## 이 전투에 쓸 계책. [] 이면 맵 그대로.
static func current(battle: String) -> Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--plan="):
			return Array(a.get_slice("=", 1).split(","))
	var loop := Engine.get_main_loop() as SceneTree
	var c := loop.root.get_node_or_null("Campaign") if loop else null
	return (c.plans as Dictionary).get(battle, []) if c and c.active else []


static func summary(battle: String, picks: Array) -> String:
	return " · ".join(options(battle, picks).map(func(o): return String(o["name"]))) if not picks.is_empty() else ""


static func load_map(path: String, picks: Variant = null) -> BattleGrid:
	var id := path.get_file().get_basename()
	var p: Array = picks if picks is Array else current(id)
	if p.is_empty() or steps(id).is_empty():
		return BattleGrid.load_map(path)
	return BattleGrid.from_data(patched(path, p))


static func patched(path: String, picks: Array) -> Dictionary:
	var data: Dictionary = BattleGrid.read_json(path)
	if picks.is_empty():
		return data
	if not data.has("events"):
		data["events"] = []
	var os := options(path.get_file().get_basename(), picks)
	os.reverse()                        # 같은 부대를 건드리면 앞 단계의 계책이 이긴다 (고육계의 황개)
	for o in os:
		apply(data, o.get("patch", {}))
	return data


static func apply(data: Dictionary, p: Dictionary) -> void:
	for u in data.get("units", []):
		if p.get("units", {}).has(u["id"]):
			(u as Dictionary).merge(p["units"][u["id"]], true)
	for m in p.get("structures", []):
		for s in data["structures"]:
			if s["kind"] == m["kind"] and _same(s["cell"], m["from"]):
				s["cell"] = m["to"]
				break
	(data["rules"] as Dictionary).merge(p.get("rules", {}), true)
	for g in data["rules"].get("ai", {}).get("groups", []):
		if p.get("groups", {}).has(g["id"]):
			(g as Dictionary).merge(p["groups"][g["id"]], true)
	for e in data.get("events", []):
		if p.get("events", {}).has(e.get("id", "")):
			(e as Dictionary).merge(p["events"][e["id"]], true)
	(data["events"] as Array).append_array(p.get("add_events", []))
	if p.has("objective"):
		data["objective"] = p["objective"]


static func _same(a: Array, b: Array) -> bool:
	return int(a[0]) == int(b[0]) and int(a[1]) == int(b[1])
