class_name BattleAuto extends RefCounted
## 자동 전투(--autoplay): 아군도 AI 가 움직인다. --player_ai=legacy · --ai=legacy 는 비교 시뮬레이션용 단순 AI.

var planner: EnemyAI               # 아군 쪽 플래너

var battle: Battle


func _init(b: Battle) -> void:
	battle = b


## --autoplay: the player side is played by a simple AI too, a little faster than normal.
func run() -> void:
	Engine.time_scale = float(battle._args.get("speed", "3"))
	print("[BATTLE] %s 시뮬레이션 시작: 아군 %d, 적 %d" % [battle.grid.map_name, battle.units.filter(func(x): return x.side == "player").size(), battle.units.filter(func(x): return x.side == "enemy").size()])
	await battle.get_tree().create_timer(1.0).timeout
	if battle._args.has("burst"):                            # 연속 화면: 깜빡임 같은 문제를 찾을 때
		_burst.call(int(battle._args["burst"]))
	var shot_turn := -1
	while battle.state != battle.State.GAME_OVER:
		if not (battle._phase_player and battle.state == battle.State.PLAYER_SELECT):
			await battle.get_tree().process_frame
			continue
		if battle.turn != shot_turn and battle.turn in [1, 3]:      # 몇 장면 남긴다
			shot_turn = battle.turn
			battle._save_shot(String(battle._args.get("wshot", "user://sim.png")).get_basename() + "_t%d_%s.png" % [battle.turn, String(battle.map_path.get_file().get_basename())])
		if battle.turn > 40:
			battle._game_over("시뮬레이션: 40턴 초과")
			break
		for u in battle.units.duplicate():
			if battle.state == battle.State.GAME_OVER:
				break
			if u.hp <= 0 or u.side != "player" or u.acted:
				continue
			await act(u)
			if battle.state == battle.State.GAME_OVER:
				break
			if not u.acted and u.hp > 0:
				battle._finish_unit(u)
			elif not battle._check_end() and u.hp <= 0 and battle._phase_player and battle.state == battle.State.BUSY:
				battle.state = battle.State.PLAYER_SELECT           # 반격에 쓰러진 장수는 _finish_unit 을 거치지 않는다
		if battle._phase_player and battle.state == battle.State.PLAYER_SELECT and not battle.units.any(func(x): return x.hp > 0 and x.side == "player" and not x.acted):
			battle._end_player_turn()                        # 마지막 장수가 쓰러졌을 때도 차례를 넘긴다
		await battle.get_tree().process_frame
	Engine.time_scale = 1.0
	var cpn := battle.get_node_or_null("/root/Campaign")
	if not (cpn and cpn.active):                      # 단독 시뮬레이션은 끝나면 닫는다 (캠페인은 월드맵으로)
		await battle.get_tree().create_timer(1.0).timeout
		battle.get_tree().quit()


## Walking distance from every cell to the nearest of `sources`, for unit `u` (its terrain costs,
## walls and slopes). Closed gates count as passable but dear (they get battered down on the way).
func _field(u: BattleUnit, sources: Array) -> Dictionary:
	var cf := battle._cost_fn(u)
	var gate_cells := {}
	for g in battle.grid.gates:
		for gc in battle.grid.gates[g]["cells"]:
			gate_cells[Vector2i(gc[0], gc[1]) if gc is Array else gc] = true
	var dist := {}
	var buckets := {0: []}
	for c in sources:
		dist[c] = 0
		buckets[0].append(c)
	var k := 0
	var maxk := 0
	while k <= maxk:
		if buckets.has(k):
			for cur in buckets[k]:
				if int(dist[cur]) != k:
					continue
				for d in BattleGrid.DIRS:
					var n: Vector2i = cur + d
					if not battle.grid.in_bounds(n):
						continue
					var step := 0
					if gate_cells.has(n) or gate_cells.has(cur):
						step = 8
					else:
						step = int(cf.call(cur))            # walking n -> cur costs cur's terrain
						if step < 0 or not battle.grid.can_step(n, cur):
							continue
					var nd := k + maxi(step, 1)
					if not dist.has(n) or nd < int(dist[n]):
						dist[n] = nd
						if not buckets.has(nd):
							buckets[nd] = []
						buckets[nd].append(n)
						maxk = maxi(maxk, nd)
			buckets.erase(k)
		k += 1
	return dist


func _burst(n: int) -> void:
	var base := String(battle._args.get("wshot", "user://sim.png")).get_basename()
	for i in n:
		for k in 3:
			await battle.get_tree().process_frame
		battle._save_shot("%s_burst_%03d.png" % [base, i])


