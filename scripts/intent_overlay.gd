class_name IntentOverlay
extends Node3D
## 적 의도 미리보기: I 키 / [적 의도] 버튼으로 켜고 끈다. 켜 두면 아군 차례마다(아군이 움직이면 다시) 적 부대마다
## 갈 곳까지 가는 먹선 화살표, 노리는 아군 발밑에 붉은 표식.
## 의도는 EnemyAI.intents() → [{unit_id, target_unit_id, dest_cell, action, tactic_id?}] 이 있으면 그것을,
## 없으면 가까운 아군을 노린다고 어림한 fallback_intents() 를 쓴다 (EnemyAI 가 생기면 저절로 넘어간다).

const INK := Color(0.1, 0.07, 0.05, 0.85)
const RED := Color(0.85, 0.1, 0.05, 0.9)
const TAC := Color(0.55, 0.15, 0.6, 0.9)

var b: Node
var on := false
var intents: Array = []
var source := ""                    # "ai" | "guess"
var _mesh: MeshInstance3D
var _marks: Node3D
var _key := ""
var _tick := 0.0


func setup(battle: Node) -> void:
	b = battle
	_mesh = MeshInstance3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 5
	_mesh.material_override = m
	_mesh.mesh = ImmediateMesh.new()
	add_child(_mesh)
	_marks = Node3D.new()
	add_child(_marks)


func toggle() -> void:
	on = not on
	_key = ""
	if on:
		refresh()
	else:
		_clear()
	if b.has_method("_set_msg"):
		b._set_msg("적 의도: %s" % ("켬 — 먹선은 적이 갈 곳, 붉은 표식은 노리는 아군%s" % ("" if source == "ai" else " (어림)") if on else "끔"))


func _process(delta: float) -> void:
	if not on or b == null:
		return
	_tick += delta
	if _tick < 0.3:
		return
	_tick = 0.0
	var player_turn: bool = b.get("_phase_player") and b.state in [BattleExt.ST_SELECT, BattleExt.ST_MOVE, BattleExt.ST_ACTION]
	if not player_turn:
		if _key != "hidden":
			_clear()
			_key = "hidden"
		return
	var k := str(b.turn)
	for u in b.units:
		if u.hp > 0:
			k += "|%s%d,%d" % [u.id, u.cell.x, u.cell.y]
	if k != _key:
		_key = k
		refresh()


## The planned moves: EnemyAI.intents() when the army AI offers it, else a nearest-player guess.
static func get_intents(battle: Node) -> Dictionary:
	var ai = battle.get("_ai")
	if ai == null and battle.get("grid") != null and _script_has(EnemyAI, "intents"):
		ai = EnemyAI.new(battle)
		battle.set("_ai", ai)
	if ai != null and ai.has_method("intents"):
		var got = ai.intents()
		if got is Array:
			return {"src": "ai", "list": got}
	return {"src": "guess", "list": fallback_intents(battle)}


static func _script_has(s: Script, m: String) -> bool:
	for x in s.get_script_method_list():
		if String(x.get("name", "")) == m:
			return true
	return false


