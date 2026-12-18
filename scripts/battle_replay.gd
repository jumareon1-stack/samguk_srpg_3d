class_name BattleReplay
extends Node
## 행동 로그 재생 (--replay=<log.jsonl>, 창 모드): 로그(scripts/battle_log.gd)의 사건을 그대로 보여 준다 —
## 결정적 재시뮬레이션이 아니라 사건 재생: 기록된 길로 걷고, 공격·피해 숫자·계책·전사·포획·증원·성문을 그린다.
## --replay_speed=N 처음 속도, --shot=<png> 끝 장면을 찍고 닫기 (시험용).
## 키: P 재생/멈춤 · Space 또는 → 한 단계 (멈춤) · +/- 속도 · Home 처음 속도 · F 카메라 따라가기 · Esc 끝내기.

const MAJOR := ["move", "attack", "tactic", "event", "turn_start", "ai_plan", "end", "capture", "fled", "gate"]

var b: Node
var events: Array = []
var i := 0
var paused := false
var step := false
var speed := 1.0
var _hud: Label


## Before the map loads: read the log, point the battle at its map and settings.
static func prepare(battle: Node) -> void:
	var p := String(battle._args["replay"])
	var f := FileAccess.open(p, FileAccess.READ)
	var evs: Array = []
	if f:
		while not f.eof_reached():
			var line := f.get_line().strip_edges()
			if line == "":
				continue
			var o = JSON.parse_string(line)
			if o is Dictionary:
				evs.append(o)
	battle.set_meta("replay_events", evs)
	if not evs.is_empty() and String(evs[0].get("ev", "")) == "header":
		var h: Dictionary = evs[0]
		battle.map_path = "res://data/maps/%s.json" % String(h["map"])
		for k in ["difficulty", "seed", "plan"]:
			if h.has(k):
				battle._args[k] = str(h[k])
		if int(h.get("glv", 0)) > 0:
			battle._args["glv"] = str(int(h["glv"]))
			battle._args["tier"] = str(int(h.get("tier", 1)))
		if String(h.get("roster", "")) != "":
			battle._args["roster"] = String(h["roster"])
	else:
		push_warning("BattleReplay: no header in %s" % p)


## After the scene is built: take over (no player input) and play the events.
static func start(battle: Node) -> BattleReplay:
	var r := BattleReplay.new()
	r.name = "BattleReplay"
	r.b = battle
	r.events = battle.get_meta("replay_events", [])
	battle.add_child(r)
	r.speed = clampf(float(battle._args.get("replay_speed", "1")), 0.25, 16.0)
	r._build_hud()
	r._run.call_deferred()
	return r


func _build_hud() -> void:
	var layer: CanvasLayer = b.get("_ui_layer")
	if layer == null:
		return
	_hud = Label.new()
	_hud.position = Vector2(430, 22)
	_hud.add_theme_font_size_override("font_size", 16)
	_hud.add_theme_color_override("font_color", Color(0.15, 0.1, 0.08))
	_hud.add_theme_color_override("font_outline_color", Color(0.96, 0.92, 0.82))
	_hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(_hud)


func _update_hud() -> void:
	if _hud:
		_hud.text = "리플레이 %d/%d %s · 속도 x%s   [P] 재생/멈춤  [Space/→] 한 단계  [+/-] 속도  [F] 카메라 따라가기  [Esc] 끝" % [
			mini(i, events.size()), events.size(), "(멈춤)" if paused else "", str(speed)]


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.physical_keycode:
		KEY_P, KEY_ENTER:
			paused = not paused
		KEY_SPACE, KEY_RIGHT:
			paused = true
			step = true
		KEY_EQUAL, KEY_KP_ADD, KEY_PLUS:
			speed = minf(speed * 2.0, 16.0)
		KEY_MINUS, KEY_KP_SUBTRACT:
			speed = maxf(speed / 2.0, 0.25)
		KEY_HOME:
			speed = 1.0
		KEY_F:
			follow = not follow
		KEY_ESCAPE:
			Engine.time_scale = 1.0
			get_tree().quit()
		_:
			return
	Engine.time_scale = speed
	_update_hud()
	get_viewport().set_input_as_handled()