## 아군 한 부대의 차례. 보통은 적군과 같은 플래너(EnemyAI, docs/적AI.md)가 맡는다.
## legacy: 목적지가 있는 부대는 달리고, 쓰러지면 지는 부대는 물러서고, 나머지는 가까운 적에게 붙는다.
func act(u: BattleUnit) -> void:
	var foes := battle.units.filter(func(x): return x.hp > 0 and x.side == "enemy")
	if foes.is_empty():
		return
	if String(battle._args.get("player_ai", "planner")) != "legacy":
		if planner == null:
			planner = EnemyAI.new(battle, "player")
		await planner.act(u)
		return
	var R: Dictionary = battle.grid.rules
	var goal: Array = []
	for c in R.get("win", []):
		if String(c.get("type", "")) == "reach" and (c.get("ids", []).is_empty() or c.get("ids", []).has(u.id)):
			goal = c["rect"]
	var defend := false                       # 버티기(survive) 맵: 제자리 근처를 지키며 다가온 적만 친다
	for c in R.get("win", []):
		if String(c.get("type", "")) == "survive":
			defend = true
	if not u.has_meta("home"):
		u.set_meta("home", u.cell)
	var precious := false
	for c in R.get("lose", [{"type": "dead", "ids": [String(R.get("commander", "caocao"))]}]):
		if String(c.get("type", "")) == "dead" and c.get("ids", []).has(u.id):
			precious = true
	var src: Array = []
	if not goal.is_empty():
		for x in range(int(goal[0]), int(goal[2]) + 1):
			for y in range(int(goal[1]), int(goal[3]) + 1):
				src.append(Vector2i(x, y))
	else:
		for f in foes:
			src.append(f.cell)
	var field := _field(u, src)
	battle.reach = battle.grid.reachable(u.cell, battle._move_of(u), battle.land.walls(battle._cells_of("enemy")), battle._cost_fn(u))
	var stops := BattleGrid.destinations(battle.reach, u.cell, battle._all_cells())
	var best := u.cell
	var best_score := 1 << 30
	for s in stops:
		if defend and goal.is_empty() and BattleGrid.manhattan(s, u.get_meta("home")) > 2:
			continue
		var near := 99
		for f in foes:
			near = mini(near, BattleGrid.manhattan(s, f.cell))
		var fd := int(field.get(s, 999))
		var score := 0
		if not goal.is_empty():
			# 목표로 달리되 적의 다음 차례 사정권은 피해 간다 (다칠수록 더 조심)
			var threat := 0
			for f in foes:
				if BattleGrid.manhattan(s, f.cell) <= battle._move_of(f) + f.attack_range:
					threat += 1
			var care := 8.0 + 30.0 * (1.0 - float(u.hp) / maxf(1.0, u.max_hp))
			score = fd * 20 + int(threat * care) + (40 if near <= 1 else 0)
		elif precious:
			score = -mini(near, 6) * 10 + (0 if near > 1 else 30) + mini(fd, 40)
		else:
			var r := battle._range_of(u, s)
			var hit := false
			var boss_hit := false
			for f in foes:
				var dd := BattleGrid.manhattan(s, f.cell)
				if dd <= r and TroopRules.can_attack(u, dd):
					hit = true
					boss_hit = boss_hit or f.is_boss
			score = (0 if hit else 10 + fd * 10) - (6 if boss_hit else 0)
			if defend:
				score = (0 if hit else 10) - int(battle.grid.defense(s) * 40.0) + BattleGrid.manhattan(s, u.get_meta("home"))
			for d in BattleGrid.DIRS:                   # 성문 앞에 서면 부술 수 있다
				if battle.grid.gates.has(s + d) and not hit:
					score -= 25
		score = score * 4 + int(battle.reach[s]["cost"])
		if score < best_score:
			best_score = score
			best = s
	if battle.blog: battle.blog.decide(u, best, best_score)
	if best != u.cell:
		await u.walk(battle.grid, battle.grid.path_to(battle.reach, best))
		if await battle._check_events(u):                 # 복병·시야 이벤트: 사람이 걸어 들어갈 때와 같이
			return
	if not u.tactics.is_empty() and not precious and await legacy_tactic(u):
		return
	var tgt: BattleUnit = null
	var gate := Vector2i(-1, -1)
	for c in battle._targets_from(u, u.cell):
		var t := battle._unit_at(c)
		if t and t.side == "enemy" and (tgt == null or (t.is_boss and not tgt.is_boss) or (t.is_boss == tgt.is_boss and t.hp < tgt.hp)):
			tgt = t
		elif t == null and battle.grid.gates.has(c):
			gate = c
	if tgt:
		await battle._do_attack(u, tgt, true)
	elif gate.x >= 0:
		await battle._attack_gate(u, gate)


