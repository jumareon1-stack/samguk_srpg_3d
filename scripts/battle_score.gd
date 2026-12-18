class_name BattleScore
extends RefCounted
## 전투 점수 (docs/적AI.md 6장): 부대마다 킬·데스·어시스트, 준/받은 피해, 목표 점수, 계책 점수, 합계.
## battle.gd 의 얇은 고리가 먹인다: 모든 피해는 BattleUnit.hurt 신호로 (누가·무엇으로는 battle.dmg_src),
## 성문 피해 gate(), 계책 시전 cast(), 차례마다의 목표 점수는 EnemyAI 플래너가 objective().
## 적 AI 는 recent()·loss_*() 로 최근 흐름을 읽어 개인 전술을 바꾼다.
##
## 합계 = dealt×준 피해 + 목표 + 계책 + kill×킬 + assist×어시 − death×데스 (기본 0.25·25·10·20)
## 어시스트 = 죽은 부대를 이번·지난 라운드(assist_rounds)에 때린 다른 부대, 또는 그 킬을 낸 부대를 고무(rally)한 책사.
## 모든 가중치는 data/rules/score.json (AIRules.score()).

var b                                   # battle (or a test double: grid, units, turn)
var recs := {}                          # id -> record
var _hits := {}                         # victim id -> {attacker id: round}
var _rally := {}                        # ally id -> [caster id, round]
var _fire_by := {}                      # side -> caster id of the last fire tactic (불길이 나중에 태운 몫)
var _cast_now := {}                     # tactic being cast: {by, kind, foes: {}, dmg}
var _snaps: Array = []                  # [{round, id -> [total, dealt, taken, kills, deaths]}]
var _loss := {}                         # side -> [[round, source id, kind, dmg]]
var _targets := {"player": [], "enemy": []}   # side -> ids whose harm serves that side's fixed objective


func _init(battle) -> void:
	b = battle
	var R: Dictionary = b.grid.rules
	for c in R.get("win", [{"type": "boss"}]):
		if String(c.get("type", "")) == "defeat":
			_targets["player"].append_array(c.get("ids", []))
	for c in R.get("lose", [{"type": "dead", "ids": [String(R.get("commander", "caocao"))]}]):
		if String(c.get("type", "")) == "dead":
			_targets["enemy"].append_array(c.get("ids", []))


func rec(u) -> Dictionary:
	if not recs.has(u.id):
		recs[u.id] = {"id": u.id, "name": u.display_name, "side": u.side, "k": 0, "d": 0, "a": 0, "dealt": 0.0,
			"taken": 0.0, "obj": 0.0, "tac": 0.0, "notes": {}}
	return recs[u.id]


static func total(r: Dictionary) -> float:
	var W := AIRules.score()
	return float(W["dealt"]) * float(r["dealt"]) + float(r["obj"]) + float(r["tac"]) + float(W["kill"]) * int(r["k"]) \
		+ float(W["assist"]) * int(r["a"]) - float(W["death"]) * int(r["d"])


static func _w(k: String) -> float:
	return float(AIRules.score()[k])


func _round() -> int:
	return int(b.turn)


func _is_target(attacker_side: String, t) -> bool:
	return _targets.get(attacker_side, []).has(t.id) or (attacker_side == "player" and t.is_boss)


## Every hit (BattleUnit.hurt). src = battle.dmg_src: {by, kind: attack|tactic|fire, tactic} or {} (자연재해 등).
func hurt(t, amount: int, src: Dictionary) -> void:
	if amount <= 0:
		return
	var by = src.get("by")
	var kind := String(src.get("kind", "nature"))
	if by == null and kind == "fire":
		var fid = _fire_by.get("enemy" if t.side == "player" else "player")
		by = _unit(String(fid)) if fid != null else null
	rec(t)["taken"] = float(rec(t)["taken"]) + amount
	if not _loss.has(t.side):
		_loss[t.side] = []
	_loss[t.side].append([_round(), by.id if by != null else "", kind, amount])
	if by != null and by != t:
		var r := rec(by)
		if by.side == t.side:
			r["tac"] = float(r["tac"]) - amount * _w("self_harm")          # 제 편을 태웠다
		else:
			r["dealt"] = float(r["dealt"]) + amount
			if kind in ["tactic", "fire"]:
				r["tac"] = float(r["tac"]) + amount * _w("tactic_dmg")
				if kind == "tactic" and not _cast_now.is_empty() and _cast_now["by"] == by:
					_cast_now["foes"][t.id] = true
			if _is_target(by.side, t):
				r["obj"] = float(r["obj"]) + amount * _w("objective_dmg")
				_note(r, "objective_hits")
			if not _hits.has(t.id):
				_hits[t.id] = {}
			_hits[t.id][by.id] = _round()
	if t.hp <= 0:
		_died(t, by)


func _died(t, killer) -> void:
	var rt := rec(t)
	rt["d"] = int(rt["d"]) + 1
	var kid := ""
	if killer != null and killer.side != t.side:
		var rk := rec(killer)
		rk["k"] = int(rk["k"]) + 1
		kid = killer.id
		if _is_target(killer.side, t):
			rk["obj"] = float(rk["obj"]) + _w("objective_kill")
		var ra = _rally.get(kid)
		if ra != null and _round() - int(ra[1]) <= int(_w("assist_rounds")) and String(ra[0]) != kid:
			var rc = recs.get(String(ra[0]))
			if rc != null:
				rc["a"] = int(rc["a"]) + 1
	for aid in _hits.get(t.id, {}):
		if aid != kid and _round() - int(_hits[t.id][aid]) <= int(_w("assist_rounds")) and recs.has(aid):
			recs[aid]["a"] = int(recs[aid]["a"]) + 1
	_hits.erase(t.id)


