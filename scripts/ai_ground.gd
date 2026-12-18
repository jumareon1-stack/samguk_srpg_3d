class_name AIGround
extends RefCounted
## 적군 플래너(EnemyAI)의 지형 전술 (docs/적AI.md 13장). 부대마다 그룹 명령 위에 덮어쓰는 임무를 준다.
##
## 1) 도하 유인·합공 — 다리·여울 앞을 늘 틀어막지 않고, 때로는 물가를 비워 물러나 있다가(lure) 건너온 부대를
##    둘레의 부대가 함께 치고(pocket) 하나는 물가를 막아 뒤를 끊는다(plug).
## 2) 성문 출격 — 닫힌 제 성문을 열고 나가 성문을 치는 적·외따로 붙은 적을 치거나 밖의 아군을 구하고(sortie),
##    일이 끝나거나 밀리면 안으로 돌아온다(sortie_back). 문은 적 차례가 끝나면 다시 닫힌다.
##
## 조정값: data/rules/ai.json "crossing"·"sortie". 맵 그룹에 "lure": false / "sortie": false 를 주면 그 그룹은 쓰지 않는다.

const WATER := ["river", "sea", "moat"]
const FAR := 1 << 20
const DETOUR := 7                        # 성문을 두고 돌아가는 길이 이만큼은 멀어야 안팎이 있는 성문이다

var ai                                   # EnemyAI
var b
var crossings: Array = []                # [{cells: {칸}, ends: [[칸], [칸]], d: [{칸: 걸음}, {…}], state, wait, cool, home, focus}]
var parties := {}                        # 성문 index -> {cells, units: {id: true}, inside, out}
var msg := ""                            # 이번 차례 화면에 띄울 한 줄
var _roles := {}                         # unit id -> 덮어쓸 명령 {order, src, …}
var _gate_hp := {}                       # 성문 index -> 지난 적 차례의 내구


func _init(planner) -> void:
	ai = planner
	b = planner.b
	if ai.side == "enemy" and bool(ai.P["crossing"]["enabled"]):
		_find_crossings()


## 이 부대가 따를 지형 전술 명령. 없으면 {}.
func role(u) -> Dictionary:
	return _roles.get(u.id, {})


func plan() -> void:
	_roles.clear()
	msg = ""
	if ai.side != "enemy":
		return
	if bool(ai.P["sortie"]["enabled"]):
		_plan_sorties()
	if bool(ai.P["crossing"]["enabled"]):
		for x in crossings:
			_plan_crossing(x)


func _log(s: String) -> void:
	if ai.log_on:
		print("[%s] 턴 %d 지형: %s" % [ai._tag(), int(b.turn), s])


static func _strength(us: Array) -> float:
	var s := 0.0
	for u in us:
		s += float(u.atk) * float(u.hp) / 100.0
	return s


## 걸어서 잰 거리 (보통 보병 기준, 닫힌 성문과 avoid 칸은 벽).
func _walk(from: Array, avoid := {}) -> Dictionary:
	var out := {}
	var q: Array = []
	for c in from:
		out[c] = 0
		q.append(c)
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if out.has(n) or avoid.has(n) or not b.grid.in_bounds(n) or not b.grid.passable(n) or b.grid.gates.has(n) or not b.grid.can_step(c, n):
				continue
			out[n] = int(out[c]) + 1
			q.append(n)
	return out


static func _melee(u) -> bool:
	var k := TroopRules.klass(u.troop)
	return not k in EnemyAI.RANGED and not k in ["strategist", "support"]


## 여러 부대가 이번 차례 t 에게 함께 줄 수 있는 피해.
func _pot(us: Array, t) -> float:
	var p := 0.0
	for u in us:
		if BattleGrid.manhattan(u.cell, t.cell) <= b._move_of(u) + b._range_of(u, u.cell):
			p += ai.exp_dmg(u, t, u.cell, t.cell)
	return p