## Autoplay: cast the best tactic from where u stands when it beats a plain attack. Value is in
## "attacks": the tactic's power per enemy hit (allies caught count against it). Once-per-battle
## tactics wait for a crowd. True when a tactic was used (the unit's turn is over).
func legacy_tactic(u: BattleUnit) -> bool:
	var tp := TroopRules.tactic_power(u, "fire")
	var foe_at := func(c: Vector2i) -> float:
		var t := battle._unit_at(c)
		if t == null or t.hp <= 0:
			return 0.0
		return 1.0 if t.side != u.side else -1.2
	var best_v := 0.0
	var best_k := ""
	var best_c := Vector2i.ZERO
	for k in u.tactics:
		if k in battle.ONCE and u.has_meta("used_" + k):
			continue
		var wm := battle.tactics.weather_mult(k)
		for c in battle.tactics.targets(u, u.cell, k):
			var v := 0.0
			match k:
				"thunder":
					v = foe_at.call(c) * TacticDB.power(k, "center_wet" if battle.land.is_wet(c) else "center", 1.5)
				"rock":
					v = foe_at.call(c) * TacticDB.power(k, "center", 1.2)
					for d in BattleGrid.DIRS:
						v += maxf(0.0, foe_at.call(c + d)) * TacticDB.power(k, "side", 0.6) * 0.5
				"dragon", "water":
					for dy in range(-2, 3):
						for dx in range(-2, 3):
							var dist := absi(dx) + absi(dy)
							if dist <= 2:
								var f: float = foe_at.call(c + Vector2i(dx, dy))
								if k == "dragon":
									v += maxf(0.0, f) * TacticDB.power(k, "center" if dist == 0 else "ring1" if dist == 1 else "ring2", 1.0) + 0.3 * maxf(0.0, f)
								else:
									v += f * (TacticDB.power(k, "all", 0.3) + 0.4)
				"fire":
					for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						v += foe_at.call(c + d) * (0.9 if d == Vector2i.ZERO else 0.4)
					if battle.land.is_tinder(c):             # 마른 갈대밭: 한 번에 두 칸 둘레가 탄다
						for dy in range(-3, 4):
							for dx in range(-3, 4):
								var q := absi(dx) + absi(dy)
								if q >= 1 and q <= 3 and battle.land.is_tinder(c + Vector2i(dx, dy)):
									v += foe_at.call(c + Vector2i(dx, dy)) * (0.8 if q <= 2 else 0.4)
				"dragon_line":
					var step := Vector2i(signi(c.x - u.cell.x), signi(c.y - u.cell.y))
					var n := u.cell + step
					while true:
						v += maxf(0.0, foe_at.call(n)) * TacticDB.power(k, "line", 1.1) + 0.2 * maxf(0.0, foe_at.call(n))
						if n == c:
							break
						n += step
				"tail":
					var fwd := Vector2i(signi(c.x - u.cell.x), 0) if absi(c.x - u.cell.x) >= absi(c.y - u.cell.y) else Vector2i(0, signi(c.y - u.cell.y))
					var side := Vector2i(-fwd.y, fwd.x)
					for hc in [c - side, c, c + side]:
						v += maxf(0.0, foe_at.call(hc)) * TacticDB.power(k, "row", 1.0)
				"rally":
					var n_al := 0
					for a in battle.units:
						if a.hp > 0 and a.side == u.side and a != u and not a.acted and BattleGrid.manhattan(a.cell, c) <= int(TacticDB.power(k, "radius", 2)):
							n_al += 1
					v = n_al * (TacticDB.power(k, "next_attack", 1.25) - 1.0) / maxf(tp, 0.1)
			v *= tp * wm
			if k in battle.ONCE:
				v -= 1.5                              # 한 번뿐: 큰 판에 아낀다
			if v > best_v:
				best_v = v
				best_k = k
				best_c = c
	if best_k == "" or best_v < 1.0:
		return false
	await battle._do_tactic(u, best_k, best_c)
	return true


func legacy_enemy(e: BattleUnit) -> void:
	var players := battle.units.filter(func(x): return x.hp > 0 and x.side == "player")
	if players.is_empty():
		return
	var nearest: BattleUnit = players[0]
	for p in players:
		if BattleGrid.manhattan(p.cell, e.cell) < BattleGrid.manhattan(nearest.cell, e.cell):
			nearest = p
	# the leader holds his camp until someone comes close
	if e.hold and BattleGrid.manhattan(nearest.cell, e.cell) > 4:
		return
	battle.reach = battle.grid.reachable(e.cell, battle._move_of(e), battle.land.walls(battle._cells_of("player")), battle._cost_fn(e))
	var stops := BattleGrid.destinations(battle.reach, e.cell, battle._all_cells())
	var best := e.cell
	var best_score := 1 << 20
	for s in stops:
		var score := 1000
		var r := battle._range_of(e, s)
		for p in players:
			var dist := BattleGrid.manhattan(s, p.cell)
			var gap := maxi(dist - r, 0)
			# in reach is best; archers prefer to keep their distance
			score = mini(score, gap * 10 + (0 if gap == 0 else 5) - (3 if p.id == "caocao" else 0) - (2 if gap == 0 and dist == r else 0))
		score += battle.reach[s]["cost"]
		if score < best_score:
			best_score = score
			best = s
	if best != e.cell:
		await e.walk(battle.grid, battle.grid.path_to(battle.reach, best))
	var tgt: BattleUnit = null
	for c in battle._targets_from(e, e.cell):
		var t := battle._unit_at(c)
		if t and (tgt == null or t.hp < tgt.hp):
			tgt = t
	if tgt:
		await battle._do_attack(e, tgt, false)