## Gate damage (성문) — objective points for the side breaking in.
func gate(a, dmg: int) -> void:
	var r := rec(a)
	r["obj"] = float(r["obj"]) + dmg * _w("gate_dmg")


## After a tactic resolves: units caught, rally buffs (어시스트 근거), fire owner.
func cast_begin(by, kind: String) -> void:
	_cast_now = {"by": by, "kind": kind, "foes": {}}


func cast_end(by, kind: String) -> void:
	if by == null:
		_cast_now = {}
		return
	var r := rec(by)
	if not _cast_now.is_empty() and _cast_now["by"] == by:
		r["tac"] = float(r["tac"]) + _w("tactic_per_foe") * _cast_now["foes"].size()
	if kind in ["fire", "dragon", "dragon_line"]:
		_fire_by[by.side] = by.id
	if kind == "rally":
		var n := 0
		for a in b.units:
			if a.hp > 0 and a.side == by.side and a != by and a.has_meta("rally"):
				_rally[a.id] = [by.id, _round()]
				n += 1
		r["tac"] = float(r["tac"]) + _w("rally_per_ally") * n
	_note(r, "tactics")
	_cast_now = {}


func objective(u, pts: float, why := "") -> void:
	var r := rec(u)
	r["obj"] = float(r["obj"]) + pts
	if why != "":
		_note(r, why)


static func _note(r: Dictionary, k: String) -> void:
	r["notes"][k] = int(r["notes"].get(k, 0)) + 1


func _unit(id: String):
	for u in b.units:
		if u.id == id:
			return u
	return null


# ------------------------------------------------------------------ recent flow (AI reads these)

## Called at each enemy phase start: remembers where everyone stood.
func snapshot() -> void:
	var s := {"round": _round()}
	for id in recs:
		var r: Dictionary = recs[id]
		s[id] = [total(r), float(r["dealt"]), float(r["taken"]), int(r["k"]), int(r["d"]), int(r["a"])]
	_snaps.append(s)
	if _snaps.size() > 8:
		_snaps.pop_front()


## Change over the last n snapshots: {score, dealt, taken, k, d, a}.
func recent(u, n := 2) -> Dictionary:
	var r := rec(u)
	var now := [total(r), float(r["dealt"]), float(r["taken"]), int(r["k"]), int(r["d"]), int(r["a"])]
	var old := [0.0, 0.0, 0.0, 0, 0, 0]
	if _snaps.size() >= n:
		old = _snaps[_snaps.size() - n].get(u.id, old)
	elif not _snaps.is_empty():
		old = _snaps[0].get(u.id, old)
	return {"score": now[0] - old[0], "dealt": now[1] - old[1], "taken": now[2] - old[2], "k": now[3] - old[3],
		"d": now[4] - old[4], "a": now[5] - old[5]}


## Damage a side took in the last n rounds: {total, by_kind: {kind: dmg}, by_src: {id: dmg}}.
func losses(side: String, n := 2) -> Dictionary:
	var out := {"total": 0.0, "by_kind": {}, "by_src": {}}
	for e in _loss.get(side, []):
		if _round() - int(e[0]) >= n:
			continue
		out["total"] = float(out["total"]) + float(e[3])
		out["by_kind"][e[2]] = float(out["by_kind"].get(e[2], 0.0)) + float(e[3])
		if String(e[1]) != "":
			out["by_src"][e[1]] = float(out["by_src"].get(e[1], 0.0)) + float(e[3])
	return out


## The best-scoring living unit of a side (or null).
func top(side: String):
	var best = null
	var bs := -1e9
	for u in b.units:
		if u.side == side and u.hp > 0 and recs.has(u.id) and total(recs[u.id]) > bs:
			bs = total(recs[u.id])
			best = u
	return best


# ------------------------------------------------------------------ board

## Records of a side, best first.
func board(side: String) -> Array:
	var a: Array = recs.values().filter(func(r): return r["side"] == side)
	a.sort_custom(func(x, y): return total(x) > total(y))
	return a


func mvp() -> Dictionary:
	var best := {}
	for r in recs.values():
		if best.is_empty() or total(r) > total(best):
			best = r
	return best


func side_total(side: String) -> float:
	var s := 0.0
	for r in board(side):
		s += total(r)
	return s


## One line for tools/sim: [SCORE] {json}
func summary() -> Dictionary:
	var m := mvp()
	var out := {"mvp": m.get("name", ""), "mvp_side": m.get("side", ""), "mvp_score": int(total(m)) if not m.is_empty() else 0,
		"player": int(side_total("player")), "enemy": int(side_total("enemy")), "top": {}}
	for side in ["player", "enemy"]:
		var rows: Array = []
		for r in board(side).slice(0, 3):
			rows.append("%s %d/%d/%d %d" % [r["name"], r["k"], r["d"], r["a"], int(total(r))])
		out["top"][side] = rows
	return out


## Short Korean text for the end-of-battle panel.
func board_text(n := 4) -> String:
	var lines := PackedStringArray()
	var m := mvp()
	if not m.is_empty():
		lines.append("[b]MVP — %s[/b] (%s, %d점)" % [m["name"], "아군" if m["side"] == "player" else "적군", int(total(m))])
	for side in ["player", "enemy"]:
		lines.append("")
		lines.append("[b]%s[/b]  합계 %d    킬/데스/어시 · 피해 · 목표 · 계책 · 점수" % ["아군" if side == "player" else "적군", int(side_total(side))])
		for r in board(side).slice(0, n):
			lines.append("%s  %d/%d/%d · %d · %d · %d · [b]%d[/b]" % [r["name"], r["k"], r["d"], r["a"], int(r["dealt"]), int(r["obj"]), int(r["tac"]), int(total(r))])
	return "\n".join(lines)
