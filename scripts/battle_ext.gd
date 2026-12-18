class_name BattleExt
extends Node
## battle.gd 의 작은 갈고리(hook)들이 부르는 곳: 난이도(Difficulty)·사기와 와해(Morale)·포획(Capture)·
## 전투 예측(ForecastPanel)·적 의도(IntentOverlay)·한 턴 무르기 버튼. battle.gd 는 한 줄씩만 부르고 논리는 여기와
## 각 파일에 둔다. 정적 함수는 장면 없는 시험용 전투(tests/*)에서도 안전하다.

const ST_SELECT := 0       # battle.gd enum State 와 같은 순서
const ST_MOVE := 1
const ST_ACTION := 2
const ST_BUSY := 3

var b: Node
var forecast: ForecastPanel
var intents: IntentOverlay
var _undo_btn: Button
var _intent_btn: Button
var skill_bar: SkillBar


## --difficulty=easy|normal|hard (or 입문/보통/명장) for a standalone battle / sim; also the battle's meta
## "ai_level" (0/1/2) and "difficulty" the enemy AI can read.
static func config(battle: Node) -> void:
	if battle.has_meta("ext_configured"):
		return
	battle.set_meta("ext_configured", true)
	var args = battle.get("_args")
	if args is Dictionary and args.has("difficulty"):         # 없으면 캠페인 설정(Campaign.difficulty)·보통
		Difficulty.override = Difficulty.normalize(String(args["difficulty"]))
	if args is Dictionary:                                    # 비교 시뮬레이션: --morale=off / --capture=off
		Morale.off = String(args.get("morale", "")) == "off"
		Capture.off = String(args.get("capture", "")) == "off"
	battle.set_meta("difficulty", Difficulty.current())
	battle.set_meta("ai_level", Difficulty.ai_level())
	# 성장·특성·스킬·장비 (docs/성장_특성_스킬_장비.md): 오라·피해 거르기의 전투, 시뮬 편성(--loadout --skills --ablate)
	TroopRules.battle = battle
	TroopRules.aura_src = []
	SkillFX.stats = {}
	Loadout.configure(args if args is Dictionary else {})
	SkillAI.off = args is Dictionary and String(args.get("skill_ai", "")) == "off"


## After TroopRules.apply_unit: difficulty scaling (enemy HP/ATK) and starting morale.
static func unit_built(battle: Node, u: Node) -> void:
	config(battle)
	Difficulty.apply_unit(u)
	Morale.init_unit(u)


static func hurt(battle: Node, u: Node, amount: int) -> void:
	var src = battle.get("dmg_src")
	Morale.on_hurt(battle, u, amount, src if src is Dictionary else {})


static func died(battle: Node, u: Node) -> void:
	var src = battle.get("dmg_src")
	var by = src.get("by") if src is Dictionary else null
	Morale.on_death(battle, u, by)
	Status.on_kill(battle, by, u)                              # 격파 절차: 공포·사기·자기 강화
	# 적을 쓰러뜨리면 회복하는 특성 (일신시담 kill_heal)
	if by != null and is_instance_valid(by) and by.hp > 0 and by.side != u.side:
		var kh := TroopRules.sum_mod(by, "kill_heal", {}, "add")
		if kh > 0.0 and by.hp < by.max_hp:
			var amt := maxi(1, int(by.max_hp * kh))
			by.hp = mini(by.max_hp, by.hp + amt)
			by._update_bar()
			if by.has_method("shout"):
				by.shout("+%d 기세" % amt, Color(0.95, 0.85, 0.45))


## Start of the enemy phase (before any enemy acts).
static func enemy_phase(battle: Node) -> void:
	Morale.round_start(battle, "enemy")
	Status.phase_start(battle, "enemy")                       # 중독·화상, 오라(공포·회복), 아군 상태 줄기