## Each enemy: the player it can best reach (nearest, weakest on a tie) and the stop it would strike from;
## a far-off holder (hold/두목) stays. Routed units run (action "flee").
static func fallback_intents(battle: Node) -> Array:
	var out: Array = []
	var players: Array = battle.units.filter(func(x): return x.hp > 0 and x.side == "player")
	if players.is_empty():
		return out
	for e in battle.units:
		if e.hp <= 0 or e.side != "enemy":
			continue
		if Morale.is_routed(e):
			out.append({"unit_id": e.id, "target_unit_id": "", "dest_cell": e.cell, "action": "flee"})
			continue
		var near = players[0]
		for p in players:
			if BattleGrid.manhattan(p.cell, e.cell) < BattleGrid.manhattan(near.cell, e.cell):
				near = p
		if e.hold and BattleGrid.manhattan(near.cell, e.cell) > 4:
			out.append({"unit_id": e.id, "target_unit_id": "", "dest_cell": e.cell, "action": "hold"})
			continue
		var reach: Dictionary = battle.grid.reachable(e.cell, battle._move_of(e), battle.land.walls(battle._cells_of("player")), battle._cost_fn(e))
		var stops := BattleGrid.destinations(reach, e.cell, battle._all_cells())
		if not stops.has(e.cell):
			stops.append(e.cell)
		var best: Vector2i = e.cell
		var best_t = null
		var best_s := 1 << 30
		for s in stops:
			var r: int = battle._range_of(e, s)
			for p in players:
				var dd := BattleGrid.manhattan(s, p.cell)
				var gap := maxi(dd - r, 0)
				var sc: int = gap * 100 + (0 if gap == 0 and TroopRules.can_attack(e, dd) else 50) + p.hp / 10 + int(reach.get(s, {"cost": 0})["cost"])
				if sc < best_s:
					best_s = sc
					best = s
					best_t = p
		var hit: bool = best_t != null and BattleGrid.manhattan(best, best_t.cell) <= battle._range_of(e, best) \
			and TroopRules.can_attack(e, BattleGrid.manhattan(best, best_t.cell))
		out.append({"unit_id": e.id, "target_unit_id": best_t.id if hit else "", "dest_cell": best, "action": "attack" if hit else "move"})
	return out


func refresh() -> void:
	var r := get_intents(b)
	source = String(r["src"])
	intents = r["list"]
	_draw()


func _clear() -> void:
	(_mesh.mesh as ImmediateMesh).clear_surfaces()
	for c in _marks.get_children():
		c.queue_free()


func _draw() -> void:
	_clear()
	var im := _mesh.mesh as ImmediateMesh
	var targeted := {}
	var any := false
	for it in intents:
		var u = b._unit_by_id(String(it.get("unit_id", "")))
		if u == null or u.hp <= 0:
			continue
		var dc = it.get("dest_cell", u.cell)
		var dest: Vector2i = Vector2i(int(dc[0]), int(dc[1])) if dc is Array else dc
		var tid := String(it.get("target_unit_id", ""))
		if tid != "":
			targeted[tid] = int(targeted.get(tid, 0)) + 1
		var col := TAC if it.has("tactic_id") and String(it.get("tactic_id", "")) != "" else INK
		if dest != u.cell:
			if not any:
				im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				any = true
			_arrow(im, b.grid.world_pos(u.cell), b.grid.world_pos(dest), col)
		if tid != "":
			var t = b._unit_by_id(tid)
			if t and t.hp > 0 and BattleGrid.manhattan(dest, t.cell) > 0:
				if not any:
					im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
					any = true
				_arrow(im, b.grid.world_pos(dest), b.grid.world_pos(t.cell), Color(RED, 0.75), 0.06)
	if any:
		im.surface_end()
	for tid in targeted:
		var t = b._unit_by_id(String(tid))
		if t == null or t.hp <= 0:
			continue
		var ring := FxSkill.ground_quad(_marks, "ring_brush", t.position + Vector3(0, 0.08, 0), 1.25 + 0.12 * mini(int(targeted[tid]), 4), RED, false)
		ring.name = "intent_mark"
		var l := Label3D.new()
		l.text = "×%d" % int(targeted[tid]) if int(targeted[tid]) > 1 else "!"
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0005
		l.font_size = 44
		l.outline_size = 10
		l.modulate = RED
		l.position = t.position + Vector3(0.45, 0.35, 0)
		_marks.add_child(l)


## A flat brush arrow (ribbon + head) hovering over the ground from p to q.
static func _arrow(im: ImmediateMesh, p: Vector3, q: Vector3, col: Color, w := 0.09) -> void:
	var y := Vector3(0, 0.3, 0)
	p += y
	q += y
	var d := q - p
	d.y = 0.0
	if d.length() < 0.05:
		return
	var dir := d.normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var head := minf(0.35, d.length() * 0.4)
	var e := q - dir * head
	var tail := Color(col, col.a * 0.55)
	for v in [[p + side * w * 0.5, tail], [p - side * w * 0.5, tail], [e - side * w, col],
			[p + side * w * 0.5, tail], [e - side * w, col], [e + side * w, col],
			[e + side * w * 3.0, col], [e - side * w * 3.0, col], [q, col]]:
		im.surface_set_color(v[1])
		im.surface_add_vertex(v[0])
