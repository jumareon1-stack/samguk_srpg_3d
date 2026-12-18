class_name BattleUnit
extends Node3D
## One unit on the battle map: data, model, animations, nameplate and HP bar.

signal died(unit: BattleUnit)
signal hurt(unit: BattleUnit, amount: int)    # 전투 점수 (BattleScore): 실제로 깎인 HP

const STEP_TIME := 0.32          # seconds per tile while walking
const LOOP_CLIPS := ["idle", "walk"]

var id := ""
var display_name := ""
var side := "player"             # "player" or "enemy"
var move := 3
var max_hp := 50
var hp := 50
var atk := 10
var cell := Vector2i.ZERO
var acted := false
var is_boss := false
var hold := false               # stays put until a player unit comes within 4 tiles

var _anim: AnimationPlayer
var _plate: Label3D
## damage multiplier against gates (siege specialists)
var siege := 1.0
## attack reach in tiles (archers 2); +1 standing on an archer tower
var attack_range := 1
## 화공: can set fire to an adjacent ship once the wind is up
var fire_attack := false
var _ring: MeshInstance3D
## the troops this general leads (packed block following behind)
var block: TroopBlock
var troop := "spear"
var general := true
## 전술: "fire" 화계, "water" 수계, "rock" 낙석 (책사 gets all three unless the data says otherwise)
var tactics: Array = []
var _model: Node3D


func setup(data: Dictionary, model: Node3D, outline: Material) -> void:
	id = String(data["id"])
	display_name = String(data["name"])
	if data.has("withdraw"):
		set_meta("withdraw", data["withdraw"])   # 퇴각·일기토 규칙 (scripts/withdraw.gd)
	side = String(data["side"])
	move = int(data.get("move", 4))       # 없으면 TroopRules.apply_unit 이 장수·병종으로 채운다
	max_hp = int(data.get("hp", 100))
	hp = max_hp
	atk = int(data.get("atk", 10))
	siege = float(data.get("siege", 1.0))
	attack_range = int(data.get("range", 1))
	fire_attack = bool(data.get("fire", false))
	cell = Vector2i(int(data["tile"][0]), int(data["tile"][1]))
	is_boss = data.get("boss", false) or display_name.contains("두목")
	hold = data.get("hold", false) or is_boss
	rotation.y = float(data.get("yaw", 0.0))
	add_child(model)
	Toon.apply(model, outline)
	_model = model
	troop = TroopBlock.troop_for(data)
	general = TroopBlock.is_general(data)
	if general and HeroInk.enabled:
		HeroInk.apply(model)              # 시험: 장수 수묵 재질 (--hero_style=ink)
	tactics = data.get("tactics", TacticDB.ids() if troop == "strategist" else [])
	if not bool(data.get("no_troops", false)):
		block = TroopBlock.new()
		add_child(block)
		var col = data.get("color", null)
		var team: Color = TroopBlock.ARMY.get(side, TroopBlock.ARMY["player"])
		# a general's own colour only tints the army colour, so 아군/적군 always read at a glance
		block.setup(self, troop, general, team.lerp(Color(col[0], col[1], col[2]), 0.3) if col is Array else team, int(data.get("level", 1)))
		if general:
			model.position.z = 0.2             # the general rides at the head of the squad
			if not model.has_meta("leader"):
				model.scale = Vector3.ONE * 0.8
		else:
			model.visible = false              # a plain troop unit: only its soldiers show
	_anim = _find_anim(model)
	if _anim:
		for clip in LOOP_CLIPS:
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_anim.animation_finished.connect(_on_anim_finished)
	_build_overhead()
	play("idle")


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null