## Start of the player phase: morale tick; on 명장 routed player units run and lose this turn.
static func player_phase(battle: Node) -> void:
	Morale.round_start(battle, "player")
	for u in battle.units.duplicate():
		if u.side == "player" and Morale.is_routed(u):
			await Morale.flee(battle, u)
			u.set_acted(true)
			Morale.msg(battle, "%s 와해 — 이번 차례 통제 불능" % u.display_name)
	Status.phase_start(battle, "player")
	for u in battle.units.duplicate():                          # 기절·혼란·도발: 이번 차례는 상태가 대신 움직인다
		if u.side == "player" and u.hp > 0 and not u.acted and (Status.has(u, "stun") or Status.has(u, "confuse") or Status.has(u, "taunt")):
			if await Status.status_act(battle, u) or Status.has(u, "stun") or Status.has(u, "confuse"):
				u.set_acted(true)
				Morale.msg(battle, "%s — %s" % [u.display_name, Status.plate_text(u).strip_edges()])


## Battle end: capture / rout lines appended to the end message; [CAPTURE] line for sims; the campaign
## keeps the captured for its rewards (only when won).
static func game_over(battle: Node, t: String, won: bool) -> String:
	var lines := Capture.end_lines(battle)
	var cap: Array = battle.get_meta("ext_captured", [])
	var args = battle.get("_args")
	if args is Dictionary and args.has("autoplay"):
		print_loadout(battle)
		print("[CAPTURE] %d %s" % [cap.size(), " ".join(cap.map(func(x): return "%s(%s)" % [x["name"], x["gid"]]))])
		print("[MORALE] 와해 %d, 패주(이탈) %d, 난이도 %s" % [int(battle.get_meta("ext_routs", 0)), (battle.get_meta("ext_fled", []) as Array).size(), Difficulty.label()])
	if battle.is_inside_tree():
		var cpn = battle.get_node_or_null("/root/Campaign")
		if cpn and cpn.get("active") and cpn.get("pending_captures") != null:
			cpn.pending_captures = cap.duplicate(true) if won else []
	if not lines.is_empty():
		t += "  ·  " + "  ·  ".join(lines)
	return t


# ---------------------------------------------------------------- 특성·스킬 절차 (scripts/status.gd, skill_fx.gd)

static func can_counter(battle: Node, a: Node, t: Node, base: bool) -> bool:
	return Status.can_counter(battle, a, t, base)


static func pre_hit(battle: Node, a: Node, t: Node, dmg: int) -> int:
	return Status.pre_hit(battle, a, t, dmg)


static func on_hit(battle: Node, a: Node, t: Node, dmg: int, counter := false) -> void:
	await Status.on_hit(battle, a, t, dmg, counter)
	await Withdraw.check(battle, a, t)                 # 퇴각·일기토 (맵 유닛 "withdraw", scripts/withdraw.gd)


## Enemy / AI turn: stun, confusion, taunt play the unit instead (true = turn used).
static func status_act(battle: Node, u: Node) -> bool:
	return await Status.status_act(battle, u)


