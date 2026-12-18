class_name BattleLog
extends Node
## 전투 행동 로그 (JSON Lines) — 대량 자동 전투를 돌려 분석하기 위한 기록 (docs/시뮬레이션_로그.md).
## --log=<path.jsonl> 또는 --log_dir=<dir> (→ <map>_<seed>_<difficulty>_<시각>.jsonl) 일 때만 켠다.
## 한 줄에 사건 하나: {"ev": 종류, "t": 라운드, "ph": "player"|"enemy", "seq": 순번, ...}.
##
## battle.gd 는 얇은 고리만 부른다 (if blog: blog.xxx(...)): strike·hurt·died·tactic·event·decide·end.
## 이동은 BattleUnit.walk 의 정적 고리(on_walk)로 모든 이동(아군·적·자동·와해 도주)을 잡는다.
## 나머지(차례 시작·회복·사기 와해·포획·패주·성문 피해·증원 등장·적 AI 계획)는 sync() 가 상태를 견주어 찾아낸다 —
## 사건을 쓰기 직전과 매 프레임(_process)에. 적 AI(scripts/enemy_ai.gd)·점수(battle_score.gd)는 읽기만 한다.

const VERSION := 1
const QUIET := ["hurt", "death", "heal", "capture", "fled", "rout", "rally", "hp", "ai_note", "gate", "levelup"]

var b: Node
var path := ""
var _f: FileAccess
var seq := 0
var closed := false
var _hp := {}                 # unit id -> last known hp
var _seen := {}               # unit id -> true (on the field)
var _lv := {}                 # unit id -> troop level (승급)
var _flags := {}              # unit id -> {routed, captured, fled}
var _gates := {}              # gate index -> [name, hp]
var _pp := -1                 # last _phase_player (0/1), -1 = none yet
var _plan_turn := {}          # side -> last planned turn logged
var _notes_n := {}            # side -> notes logged this turn
var _hits := {}               # victim id -> {attacker id: round}
var _last_hit := {}           # victim id -> attacker id
var _tac := {}                # tactic being resolved: {id, by, at, targets: {id: dmg}, z0}
var _actor := ""              # last unit that moved / struck (gate damage, event triggers)
var _assist_rounds := 1


## Opens the log when --log / --log_dir is given (else null) and writes the header.
static func open(battle: Node) -> BattleLog:
	var args: Dictionary = battle.get("_args") if battle.get("_args") is Dictionary else {}
	var p := String(args.get("log", ""))
	if p == "" and args.has("log_dir"):
		var dir := String(args["log_dir"])
		DirAccess.make_dir_recursive_absolute(dir)
		var mp := String(battle.get("map_path")).get_file().get_basename()
		var ts := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
		p = dir.path_join("%s_%s_%s_%s.jsonl" % [mp, String(args.get("seed", "7")), Difficulty.current(), ts])
	if p == "" or p == "1":
		return null
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		push_warning("BattleLog: cannot open %s" % p)
		return null
	var l := BattleLog.new()
	l.name = "BattleLog"
	l.b = battle
	l.path = p
	l._f = f
	battle.add_child(l)
	l._header()
	return l


## BattleUnit.walk calls this for every mover.
static func on_walk(u: Node, p: Array) -> void:
	var par := u.get_parent()
	if par == null:
		return
	var l = par.get("blog")
	if l != null and l is BattleLog:
		l.walk(u, p)


# ------------------------------------------------------------------ writing

static func c2(v) -> Variant:
	if v is Vector2i or v is Vector2:
		return [int(v.x), int(v.y)]
	return v


static func r3(x: float) -> float:
	return snappedf(x, 0.001)


func _write(kind: String, d: Dictionary) -> void:
	if _f == null or closed:
		return
	seq += 1
	var o := {"ev": kind, "t": int(b.turn), "ph": "player" if bool(b.get("_phase_player")) else "enemy", "seq": seq}
	for k in d:
		o[k] = d[k]
	_f.store_line(JSON.stringify(o))


## Any event: first catch up with state changes (so they come in order), then write.
func ev(kind: String, d := {}) -> void:
	if closed:
		return
	sync()
	if not kind in QUIET and not _tac.is_empty():
		_close_tactic()
	_write(kind, d)


func _process(_d: float) -> void:
	if not closed:
		sync()


func _exit_tree() -> void:
	if _f:
		_f.flush()


# ------------------------------------------------------------------ unit info