## 임무를 새로 줄 수 있는 부대인가 (두목·호위·고정된 그룹·아직 자리를 지킬 부대는 뺀다).
## 유닛의 "hold" 는 그룹이 없을 때의 표시라 여기서는 보지 않는다: 제자리를 지킬 부대는 그룹 명령이 "hold" 다.
func _free(u, flag: String) -> bool:
	if u.hp <= 0 or u.side != ai.side or ai._is_vip(u) or u.is_boss or _roles.has(u.id) or bool(u.get_meta("routed", false)):
		return false
	if ai.role_of(u) == "bodyguard":
		return false
	var ua: Dictionary = ai.unit_ai.get(u.id, {})
	if ua.has("hold_until") and not ai._latched.has(u.id):
		return false
	var g: Dictionary = ai.by_unit.get(u.id, {})
	if g.is_empty() or bool(g["locked"]) or not bool(g.get(flag, true)):
		return false
	return String(g["cur"].get("order", "")) in ["guard", "advance", "reinforce", "delay"]


# ------------------------------------------------------------------ 도하 유인·합공

func _is_water(c: Vector2i) -> bool:
	return b.grid.in_bounds(c) and String(b.grid.tile(c)["type"]) in WATER and not b.grid.passable(c)


## 다리 칸, 또는 양옆 물 사이가 세 칸을 넘지 않는 좁은 땅(여울).
func _is_narrow(c: Vector2i) -> bool:
	if not b.grid.passable(c):
		return false
	var tl: Dictionary = b.grid.tile(c)
	for i in tl["structures"]:
		var k: Dictionary = b.grid.structure_kinds[b.grid.structures[i]["kind"]]
		if k.get("deck", false) or k.get("flammable", false):
			return false                             # 배와 연환 발판은 건널목이 아니라 싸움터다
		if k.has("span") and String(tl["type"]) in WATER:
			return true
	for ax in [Vector2i(1, 0), Vector2i(0, 1)]:
		var w := 1
		var shut := 0
		for dir in [ax, -ax]:
			var n: Vector2i = c + dir
			while w <= 3 and b.grid.in_bounds(n) and b.grid.passable(n):
				w += 1
				n += dir
			if _is_water(n):
				shut += 1
		if shut == 2 and w <= 3:
			return true
	return false


func _find_crossings() -> void:
	var cand := {}
	for r in b.grid.rows:
		for c in b.grid.cols:
			if _is_narrow(Vector2i(c, r)):
				cand[Vector2i(c, r)] = true
	var seen := {}
	var all := {}
	for c0 in cand:
		if seen.has(c0):
			continue
		var cells := {c0: true}
		var q: Array = [c0]
		while not q.is_empty():
			var c: Vector2i = q.pop_back()
			seen[c] = true
			for d in BattleGrid.DIRS:
				if cand.has(c + d) and not cells.has(c + d):
					cells[c + d] = true
					q.append(c + d)
		var near: Array = []
		for c in cells:
			for d in BattleGrid.DIRS:
				var n: Vector2i = c + d
				if not cells.has(n) and not near.has(n) and b.grid.in_bounds(n) and b.grid.passable(n) and b.grid.can_step(c, n):
					near.append(n)
		if near.is_empty() or cells.size() > 24:
			continue
		var w := _walk([near[0]], cells)
		var a := near.filter(func(n): return int(w.get(n, FAR)) <= 6)
		var z := near.filter(func(n): return int(w.get(n, FAR)) > 6)
		if z.is_empty():
			continue                                     # 물가의 곶: 건너편이 없다
		crossings.append({"cells": cells, "ends": [a, z], "state": "", "wait": 0, "cool": 0, "home": -1, "focus": null})
		all.merge(cells)
	for x in crossings:
		x["d"] = [_walk(x["ends"][0], all), _walk(x["ends"][1], all)]


## 칸이 건널목의 어느 쪽인가: 0·1, 건널목 위나 걸어서 이어지지 않는 곳은 -1.
func side_of(x: Dictionary, c: Vector2i) -> int:
	var d0 := int(x["d"][0].get(c, FAR))
	var d1 := int(x["d"][1].get(c, FAR))
	return -1 if d0 == d1 else (0 if d0 < d1 else 1)