## Card lines: equipment, skills (cooldown), statuses, immunities.
static func card_lines(battle: Node, u: Node) -> Array[String]:
	var out: Array[String] = []
	var eq: Array = u.get_meta("items", [])
	if not eq.is_empty():
		var il: Array[String] = []
		for i in eq:
			var nm := String(TroopRules.items.get(String(i), {}).get("name", i))
			if not TroopRules.item_fits(String(i), String(u.get_meta("cls", ""))):
				nm += "[color=#888](부적합)[/color]"
			il.append(nm)
		out.append("[b]장비[/b] " + ", ".join(il))
	var sk: Array = u.get_meta("skills", [])
	if not sk.is_empty():
		var sl: Array[String] = []
		var turn := int(battle.get("turn")) if battle.get("turn") != null else 1
		for s in sk:
			var nm := SkillDB.name_of(String(s))
			if SkillDB.is_passive(String(s)):
				nm = "[color=#4a6a4a]%s[/color]" % nm
			elif SkillDB.tactic_of(String(s)) == "":
				var r := SkillDB.ready_in(u, String(s), turn)
				var left := SkillDB.uses_left(u, String(s))
				if left == 0:
					nm += "[color=#888](다 씀)[/color]"
				elif r > 0:
					nm += "[color=#888](%d)[/color]" % r
			sl.append(nm)
		out.append("[b]스킬[/b] " + ", ".join(sl))
	var uq := ""
	for t in TroopRules.unit_traits(u):
		if String(TroopRules.traits.get(t, {}).get("kind", "")) == "unique":
			uq = String(TroopRules.traits[t].get("name", t))
	if uq != "":
		out.append("[b]고유[/b] [color=#9e3324]%s[/color]%s" % [uq, " [color=#a06000](각성)[/color]" if int(u.get_meta("glv", 1)) >= int(RulesData.num("growth", "unique_awaken", 15)) else ""])
	var imm: Array[String] = []
	if TroopRules.has_flag(u, "ranged_immune", {"defending": true}):
		imm.append("원거리 무효")
	if TroopRules.has_flag(u, "skill_immune", {"defending": true}):
		imm.append("스킬·계책 무효")
	if not imm.is_empty():
		out.append("[b]면역[/b] [color=#1a5a8a]%s[/color]" % " · ".join(imm))
	var st := Status.card_text(u)
	if st != "":
		out.append("[b]상태 이상[/b] " + st)
	return out


## Forecast extras: the target's immunities / evade / statuses that change this attack (shown under the numbers).
static func forecast_notes(b: Node, a: Node, t: Node, from: Vector2i) -> Array[String]:
	var out: Array[String] = []
	if t == null or a == null:
		return out
	var dist := absi(from.x - t.cell.x) + absi(from.y - t.cell.y)
	var ctx := {"defending": true, "adj_allies": TroopRules._adj_allies(t, b.units)}
	var src := ""
	for x in TroopRules.mods(t, "ranged_immune", ctx):
		src = String(TroopRules.traits.get(String(x["src"]), {}).get("name", SkillDB.name_of(String(x["src"]))))
	if src != "" and String(a.get_meta("cls", "")) in TroopRules.RANGED and dist > 1:
		out.append("[color=#1a5a8a][b]면역[/b] 원거리 무효 (%s)[/color]" % src)
	if TroopRules.has_flag(t, "skill_immune", ctx):
		out.append("[color=#1a5a8a]스킬·계책 무효[/color]")
	var ev := TroopRules.sum_mod(t, "evade", ctx, "chance")
	if ev > 0.0:
		out.append("[color=#1a5a8a]회피 %d%%[/color]" % int(round(minf(0.6, ev) * 100)))
	var st := Status.card_text(t)
	if st != "":
		out.append("상태: " + st)
	return out


## [LOADOUT] lines for the sim logs (tools/sim/analyze.py): every unit's level, unique, traits with grades,
## equipment, skills, final HP and score; [SKILLS] / [PROCS] usage tallies.
static func print_loadout(battle: Node) -> void:
	var sc = battle._score() if battle.has_method("_score") else null
	var rows: Array = []
	for u in battle.units:
		var r: Dictionary = sc.recs.get(u.id, {}) if sc != null and sc.get("recs") is Dictionary else {}
		var gid := String(u.get_meta("gid", ""))
		var ts := Growth.trait_state(gid, int(u.get_meta("glv", 1))) if gid != "" else {}
		rows.append({"id": u.id, "name": u.display_name, "side": u.side, "gid": gid, "glv": int(u.get_meta("glv", 1)),
			"unique": String(ts.get("unique", "")), "traits": ts.get("generic", {}), "items": u.get_meta("items", []), "skills": u.get_meta("skills", []),
			"hp": u.hp, "max_hp": u.max_hp, "atk": u.atk, "dealt": int(r.get("dealt", 0)), "kills": int(r.get("k", 0)),
			"score": int(sc.total(r)) if sc != null and not r.is_empty() else 0})
	print("[LOADOUT] ", JSON.stringify(rows))
	print("[SKILLS] ", JSON.stringify(SkillFX.stats))
	print("[PROCS] ", JSON.stringify(Status.stats))