func _unit(id) -> BattleUnit:
	if id == null or String(id) == "":
		return null
	return b._unit_by_id(String(id))


static func _v(a) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1])) if a is Array and a.size() >= 2 else Vector2i(-1, -1)


func _place(u: Node, c: Vector2i) -> void:
	if c.x < 0 or u.cell == c:
		return
	u.cell = c
	u.position = b.grid.world_pos(c)
	if u.block:
		u.block.snap()


## Camera follows the action (key F toggles).
var follow := true
func _look(p: Vector3) -> void:
	var pv = b.get("_pivot")
	if follow and pv is Node3D:
		create_tween().tween_property(pv, "position", p * Vector3(1, 0, 1), 0.35).set_trans(Tween.TRANS_SINE)


func _run() -> void:
	b.state = 3                                     # BUSY: no player input during the replay
	Capture.off = true                              # 포획은 로그대로만
	if not events.is_empty():
		for d in events[0].get("units", []):
			var u := _unit(d.get("id"))
			if u:
				u.max_hp = int(d.get("max_hp", u.max_hp))
				u.hp = int(d.get("hp", u.max_hp))
				u._update_bar()
	b._set_msg("리플레이 — %s (%s, 시드 %s)" % [b.grid.map_name, String(events[0].get("difficulty", "")) if not events.is_empty() else "", str(events[0].get("seed", "")) if not events.is_empty() else ""])
	Engine.time_scale = speed
	_update_hud()
	await get_tree().create_timer(1.0).timeout
	while i < events.size():
		var e: Dictionary = events[i]
		var kind := String(e.get("ev", ""))
		if kind in MAJOR:
			while paused and not step:
				await get_tree().process_frame
			step = false
		i += 1
		_update_hud()
		await _play(e)
	Engine.time_scale = 1.0
	paused = true
	_update_hud()
	print("[REPLAY] %d events played" % i)
	if b._args.has("shot"):                         # 시험·미리보기: 끝 장면을 찍고 닫는다
		await get_tree().create_timer(0.8).timeout
		b._save_shot(String(b._args["shot"]))
		get_tree().quit()