func _build_overhead() -> void:
	var top := 1.45 if move >= 5 else 1.15
	_plate = Label3D.new()
	_plate.text = display_name
	_plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_plate.no_depth_test = true
	_plate.font_size = 26
	_plate.fixed_size = true
	_plate.pixel_size = 0.0004
	_plate.outline_size = 10
	_plate.modulate = Color(0.65, 0.82, 1.0) if side == "player" else Color(1.0, 0.62, 0.5)
	# army ring on the ground: blue brush circle under 아군, red under 적군
	var team_col: Color = TroopBlock.ARMY.get(side, TroopBlock.ARMY["player"])
	var ring := FxSkill.ground_quad(self, "ring_brush", Vector3.ZERO, 1.05, Color(team_col.lightened(0.15), 0.85), false)
	ring.name = "army_ring"
	ring.position.y = 0.05
	ring.rotation.y = randf() * TAU
	var disc := FxSkill.ground_quad(self, "glow", Vector3.ZERO, 1.0, Color(team_col, 0.35), false)
	disc.position.y = 0.04
	_plate.position = Vector3(0, top + 0.1, 0)
	add_child(_plate)
	_build_face(top + 0.1, team_col)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.46
	_ring.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.82, 0.25)
	_ring.material_override = m
	_ring.position.y = 0.03
	_ring.scale = Vector3(1, 0.15, 1)
	_ring.visible = false
	add_child(_ring)
	_update_bar()


## Round portrait of the general above the name plate, in a brush ring of the army colour,
## so who is who reads without the name.  Constant size on screen like the plate.
func _build_face(y: float, team_col: Color) -> void:
	var ft := Portraits.face_for(display_name)
	if ft == null:
		return
	var ps := 0.00032                       # ~60 px on a 900 px tall screen
	var lift := 84.0                        # icon centre above the plate, in icon texels
	var face := Sprite3D.new()
	face.name = "face_icon"
	face.texture = ft
	face.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	face.fixed_size = true
	face.no_depth_test = true
	face.pixel_size = ps
	face.offset = Vector2(0, lift)
	face.render_priority = 3
	face.position = Vector3(0, y, 0)
	add_child(face)
	var rt := FxSkill.tex("ring_brush")
	var ring := Sprite3D.new()
	ring.name = "face_ring"
	ring.texture = rt
	ring.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ring.fixed_size = true
	ring.no_depth_test = true
	ring.pixel_size = ps * ft.get_width() * 1.3 / rt.get_width()
	ring.offset = Vector2(0, lift * ps / ring.pixel_size)
	ring.modulate = team_col.lightened(0.1)
	ring.render_priority = 4
	ring.position = face.position
	add_child(ring)
	var disc := Sprite3D.new()
	disc.texture = FxSkill.tex("glow")
	disc.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	disc.fixed_size = true
	disc.no_depth_test = true
	disc.pixel_size = ps * ft.get_width() * 1.55 / disc.texture.get_width()
	disc.offset = Vector2(0, lift * ps / disc.pixel_size)
	disc.modulate = Color(team_col, 0.8)
	disc.render_priority = 2
	disc.position = face.position
	add_child(disc)


func _update_bar() -> void:
	if _plate == null:                             # 장면 없는 시험 전투
		return
	var lv := int(get_meta("level", 1))           # 병종 단계: ★★ / ★★★ after the name
	var who := display_name + "  " if general or is_boss else ""      # 병졸 부대는 병력만 (이름은 카드에) — 성 안에서 겹치지 않게
	_plate.text = "%s%d%s%s" % [who, hp, (" " + "★".repeat(lv)) if lv >= 2 else "", Status.plate_text(self)]


func set_selected(on: bool) -> void:
	_ring.visible = on


func set_acted(on: bool) -> void:
	acted = on
	_plate.modulate.a = 0.45 if on else 1.0


func play(clip: String) -> void:
	if _anim and _anim.has_animation(clip):
		_anim.play(clip, 0.15)


func _on_anim_finished(clip: StringName) -> void:
	if clip != &"idle" and clip != &"walk" and hp > 0:
		play("idle")


func face_cell(grid: BattleGrid, target: Vector2i) -> void:
	var d := grid.world_pos(target) - grid.world_pos(cell)
	if d.length_squared() > 0.0001:
		rotation.y = atan2(d.x, d.z)