static func unit_info(u: Node) -> Dictionary:
	var d := {"id": u.id, "name": u.display_name, "side": u.side, "troop": u.troop, "gid": String(u.get_meta("gid", "")),
		"cls": String(u.get_meta("cls", "")), "glv": int(u.get_meta("glv", 1)), "lv": TroopRules.level_of(u),
		"hp": u.hp, "max_hp": u.max_hp, "atk": u.atk, "move": u.move, "range": u.attack_range, "cell": c2(u.cell),
		"boss": u.is_boss, "general": u.general, "items": u.get_meta("items", []), "tactics": u.tactics,
		"morale": int(u.get_meta("morale", 0))}
	var st = u.get_meta("stats", {})
	if st is Dictionary:
		d["stats"] = {"lead": int(st.get("lead", 0)), "war": int(st.get("war", 0)), "int": int(st.get("int", 0)), "cha": int(st.get("cha", 0))}
	return d


func _alive(side: String) -> int:
	return b.units.filter(func(x): return x.side == side and x.hp > 0).size()


static func game_version() -> String:
	var acc := ""
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			acc += "%s:%d;" % [f, FileAccess.get_modified_time("res://scripts/" + f)]
	return "v%d-%s" % [VERSION, acc.md5_text().left(10)]


func _header() -> void:
	var args: Dictionary = b._args
	var us: Array = []
	for u in b.units:
		us.append(unit_info(u))
		_seen[u.id] = true
		_hp[u.id] = u.hp
	var res: Array = []
	var rv = b.get("_reserve")
	if rv is Dictionary:
		for id in rv:
			var d: Dictionary = rv[id]
			res.append({"id": String(id), "name": String(d.get("name", "")), "side": String(d.get("side", "")), "troop": String(d.get("troop", ""))})
	var g: BattleGrid = b.grid
	var R: Dictionary = g.rules
	var sc = AIRules.score()
	if sc is Dictionary:
		_assist_rounds = int(sc.get("assist_rounds", 1))
	_write("header", {"v": VERSION, "game": game_version(), "map": String(b.map_path).get_file().get_basename(), "map_name": g.map_name,
		"seed": int(args.get("seed", 7)), "difficulty": Difficulty.current(), "glv": int(args.get("glv", 0)), "tier": int(args.get("tier", 0)),
		"plan": ",".join(BattlePlan.current(String(b.map_path).get_file().get_basename())), "roster": String(args.get("roster", "")), "ai": String(args.get("ai", "planner")), "player_ai": String(args.get("player_ai", "planner")), "args": args.duplicate(), "autoplay": args.has("autoplay"),
		"cols": g.cols, "rows": g.rows, "objective": g.objective, "weather": String(b.get("weather")),
		"rules": {"win": R.get("win", []), "lose": R.get("lose", []), "turn_limit": int(R.get("turn_limit", 0))},
		"units": us, "reserve": res, "date": Time.get_datetime_string_from_system()})
	_snap_gates()
	_pp = 1 if bool(b.get("_phase_player")) else 0
	_turn_start()


func _snap_gates() -> void:
	for c in b.grid.gates:
		var gd: Dictionary = b.grid.gates[c]
		var i := int(gd.get("index", -1))
		if not _gates.has(i):
			_gates[i] = [String(gd.get("name", "성문")), int(gd.get("hp", 0)), c2(c)]


func _turn_start() -> void:
	var hp := {}
	var mor := {}
	for u in b.units:
		if u.hp > 0:
			hp[u.id] = u.hp
			mor[u.id] = int(u.get_meta("morale", 0))
	_write("turn_start", {"alive": {"player": _alive("player"), "enemy": _alive("enemy")}, "hp": hp, "morale": mor})
	if _f:
		_f.flush()


# ------------------------------------------------------------------ state diff