func _plan_crossing(x: Dictionary) -> void:
	var C: Dictionary = ai.P["crossing"]
	x["cool"] = maxi(0, int(x["cool"]) - 1)
	# 시한이 다가오거나(적이 뚫어야 하는 맵) 건너기만 하면 지는 맵에서는 끌어들이지 않는다
	if ai.all_in or ai._runner != null or int(ai.objective.get("deadline", 0)) > 0 or ai.objective.get("block", {}).get("rect") is Array:
		x["state"] = ""
		return
	var mine := [[], []]
	for u in b.units:
		if _free(u, "lure"):
			var s := side_of(x, u.cell)
			if s >= 0 and int(x["d"][s][u.cell]) <= int(C["near"]):
				mine[s].append(u)
	var h: int = int(x["home"]) if String(x["state"]) != "" else (0 if mine[0].size() >= mine[1].size() else 1)
	var ds: Array = mine[h]
	var far: Array = []                                  # 아직 건너편이거나 다리 위
	var landed: Array = []                               # 우리 물가로 건너온 부대
	for f in ai._foes:
		var s := side_of(x, f.cell)
		if x["cells"].has(f.cell) or (s == 1 - h and int(x["d"][s][f.cell]) <= int(C["near"])):
			far.append(f)
		elif s == h and int(x["d"][s][f.cell]) <= int(C["pocket"]):
			landed.append(f)
	var st := String(x["state"])
	if ds.size() < 2 or (far.is_empty() and landed.is_empty()) or landed.size() > int(C["max_landed"]):
		x["state"] = ""
		return
	if st == "":
		if far.is_empty() or not landed.is_empty() or int(x["cool"]) > 0:
			return
		var want := float(C["base"]) + _style_bias(ds)
		if _strength(far) > _strength(ds):
			want += float(C["outnumbered"])              # 정면으로 막기 버거우면 나눠서 친다
		var rng = b.get("rng")
		if rng is RandomNumberGenerator:
			want += rng.randf_range(-1.0, 1.0) * float(C["random"])
		if want < 0.5:
			x["cool"] = int(C["cooldown"])               # 이번에는 물가에서 막는다
			return
		x["home"] = h
		x["wait"] = 0
		st = "lure"
		_log("도하 유인 — %d부대가 물가를 비우고 물러난다" % ds.size())
	elif landed.is_empty():
		if st == "pocket":
			x["wait"] = 0
			st = "lure" if not far.is_empty() else ""
		else:
			x["wait"] = int(x["wait"]) + 1
			if int(x["wait"]) >= int(C["max_wait"]):
				x["cool"] = int(C["cooldown"])           # 걸려들지 않는다 — 본래 임무로
				st = ""
				_log("유인을 거둔다")
	if not landed.is_empty() and st != "pocket":
		var ripe: bool = landed.size() >= 2 or int(x.get("bait", 0)) >= 1 or ds.any(func(u): return u.hp < int(ai._hp_prev.get(u.id, u.hp)))
		for t in landed:
			if _pot(ds, t) >= float(C["kill_share"]) * t.hp:
				ripe = true
		x["bait"] = int(x.get("bait", 0)) + 1
		if ripe:
			st = "pocket"
			msg = "적이 강을 건넌 %s을(를) 에워싼다!" % landed[0].display_name
			_log("합공 — 건너온 %s" % ", ".join(landed.map(func(f): return f.display_name)))
	if landed.is_empty():
		x["bait"] = 0
	x["state"] = st
	if st == "lure":
		var src := _ring(x, h)
		for u in ds:
			_roles[u.id] = {"order": "lure", "target": null, "src": src, "x": x, "h": h}
	elif st == "pocket":
		_pocket(x, h, ds, far, landed)


## 지휘관 성향: 매복·신중형은 끌어들이기를 좋아하고, 사수·맹진형은 막아서거나 달려든다.
func _style_bias(ds: Array) -> float:
	match String(ai._style_of_group(ai.by_unit[ds[0].id])):
		"ambush":
			return 0.3
		"cautious":
			return 0.2
		"stalwart", "reckless":
			return -0.3
	return 0.0