# ---------------------------------------------------------------- the scene part (UI)

static func attach(battle: Node) -> BattleExt:
	config(battle)
	var e := BattleExt.new()
	e.name = "BattleExt"
	battle.add_child(e)
	e._build(battle)
	return e


func _build(battle: Node) -> void:
	b = battle
	var layer: CanvasLayer = b.get("_ui_layer")
	forecast = ForecastPanel.new()
	if layer:
		layer.add_child(forecast)
	intents = IntentOverlay.new()
	intents.name = "IntentOverlay"
	b.add_child(intents)
	intents.setup(b)
	if layer:
		var hud: BattleHud = b.get("hud")
		_undo_btn = BattleHud.button("무르기 (Z)", func(): if b.has_method("_undo_move"): b._undo_move())
		_undo_btn.visible = false
		hud.cmd.add_child(_undo_btn)
		hud.cmd.move_child(_undo_btn, hud.back_b.get_index())
		_intent_btn = BattleHud.button("적 의도 (I)", Callable())
		_intent_btn.toggle_mode = true
		_intent_btn.toggled.connect(func(_on): toggle_intents(false))
		hud.tools.add_child(_intent_btn)
		hud.tools.move_child(_intent_btn, 0)
		skill_bar = SkillBar.new()
		skill_bar.setup(b)
		hud.skills_slot.add_child(skill_bar)
	var args = b.get("_args")
	if args is Dictionary and (args.has("intents") or args.has("forecast")):
		_preview(args)


## Preview args (with --shot): --intents (적 의도 켬), --forecast=auto|<공격 장수 이름> (그 장수를 골라 닿는
## 첫 적에 예측 창을 띄운다; 닿는 적이 없으면 가장 가까운 적 곁으로 옮겨 놓고 띄운다).
func _preview(args: Dictionary) -> void:
	await get_tree().create_timer(0.8).timeout
	if args.has("intents"):
		toggle_intents()
	if args.has("forecast"):
		var who := String(args["forecast"])
		for a in b.units:
			if a.side != "player" or a.hp <= 0 or (who != "auto" and who != "1" and a.display_name != who):
				continue
			b._select(a)
			var tc = null
			for c in b.attack_cells:
				var t = b._unit_at(c)
				if t and t.side == "enemy":
					tc = c
					break
			if tc == null and who != "auto" and who != "1":
				var near = null
				for t in b.units:
					if t.side == "enemy" and t.hp > 0 and (near == null or BattleGrid.manhattan(t.cell, a.cell) < BattleGrid.manhattan(near.cell, a.cell)):
						near = t
				for d in BattleGrid.DIRS:
					var s: Vector2i = near.cell + d
					if b.grid.passable(s) and b._unit_at(s) == null:
						a.cell = s
						a.position = b.grid.world_pos(s)
						if a.block:
							a.block.snap()
						break
				b._select(a)
				tc = near.cell
			if tc != null:
				var t = b._unit_at(tc)
				b.card.show(t)
				hover(tc)
				b._pivot.position = (a.position + t.position) * 0.5 * Vector3(1, 0, 1)
				break


func toggle_intents(from_key := true) -> void:
	intents.toggle()
	if from_key and _intent_btn and _intent_btn.button_pressed != intents.on:
		_intent_btn.set_pressed_no_signal(intents.on)


func hover(c) -> void:
	if forecast:
		forecast.hover(b, c)


static func can_undo(battle: Node) -> bool:
	var u = battle.get("selected")
	return u != null and battle.state == ST_ACTION and u.has_meta("undo_from") \
		and int(u.get_meta("undo_turn", -1)) == int(battle.turn) and int(u.get_meta("undo_used", -1)) != int(battle.turn)


func _process(_d: float) -> void:
	if b == null:
		return
	if _undo_btn:
		_undo_btn.visible = can_undo(b)
	if forecast and forecast.visible and not (b.state in [ST_MOVE, ST_ACTION]):
		forecast.visible = false