## Walk along `path` (start excluded). Awaitable.
func walk(grid: BattleGrid, path: Array[Vector2i]) -> void:
	if path.is_empty():
		return
	BattleLog.on_walk(self, path)                        # 행동 로그 (--log): 모든 이동
	var steps := 0
	for c in path:
		if c != cell:
			steps += 1
	set_meta("moved", int(get_meta("moved", 0)) + steps)    # 돌격·방패진 판정
	play("walk")
	var step := STEP_TIME * (0.8 if TroopBlock.base_kind(troop) == "cavalry" else 1.0)
	for c in path:
		face_cell(grid, c)
		Sfx.play("hoof" if TroopBlock.base_kind(troop) == "cavalry" else "step")
		var back := (grid.world_pos(cell) - grid.world_pos(c)).normalized()
		Fx.dust(get_parent(), position + back * 0.35, back, 5 if TroopBlock.base_kind(troop) != "cavalry" else 9)
		var tw := create_tween()
		tw.tween_property(self, "position", grid.world_pos(c), step)
		await tw.finished
		cell = c
	play("idle")


func attack_anim() -> void:
	Sfx.play("swing", 0.0, 1.0, 0.25)
	play("attack")
	await get_tree().create_timer(0.5).timeout   # roughly the impact frame


## 찌르기: a quick jab toward `to` — the general lunges and leans in, the troops jab with him and a
## gust streaks past. Returns at the moment of the hit; call recover() afterwards.
func charge(to: Vector3, power := 1.0) -> void:
	Sfx.play("swing")
	var dir := (to - position)
	dir.y = 0.0
	dir = dir.normalized()
	play("attack")
	if block:
		block.thrust()
	var reach := (0.34 if TroopBlock.base_kind(troop) == "cavalry" else 0.24) * power
	var tw := create_tween()
	tw.tween_property(self, "position", position + dir * reach, 0.11).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	if _model:
		tw.parallel().tween_property(_model, "rotation:x", 0.22, 0.11)
	await tw.finished


func recover(home: Vector3) -> void:
	var tw := create_tween()
	tw.tween_property(self, "position", home, 0.26).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	if _model:
		tw.parallel().tween_property(_model, "rotation:x", 0.0, 0.26)
	await tw.finished


## Struck: shoved back along `dir` and settle again; the block behind is shaken too.
func knockback(dir: Vector3, amount := 0.2) -> void:
	var home := position
	dir.y = 0.0
	var tw := create_tween()
	tw.tween_property(self, "position", home + dir.normalized() * amount, 0.07).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position", home, 0.28).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	if block:
		block.scatter(dir, amount / 0.22)
	if _model and _model.visible:
		var tw2 := create_tween()
		tw2.tween_property(_model, "rotation:x", -0.2, 0.07)
		tw2.tween_property(_model, "rotation:x", 0.0, 0.3)


func take_damage(amount: int) -> void:
	amount = TroopRules.filter_damage(self, amount)   # 스킬 무효·버팀 (특성)
	var real := mini(amount, hp)
	hp = max(hp - amount, 0)
	if real > 0:
		hurt.emit(self, real)
	elif hp > 0:
		Sfx.play("miss")
	_update_bar()
	_popup(str(amount))
	if block:
		block.set_strength(float(hp) / max_hp)
	if hp <= 0:
		play("hit")
		Sfx.play("fall", 0.0, 1.0, 0.45)
		var tw := create_tween()
		tw.tween_interval(0.5)
		tw.tween_property(self, "scale", Vector3(1, 0.02, 1), 0.35)
		tw.tween_callback(func(): visible = false)
		died.emit(self)
	else:
		play("hit")


## A big brush-coloured shout over the unit (필살!, etc.).
func shout(text: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 80
	l.fixed_size = true
	l.pixel_size = 0.0005
	l.outline_size = 18
	l.outline_modulate = Color(0.08, 0.04, 0.03)
	l.modulate = col
	l.position = Vector3(-0.3, 1.4, 0)
	add_child(l)
	l.scale = Vector3.ONE * 2.6
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


func _popup(text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64
	l.fixed_size = true
	l.pixel_size = 0.0005
	l.outline_size = 14
	l.modulate = Color(1, 0.95, 0.6)
	l.position = Vector3(0, 1.1, 0)
	add_child(l)
	l.scale = Vector3.ONE * 1.8
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", 1.8, 0.7)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.tween_callback(l.queue_free)