func _play(e: Dictionary) -> void:
	var kind := String(e.get("ev", ""))
	match kind:
		"turn_start":
			b.turn = int(e["t"])
			b._phase_player = String(e.get("ph", "player")) == "player"
			if b._phase_player:
				b.shut_gates()
			for u in b.units:
				u.set_acted(false)
			b._refresh_ui()
			b._set_msg("제 %d 턴 — %s의 차례" % [int(e["t"]), "아군" if b._phase_player else "적군"])
			await get_tree().create_timer(0.5).timeout
		"move":
			var u := _unit(e["u"])
			if u == null or u.hp <= 0:
				return
			_place(u, _v(e.get("from")))
			_look(b.grid.world_pos(_v(e.get("to"))))
			var p: Array[Vector2i] = []
			for c in e.get("path", []):
				p.append(_v(c))
			await b.swing_gates(u, p)
			await u.walk(b.grid, p)
		"attack":
			var a := _unit(e["a"])
			var t := _unit(e["d"])
			if a == null or t == null:
				return
			_place(a, _v(e.get("ac")))
			_place(t, _v(e.get("dc")))
			_look((a.position + t.position) * 0.5)
			a.face_cell(b.grid, t.cell)
			t.face_cell(b.grid, a.cell)
			var dmg := int(e.get("dmg", 0))
			t.hp = int(e.get("hp_after", 0)) + dmg            # so the blow leaves exactly the logged HP
			await b._strike(a, t, dmg, 0.6 if bool(e.get("counter", false)) else 1.0, bool(e.get("crit", false)))
			b._set_msg("%s의 %s%s → %s %d 피해" % [a.display_name, "반격" if bool(e.get("counter", false)) else "공격", " (필살)" if bool(e.get("crit", false)) else "", t.display_name, dmg])
			b._refresh_ui()
			await get_tree().create_timer(0.3).timeout
		"hurt":
			if String(e.get("kind", "")) == "attack":
				return                                     # already shown by the attack
			var u := _unit(e["u"])
			if u == null or u.hp <= 0:
				return
			u.hp = int(e.get("hp", 0)) + int(e.get("amt", 0))
			u.take_damage(int(e.get("amt", 0)))
		"hp":
			var u := _unit(e["u"])
			if u and u.hp > 0:
				u.hp = int(e.get("hp", 0)) + int(e.get("amt", 0))
				u.take_damage(int(e.get("amt", 0)))
		"levelup":
			var u := _unit(e["u"])
			if u and u.hp > 0:
				u.max_hp = int(e.get("max_hp", u.max_hp))
				u.hp = int(e.get("hp", u.hp))
				u._update_bar()
				u.shout("승급!", Color(1.0, 0.85, 0.3))
		"heal":
			var u := _unit(e["u"])
			if u and u.hp > 0:
				u.max_hp = maxi(u.max_hp, int(e.get("hp", u.hp)))
				u.hp = int(e.get("hp", u.hp))
				u._update_bar()
				u.shout("+%d" % int(e.get("amt", 0)), Color(0.4, 0.9, 0.4))
		"death":
			var u := _unit(e["u"])
			if u and u.hp > 0:
				u.take_damage(u.hp)
		"capture", "fled":
			var u := _unit(e["u"])
			if u and u.visible:
				Morale.remove(b, u, "포획!" if kind == "capture" else "패주", Color(1.0, 0.85, 0.3) if kind == "capture" else Color(0.8, 0.7, 0.55))
				b._set_msg("%s %s" % [u.display_name, "포획" if kind == "capture" else "전장 이탈"])
				await get_tree().create_timer(0.6).timeout
		"rout", "rally":
			var u := _unit(e["u"])
			if u and u.hp > 0:
				u.shout("와해!" if kind == "rout" else "재집결", Color(0.85, 0.75, 0.6) if kind == "rout" else Color(0.95, 0.85, 0.4))
		"tactic":
			var u := _unit(e.get("by"))
			var id := String(e.get("id", ""))
			var at := _v(e.get("at"))
			var nm := String(b.TACTIC_NAME.get(id, id))
			if u:
				u.face_cell(b.grid, at)
				u.play("attack")
				await b._cut_in(u, nm, b.TACTIC_COL.get(id, Color(1, 0.8, 0.5)))
				if b.grid.in_bounds(at):
					await Fx.stratagem(b, u.position + Vector3(0, 0.7, 0), b.grid.world_pos(at))
			b._set_msg("%s — %s" % [u.display_name if u else "", nm])
		"tactic_end":
			var tot := 0
			for x in e.get("targets", []):
				tot += int(x.get("dmg", 0))
			if tot > 0:
				b._set_msg("%s: %d부대 %d 피해" % [String(b.TACTIC_NAME.get(String(e["id"]), e["id"])), e.get("targets", []).size(), tot])
		"spawn":
			var ids: Array = []
			for d in e.get("units", []):
				if _unit(d.get("id")) == null:
					ids.append(String(d["id"]))
			if not ids.is_empty():
				await b._run_event({"spawn": ids, "message": "증원 등장"})
		"event":
			var ids: Array = []
			for id in e.get("spawn", []):
				if _unit(id) == null:
					ids.append(String(id))
			var ev := {"spawn": ids, "message": String(e.get("message", ""))}
			if e.get("reveal") is Array:
				ev["reveal"] = e["reveal"]
			await b._run_event(ev)
		"gate":
			var c := _v(e.get("cell"))
			if b.grid.gates.has(c):
				var gd: Dictionary = b.grid.gates[c]
				gd["hp"] = int(e.get("hp", 0))
				if bool(e.get("broken", false)) or int(gd["hp"]) <= 0:
					b._break_gate(c)
				else:
					b._update_gate_label(c)
			b._set_msg("%s %s" % [String(e.get("gate", "성문")), "돌파!" if bool(e.get("broken", false)) else "%d 피해" % int(e.get("dmg", 0))])
		"ai_plan":
			if String(e.get("line", "")) != "":
				b._set_msg(String(e["line"]))
				await get_tree().create_timer(0.6).timeout
		"ai_note":
			b._set_msg(String(e.get("text", "")))
		"end":
			b._refresh_ui()
			b._set_msg("[%s] %s — 턴 %d" % ["승리" if String(e.get("result", "")) == "win" else "패배", String(e.get("text", "")), int(e.get("turn", 0))])