## Compares the battle's state with what was last logged and writes what changed.
func sync() -> void:
	if closed or b == null:
		return
	var pp := 1 if bool(b.get("_phase_player")) else 0
	# 새로 나타난 부대 (복병·증원)
	var fresh: Array = []
	for u in b.units:
		if not _seen.has(u.id):
			_seen[u.id] = true
			_hp[u.id] = u.hp
			fresh.append(unit_info(u))
	if not fresh.is_empty():
		_write("spawn", {"units": fresh})
	for u in b.units:
		var old := int(_hp.get(u.id, u.hp))
		var fl: Dictionary = _flags.get(u.id, {})
		if bool(u.get_meta("captured", false)) and not fl.get("captured", false):
			fl["captured"] = true
			_write("capture", {"u": u.id, "name": u.display_name, "side": u.side, "by": String(_last_hit.get(u.id, "")), "cell": c2(u.cell)})
		elif bool(u.get_meta("fled", false)) and not fl.get("fled", false):
			fl["fled"] = true
			_write("fled", {"u": u.id, "name": u.display_name, "side": u.side, "cell": c2(u.cell), "by": String(u.get_meta("last_hit_by", ""))})
		var rt := bool(u.get_meta("routed", false))
		if rt != bool(fl.get("routed", false)) and u.hp > 0:
			_write("rout" if rt else "rally", {"u": u.id, "side": u.side, "morale": int(u.get_meta("morale", 0)), "cell": c2(u.cell)})
		fl["routed"] = rt
		_flags[u.id] = fl
		var lv := TroopRules.level_of(u)
		var lv_up := _lv.has(u.id) and int(_lv[u.id]) != lv
		if lv_up:
			_write("levelup", {"u": u.id, "lv": lv, "max_hp": u.max_hp, "atk": u.atk, "hp": u.hp})
		_lv[u.id] = lv
		if lv_up:
			pass                                         # 승급으로 는 HP 는 회복이 아니다
		elif u.hp > old and old > 0:
			_write("heal", {"u": u.id, "amt": u.hp - old, "hp": u.hp})
		elif u.hp < old and not fl.get("captured", false) and not fl.get("fled", false):
			_write("hp", {"u": u.id, "amt": old - u.hp, "hp": u.hp})
		_hp[u.id] = u.hp
	# 성문
	var live := {}
	for c in b.grid.gates:
		var gd: Dictionary = b.grid.gates[c]
		var i := int(gd.get("index", -1))
		live[i] = true
		if not _gates.has(i):
			_gates[i] = [String(gd.get("name", "성문")), int(gd.get("hp", 0)), c2(c)]
		var was := int(_gates[i][1])
		if int(gd["hp"]) != was:
			_write("gate", {"gate": _gates[i][0], "cell": _gates[i][2], "dmg": was - int(gd["hp"]), "hp": int(gd["hp"]), "by": _actor, "broken": false})
			_gates[i][1] = int(gd["hp"])
	for i in _gates.keys():
		if not live.has(i) and int(_gates[i][1]) >= 0:
			_write("gate", {"gate": _gates[i][0], "cell": _gates[i][2], "dmg": int(_gates[i][1]), "hp": 0, "by": _actor, "broken": true})
			_gates[i][1] = -1
	# AI 계획 (진영의 차례마다 한 번) 과 결단: 적군 플래너 b._ai, 아군 자동 전투 플래너 b.auto.planner (같은 EnemyAI)
	for side in ["enemy", "player"]:
		var ai = _planner(side)
		if ai == null:
			continue
		if int(ai.turn_planned) == int(b.turn) and int(_plan_turn.get(side, -999)) != int(b.turn):
			_plan_turn[side] = int(b.turn)
			_notes_n[side] = 0
			var pd := _ai_plan(ai)
			pd["side"] = side
			_write("ai_plan", pd)
		var notes: PackedStringArray = ai.notes
		while int(_notes_n.get(side, 0)) < notes.size():
			_write("ai_note", {"side": side, "text": notes[int(_notes_n.get(side, 0))]})
			_notes_n[side] = int(_notes_n.get(side, 0)) + 1
	if pp != _pp:
		_pp = pp
		_turn_start()


func _ai_plan(ai) -> Dictionary:
	var gs: Array = []
	for g in ai.groups:
		var cur: Dictionary = g.get("cur", {})
		var tgt = cur.get("target")
		var f = ai._focus.get(g["id"]) if ai.get("_focus") is Dictionary else null
		gs.append({"id": String(g["id"]), "name": String(g.get("name", "")), "units": g.get("units", []),
			"order": String(cur.get("order", "")), "why": String(cur.get("why", "")), "target": c2(tgt),
			"alive": int(g.get("alive", 0)), "ratio": r3(float(g.get("ratio", 1.0))), "engaged": bool(g.get("engaged", false)),
			"attacked": bool(g.get("attacked", false)), "sprung": bool(g.get("sprung", false)), "style": String(g.get("style", "")),
			"focus": f.id if f != null and f is Object else ""})
	var adapt := {}
	if ai.get("adapt") is Dictionary:
		adapt = ai.adapt.duplicate()
	return {"stance": String(ai.army.get("stance", "")), "all_in": bool(ai.all_in), "sally": bool(ai.sally),
		"line": String(ai.plan_line), "groups": gs, "adapt": adapt, "objective": ai.objective.duplicate(true) if ai.objective is Dictionary else {}}