## 물러나 기다릴 자리: 물가에서 몇 칸 안쪽, 아군(플레이어)이 다음 차례에 칠 수 없는 칸.
func _ring(x: Dictionary, h: int) -> Array:
	var C: Dictionary = ai.P["crossing"]
	var d: Dictionary = x["d"][h]
	for span in [[int(C["ring_min"]), int(C["ring_max"])], [int(C["ring_max"]) + 1, int(C["ring_max"]) + 4]]:
		var out: Array = d.keys().filter(func(c): return int(d[c]) >= span[0] and int(d[c]) <= span[1] and not ai._threat.has(c))
		if out.size() >= 3:
			return out
	return d.keys().filter(func(c): return int(d[c]) >= int(C["ring_min"]) and int(d[c]) <= int(C["ring_max"]))


func _pocket(x: Dictionary, h: int, ds: Array, far: Array, landed: Array) -> void:
	var best = landed[0]
	var bv := -1.0
	for t in landed:                                     # 함께 쓰러뜨리기 쉬운 부대부터
		var v: float = ai.prio(null, t) * minf(1.5, _pot(ds, t) / maxf(1.0, t.hp))
		if v > bv:
			bv = v
			best = t
	x["focus"] = best
	var src: Array = landed.map(func(f): return f.cell)
	for u in ds:
		_roles[u.id] = {"order": "pocket", "target": null, "src": src, "x": x, "h": h, "focus": best}
	# 뒤를 끊는다: 건너편에 남은 부대가 있으면 가장 튼튼한 근접 부대 하나가 빈 물가에 선다
	var mouth: Array = x["ends"][h].filter(func(c): return b._unit_at(c) == null)
	if far.is_empty() or mouth.is_empty() or ds.size() < 3:
		return
	var plug = null
	for u in ds:
		if not _melee(u) or float(u.hp) < 0.6 * u.max_hp:
			continue
		if not mouth.any(func(c): return BattleGrid.manhattan(c, u.cell) <= b._move_of(u)):
			continue
		if plug == null or u.hp > plug.hp:
			plug = u
	if plug != null:
		_roles[plug.id]["src"] = mouth
		_roles[plug.id]["plug"] = true


# ------------------------------------------------------------------ 성문 출격

func _plan_sorties() -> void:
	var S: Dictionary = ai.P["sortie"]
	if b.grid.gates.is_empty():
		parties.clear()
		return
	var open := _walk(ai._foes.map(func(f): return f.cell))     # 아군(플레이어)이 지금 걸어 닿는 곳
	var done := {}
	for c in b.grid.gates:
		var gd: Dictionary = b.grid.gates[c]
		var id := int(gd["index"])
		if done.has(id):
			continue
		done[id] = true
		var was_hit: bool = int(gd["hp"]) < int(_gate_hp.get(id, gd["hp"]))
		_gate_hp[id] = int(gd["hp"])
		var sides := _gate_sides(gd["cells"], open)
		if parties.has(id):
			sides = [parties[id]["into"], parties[id]["out"]]    # 나가 있는 동안에는 안팎이 뒤바뀌지 않는다
		if sides.is_empty():
			parties.erase(id)
			continue
		_plan_gate(id, gd, sides[0], sides[1], was_hit, S)
	for id in parties.keys():
		if not done.has(id):
			parties.erase(id)                            # 부서진 성문


## [안쪽 칸들, 바깥 칸들]. 바깥 = 플레이어에게 가까운 쪽. 성벽 계단·무너진 곳으로 멀리 돌아 들어올 수 있는 성도 많아서
## 걸음 차로 가른다. 차이가 DETOUR 보다 작으면 (이미 뚫렸거나 성문이 길을 막지 않는다) [].
func _gate_sides(cells: Array, open: Dictionary) -> Array:
	var into: Array = []
	var out: Array = []
	var near := {}
	for c in cells:
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if cells.has(n) or not b.grid.in_bounds(n) or not b.grid.passable(n) or not b.grid.can_step(c, n):
				continue
			near[n] = int(open.get(n, FAR))
	if near.is_empty():
		return []
	var lo: int = near.values().min()
	for n in near:
		(out if int(near[n]) < lo + DETOUR else into).append(n)
	return [into, out] if lo < FAR and not into.is_empty() and not out.is_empty() else []