func _planner(side: String):
	var ai = b.get("_ai") if side == "enemy" else b.auto.planner
	return ai if ai is EnemyAI else null


func _ai_tag(u: Node, d: Dictionary) -> void:
	var ai = _planner(u.side)
	if ai == null:
		return
	var g = ai.by_unit.get(u.id)
	if g is Dictionary:
		var cur: Dictionary = g.get("cur", {})
		d["grp"] = String(g["id"])
		d["ord"] = String(cur.get("order", ""))
		if String(cur.get("why", "")) != "":
			d["why"] = String(cur["why"])


# ------------------------------------------------------------------ hooks (battle.gd / BattleUnit)

func walk(u: Node, p: Array) -> void:
	var cells: Array = []
	var cost := 0
	var cf: Callable = b._cost_fn(u) if b.has_method("_cost_fn") else Callable()
	for c in p:
		if c == u.cell and cells.is_empty():
			continue
		cells.append(c2(c))
		if cf.is_valid():
			cost += maxi(int(cf.call(c)), 0)
	if cells.is_empty():
		return
	_actor = u.id
	var d := {"u": u.id, "side": u.side, "from": c2(u.cell), "to": cells[cells.size() - 1], "path": cells, "cost": cost}
	if Morale.is_routed(u):
		d["flee"] = true
	_ai_tag(u, d)
	ev("move", d)


## Player autoplay's choice (battle.auto.act): where it decided to go.
func decide(u: Node, dest: Vector2i, score := 0) -> void:
	ev("decide", {"u": u.id, "from": c2(u.cell), "dest": c2(dest), "score": score})


## One blow (battle._strike), before the damage lands. power < 1 = a counter.
func strike(a: Node, t: Node, dmg: int, power: float, crit: bool, cap := false) -> void:
	_actor = a.id
	var g: BattleGrid = b.grid
	var cb := {}
	if a.hp > 0:
		cb = TroopRules.combat(a, t, b, power < 1.0)
	var d := {"a": a.id, "d": t.id, "aside": a.side, "dmg": dmg, "crit": crit, "counter": power < 1.0, "cap": cap,
		"mult": r3(float(cb.get("mult", 1.0))), "def": r3(float(cb.get("def", 0.0))), "dist": BattleGrid.manhattan(a.cell, t.cell),
		"ac": c2(a.cell), "dc": c2(t.cell), "ta": String(g.tile(a.cell).get("type", "")), "td": String(g.tile(t.cell).get("type", "")),
		"ha": r3(g.height(a.cell)), "hd": r3(g.height(t.cell)), "hp_after": maxi(t.hp - dmg, 0), "atroop": a.troop, "dtroop": t.troop}
	_ai_tag(a, d)
	ev("attack", d)


## Every real HP loss (BattleUnit.hurt → battle._on_unit_hurt). src = battle.dmg_src.
func hurt(u: Node, amount: int, src: Dictionary) -> void:
	sync_hp_only(u, amount)
	var by = src.get("by")
	var kind := String(src.get("kind", "nature"))
	var bid := ""
	if by != null and by is Object and is_instance_valid(by):
		bid = String(by.id)
	elif kind == "fire" and b.get("score") != null:
		var fb = b.score._fire_by.get("enemy" if u.side == "player" else "player")
		bid = String(fb) if fb != null else ""
	if bid != "" and bid != u.id:
		if not _hits.has(u.id):
			_hits[u.id] = {}
		_hits[u.id][bid] = int(b.turn)
		_last_hit[u.id] = bid
	var d := {"u": u.id, "side": u.side, "amt": amount, "hp": u.hp, "by": bid, "kind": kind}
	if src.has("tactic"):
		d["tac"] = String(src["tactic"])
	if not _tac.is_empty() and kind == "tactic":
		_tac["targets"][u.id] = int(_tac["targets"].get(u.id, 0)) + amount
	_write("hurt", d)


func sync_hp_only(u: Node, _amount: int) -> void:
	_hp[u.id] = u.hp           # the hurt itself is already in u.hp — not an unexplained loss
	sync()                     # earlier changes first


## A unit fell (BattleUnit.died → battle._on_unit_died).
func died(u: Node, src: Dictionary) -> void:
	var by = src.get("by")
	var kid := ""
	if by != null and by is Object and is_instance_valid(by):
		kid = String(by.id)
	elif _last_hit.has(u.id) and String(src.get("kind", "")) == "fire":
		kid = String(_last_hit[u.id])
	var assists: Array = []
	for aid in _hits.get(u.id, {}):
		if aid != kid and int(b.turn) - int(_hits[u.id][aid]) <= _assist_rounds:
			assists.append(aid)
	_hits.erase(u.id)
	var kc = null
	var ku = b._unit_by_id(kid) if kid != "" and b.has_method("_unit_by_id") else null
	if ku != null:
		kc = c2(ku.cell)
	_hp[u.id] = 0
	_write("death", {"u": u.id, "name": u.display_name, "side": u.side, "troop": u.troop, "cell": c2(u.cell), "by": kid,
		"kind": String(src.get("kind", "nature")), "tac": String(src.get("tactic", "")), "assists": assists, "kcell": kc})


## A tactic begins (battle.tactics.cast — player, autoplay and enemy casts alike).
func tactic(kind: String, c: Vector2i, by: Node) -> void:
	ev("tactic", {"id": kind, "by": by.id if by else "", "side": by.side if by else "", "at": c2(c), "from": c2(by.cell) if by else null})
	_tac = {"id": kind, "by": by.id if by else "", "at": c2(c), "targets": {}, "z0": _zones()}
	if by:
		_actor = by.id


func _zones() -> Dictionary:
	var z := {}
	for k in ["fire", "flood", "mud", "rubble"]:
		z[k] = (b.land.get(k) as Dictionary).size()
	return z


func _close_tactic() -> void:
	var z := _zones()
	var dz := {}
	for k in z:
		var n := int(z[k]) - int(_tac["z0"].get(k, 0))
		if n != 0:
			dz[k] = n
	var ts: Array = []
	for id in _tac["targets"]:
		var u = b._unit_by_id(id) if b.has_method("_unit_by_id") else null
		ts.append({"u": id, "dmg": int(_tac["targets"][id]), "side": u.side if u else ""})
	var t := _tac
	_tac = {}
	_write("tactic_end", {"id": t["id"], "by": t["by"], "at": t["at"], "targets": ts, "zones": dz})


## A map event fires (battle._run_event: ambush trigger, scheduled reinforcement, AI-sprung ambush).
func event(e: Dictionary) -> void:
	ev("event", {"message": String(e.get("message", "")), "spawn": e.get("spawn", []), "turn": int(e.get("turn", 0)),
		"trigger": e.get("trigger", null), "reveal": e.get("reveal", null), "by": _actor})


## Battle over (end of battle._game_over, after growth is recorded).
func end(text: String, won: bool) -> void:
	if closed:
		return
	sync()
	if not _tac.is_empty():
		_close_tactic()
	var surv: Array = []
	var units: Array = []
	for u in b.units:
		var row := {"id": u.id, "name": u.display_name, "side": u.side, "hp": u.hp, "max_hp": u.max_hp, "cell": c2(u.cell),
			"glv": int(u.get_meta("glv", 1)), "lv": TroopRules.level_of(u), "exp": int(u.get_meta("exp", 0)) - int(u.get_meta("exp0", 0)),
			"captured": bool(u.get_meta("captured", false)), "fled": bool(u.get_meta("fled", false))}
		units.append(row)
		if u.hp > 0:
			surv.append(u.id)
	var sc := {}
	var sco = b.get("score")
	if sco != null:
		sc = sco.summary()
		var recs := {}
		for id in sco.recs:
			var r: Dictionary = sco.recs[id]
			recs[id] = {"k": int(r["k"]), "d": int(r["d"]), "a": int(r["a"]), "dealt": int(r["dealt"]), "taken": int(r["taken"]),
				"obj": r3(float(r["obj"])), "tac": r3(float(r["tac"])), "total": r3(BattleScore.total(r))}
		sc["recs"] = recs
	var ros = b._roster() if b.has_method("_roster") else {}
	_write("end", {"result": "win" if won else "lose", "text": text, "turn": int(b.turn),
		"alive": {"player": _alive("player"), "enemy": _alive("enemy")},
		"total": {"player": b.units.filter(func(x): return x.side == "player").size(), "enemy": b.units.filter(func(x): return x.side == "enemy").size()},
		"survivors": surv, "units": units, "score": sc, "growth": ros,
		"captured": b.get_meta("ext_captured", []), "fled": b.get_meta("ext_fled", []), "routs": int(b.get_meta("ext_routs", 0))})
	closed = true
	if _f:
		_f.flush()
		_f.close()
		_f = null