func _plan_gate(id: int, gd: Dictionary, into: Array, out: Array, was_hit: bool, S: Dictionary) -> void:
	var din := _walk(into)
	var dout := _walk(out)
	var party: Dictionary = parties.get(id, {"units": {}, "into": into, "out": out})
	var outer := func(c: Vector2i) -> bool: return int(dout.get(c, FAR)) < int(din.get(c, FAR))
	var name := String(gd.get("name", "성문"))
	var rng := int(S["range"])
	var foes: Array = ai._foes.filter(func(f): return int(dout.get(f.cell, FAR)) <= rng and outer.call(f.cell))
	var beyond: Array = ai._foes.filter(func(f): return int(dout.get(f.cell, FAR)) <= rng + 4 and outer.call(f.cell))
	var breached: bool = ai._foes.any(func(f): return int(din.get(f.cell, FAR)) <= int(S["muster"]) and not outer.call(f.cell))
	var outside: Array = []                              # 이미 나가 있는 출격대
	for uid in party["units"].keys():
		var u = ai._unit(uid)
		if u == null or u.hp <= 0:
			party["units"].erase(uid)
		elif outer.call(u.cell):
			outside.append(u)
	var friends: Array = b.units.filter(func(u): return u.hp > 0 and u.side == ai.side and not party["units"].has(u.id) and int(dout.get(u.cell, FAR)) <= rng + 4 and outer.call(u.cell))
	var push: bool = ai.all_in or ai.sally
	# 밖에 나간 부대: 칠 적이 없거나 밀리면 들어온다
	if not outside.is_empty():
		var hp := 0.0
		var mx := 0.0
		for u in outside:
			hp += u.hp
			mx += u.max_hp
		var back: bool = not push and (foes.is_empty() or hp < float(S["retreat"]) * mx
			or _strength(beyond) > float(S["outnumbered"]) * _strength(outside + friends))
		if back:
			_log("%s 출격대가 돌아온다" % name)
		for u in outside:
			if _roles.has(u.id) or ai._is_vip(u):
				continue
			_roles[u.id] = {"order": "sortie_back" if back else "sortie", "target": null, "gates": gd["cells"], "dout": dout, "push": push,
				"src": into if back else (foes if not foes.is_empty() else ai._foes).map(func(f): return f.cell)}
		if back:
			parties[id] = party
			return
	var cand: Array = b.units.filter(func(u): return int(din.get(u.cell, FAR)) <= int(S["muster"]) and not outer.call(u.cell) and _melee(u) and float(u.hp) >= 0.5 * u.max_hp and _free(u, "sortie"))
	cand.sort_custom(func(p, q): return int(din[p.cell]) < int(din[q.cell]))
	# 성벽 위·문 안쪽의 궁병은 남아서 엄호한다
	var cover: Array = []
	for u in b.units:
		if u.hp > 0 and u.side == ai.side and TroopRules.klass(u.troop) in EnemyAI.RANGED and not outside.has(u) \
				and mini(int(din.get(u.cell, FAR)), BattleGrid.manhattan(u.cell, gd["cells"][0])) <= int(S["muster"]):
			cover.append(u)
	var total := cand.size() + cover.size()
	var n := cand.size() if ai.all_in else clampi(total - roundi(total * float(S["keep"])), mini(1, cand.size()), cand.size())
	var go: Array = cand.slice(0, n)
	var why := _why(go, cover, foes, beyond, friends + outside, dout, was_hit, S) if not push else ("총공격" if ai.all_in else "교착을 깨려고")
	if cand.is_empty() or why == "" or breached:         # 성안에 든 적이 먼저다
		party["units"] = _ids(outside)
		_keep(id, party)
		return
	party["units"] = _ids(outside + go)
	parties[id] = party
	var src: Array = (foes if not foes.is_empty() else (beyond if not beyond.is_empty() else ai._foes)).map(func(f): return f.cell)
	for u in go:
		_roles[u.id] = {"order": "sortie", "target": null, "gates": gd["cells"], "dout": dout, "push": push, "src": src}
	_log("%s 출격(%s) — %s" % [name, why, ", ".join(go.map(func(u): return u.display_name))])


func _keep(id: int, party: Dictionary) -> void:
	if party["units"].is_empty():
		parties.erase(id)
	else:
		parties[id] = party


static func _ids(us: Array) -> Dictionary:
	var out := {}
	for u in us:
		out[u.id] = true
	return out


## 문을 열고 나갈 까닭. 없으면 "".
func _why(go: Array, cover: Array, foes: Array, beyond: Array, friends: Array, dout: Dictionary, was_hit: bool, S: Dictionary) -> String:
	if go.is_empty() or foes.is_empty():
		return ""
	var share := float(S["share"])
	match String(ai._style_of_group(ai.by_unit[go[0].id])):
		"reckless", "raider":
			share *= 0.6
		"cautious":
			share *= 1.3
		"stalwart":
			share *= 1.6                                 # 사수형은 확실할 때만
	if go.size() + cover.size() == 1:
		share = maxf(share, 1.0)                         # 혼자라면 끝낼 수 있을 때만
	var weak := false                                    # 이번에 크게 깎거나 쓰러뜨릴 수 있는 적
	var kill := false                                    # 나가면 확실히 끝낼 수 있는 다친 적
	var ram := false                                     # 성문을 치는 적 (충차, 또는 성문 앞에 붙은 부대)
	for t in foes:
		if _pot(go + cover, t) < share * t.hp:
			continue
		weak = true
		kill = kill or _pot(go + cover, t) * 0.85 >= t.hp
		if int(dout[t.cell]) == 0 and (was_hit or float(t.siege) > 1.0):
			ram = true
	if not weak:
		return ""
	var odds := _strength(go + cover + friends) / maxf(1.0, _strength(beyond))
	if ram and odds >= float(S["local"]) * 0.6:
		return "성문을 치는 적"
	if friends.any(func(u): return u.hp < int(ai._hp_prev.get(u.id, u.hp))) and odds >= float(S["local"]) * 0.8:
		return "밖의 아군 구원"
	if kill and odds >= float(S["local"]) * 0.45:
		return "다친 적"                                  # 치고 바로 돌아온다 (outnumbered 면 다음 차례에 복귀)
	if odds >= float(S["local"]):
		return "외따로 붙은 적"
	return ""


# ------------------------------------------------------------------ EnemyAI.decide 가 부르는 것

## 출격대에게는 제 성문이 길이다.
func cost_fn(u, base: Callable) -> Callable:
	var gates: Array = role(u).get("gates", [])
	if gates.is_empty():
		return base
	return func(c: Vector2i) -> int: return 1 if gates.has(c) and b.grid.gates.has(c) else int(base.call(c))


## 그 칸에 멈추는 값 (더하는 점수).
func stop_value(u, s: Vector2i) -> float:
	var r: Dictionary = role(u)
	if r.is_empty():
		return 0.0
	var C: Dictionary = ai.P["crossing"]
	match String(r["order"]):
		"lure":                                          # 물가를 비워 둔다
			var d := int(r["x"]["d"][int(r["h"])].get(s, 0))
			return -float(C["landing_penalty"]) * (1.0 if d <= 1 else (0.4 if d == 2 else 0.0))
		"pocket":                                        # 건너편까지 쫓아가지 않는다
			return 0.0 if side_of(r["x"], s) == int(r["h"]) else -float(C["landing_penalty"]) * 1.5
		"sortie":                                        # 성문에서 너무 멀어지지 않는다
			if bool(r["push"]):
				return 0.0
			return -12.0 * maxf(0.0, float(int(r["dout"].get(s, 0)) - int(ai.P["sortie"]["range"])))
	return 0.0


## 표적 중요도 배수.
func prio(u, t) -> float:
	var r: Dictionary = role(u)
	if String(r.get("order", "")) != "pocket":
		return 1.0
	if t == r["focus"]:
		return float(ai.P["crossing"]["focus"])
	return 1.1 if side_of(r["x"], t.cell) == int(r["h"]) else 0.8
