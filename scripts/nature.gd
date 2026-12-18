class_name Nature
extends Node3D
## 자연 환경: 주야(새벽·낮·황혼·밤), 날씨와 그 변화, 자연재해.
## 전투(battle.gd)가 매 라운드 시작에 round_start(turn)를 부른다. 규칙은 맵 json "rules"에서 읽는다:
##   time:           {start: dawn|day|dusk|night, cycle: true, per_phase: 2}   (cycle: N턴마다 다음 때로)
##   weather:        시작 날씨 clear|rain|snow|fog|night|typhoon|sandstorm|heat
##   weather_plan:   [{turn, weather}]                  정해진 턴에 날씨가 바뀜
##   weather_random: {chance, pool: [...]}               매 라운드 chance로 pool 중 하나로 바뀜
##   disasters:      [{type, turn | chance (+ from_turn), ...}]  아래 _disaster 참고
## 효과는 전부 battle의 기존 규칙(_range_of/_move_of/_damage/_burn_chance/_tactic)에 곱하거나 빼는 값으로 들어간다.

const PHASES := ["dawn", "day", "dusk", "night"]
const PHASE_NAME := {"dawn": "새벽", "day": "낮", "dusk": "황혼", "night": "밤"}
const WEATHER_NAME := {"clear": "맑음", "rain": "비", "snow": "눈", "fog": "안개", "night": "야간",
	"typhoon": "태풍", "sandstorm": "황사", "heat": "폭염"}
const WEATHER_NEWS := {"clear": "하늘이 갠다", "rain": "비가 내리기 시작한다", "snow": "눈이 내린다",
	"fog": "짙은 안개가 깔린다", "typhoon": "태풍이 몰아친다!", "sandstorm": "누런 모래바람이 일어난다",
	"heat": "불볕더위 — 들이 바싹 마른다", "night": "어둠이 내린다"}
const CROPS := ["field", "paddy", "meadow", "grass", "reed_bank", "dry_reeds"]

var b: Node3D                  # the battle
var env: Environment
var sun: DirectionalLight3D
var phase := "day"
var cycle := false
var per_phase := 2
var weather := "clear"
var _fx: Node3D                # rain / snow / typhoon / sand particles around the camera
var _swarms: Array = []        # 메뚜기떼 {pos: Vector2, dir: Vector2, speed, radius, left, node}
var deluge := {}               # 홍수에 잠긴 칸 Vector2i -> true
var eaten := {}                # 메뚜기가 먹어 치운 밭
var _flood_waves: Array = []   # [{left, max_h}]
var _storm_turns := 0          # 태풍이 남은 라운드
var _storm_prev := "clear"
var _banner: Label


func setup(battle: Node3D, environment: Environment, light: DirectionalLight3D) -> void:
	b = battle
	env = environment
	sun = light
	var R: Dictionary = b.grid.rules
	var t: Dictionary = R.get("time", {})
	phase = String(t.get("start", "day"))
	cycle = bool(t.get("cycle", false))
	per_phase = maxi(int(t.get("per_phase", 2)), 1)
	weather = String(R.get("weather", "clear"))
	if weather == "night":            # older maps: "night" was a weather
		phase = "night"
		weather = "clear"
	if b._args.has("time"):
		phase = String(b._args["time"])
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-400, 120)
	_banner.size = Vector2(800, 60)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 34)
	_banner.add_theme_color_override("font_color", Color(0.98, 0.95, 0.88))
	_banner.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.06))
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.modulate.a = 0.0
	cl.add_child(_banner)
	apply_look(true)
	_set_fx()


# ------------------------------------------------------------------ rules the battle asks about

func dark() -> bool:
	return phase == "night"


## Ranged units (range 2+) lose 1 in the dark, fog, typhoon and sandstorm.
func range_penalty() -> int:
	return 1 if dark() or weather in ["fog", "typhoon", "sandstorm"] else 0


func move_of(u) -> int:
	var m: int = u.move
	var cav: bool = u.move >= 6
	match weather:
		"snow":
			m -= 2 if cav else 1
		"typhoon", "sandstorm":
			m -= 1
	if dark() and cav:
		m -= 1                       # horses pick their way in the dark
	return maxi(m, 2)


func tactic_mult(kind: String) -> float:
	var fire := kind in ["fire", "dragon", "dragon_line"]
	var wet := kind in ["thunder", "water", "tail"]
	match weather:
		"rain":
			return 0.5 if fire else (1.3 if wet else 1.0)
		"typhoon":
			return 0.3 if fire else (1.5 if wet else 1.0)
		"snow":
			return 0.75 if fire else 1.0
		"heat":
			return 1.4 if fire else (0.8 if kind == "water" else 1.0)
		"sandstorm":
			return 1.2 if kind == "rock" else 1.0
	return 1.0


func burn_mult() -> float:
	match weather:
		"rain":
			return 0.3
		"typhoon":
			return 0.0
		"snow":
			return 0.6
		"heat":
			return 1.8
	return 1.0


func atk_mult(u) -> float:
	var m := 1.0
	if u.has_meta("locust"):
		m *= 0.7                     # 메뚜기떼에 휩싸여 앞이 안 보인다
	if weather == "heat" and not u.troop in ["cavalry", "horse_bow"]:
		m *= 0.9                     # 더위에 지친 보병
	return m


func status_lines(u) -> Array[String]:
	var out: Array[String] = []
	if u.has_meta("locust"):
		out.append("[color=#6a5a10]메뚜기떼 — 공격 −30%[/color]")
	if deluge.has(u.cell):
		out.append("[color=#1a5a8a]물에 잠김 — 매 턴 피해[/color]")
	if eaten.has(u.cell):
		out.append("[color=#7a6a40]메뚜기가 휩쓴 밭[/color]")
	return out


func label() -> String:
	var s := PHASE_NAME.get(phase, "") as String
	if weather != "clear":
		s += " · " + String(WEATHER_NAME.get(weather, weather))
	return s


# ------------------------------------------------------------------ the round

func round_start(turn: int) -> void:
	var R: Dictionary = b.grid.rules
	# 1. time of day
	if cycle and turn > 1 and (turn - 1) % per_phase == 0:
		phase = PHASES[(PHASES.find(phase) + 1) % PHASES.size()]
		await announce({"dawn": "동이 튼다 — 새벽", "day": "해가 높이 떴다 — 낮", "dusk": "해가 기운다 — 황혼",
			"night": "해가 졌다 — 밤 (궁병 사거리 −1, 기병 이동 −1)"}[phase])
		apply_look(false)
	# 2. weather
	if _storm_turns > 0:
		_storm_turns -= 1
		if _storm_turns == 0:
			await set_weather(_storm_prev, "태풍이 지나갔다")
	for p in R.get("weather_plan", []):
		if int(p["turn"]) == turn:
			await set_weather(String(p["weather"]))
	var wr: Dictionary = R.get("weather_random", {})
	if not wr.is_empty() and _storm_turns == 0 and b.rng.randf() < float(wr.get("chance", 0.0)):
		var pool: Array = wr.get("pool", ["clear", "rain", "fog"])
		var w := String(pool[b.rng.randi_range(0, pool.size() - 1)])
		if w != weather:
			await set_weather(w)
	# 3. disasters that start now
	for d in R.get("disasters", []):
		var due: bool = d.has("turn") and int(d["turn"]) == turn
		if d.has("chance") and turn >= int(d.get("from_turn", 2)) and not d.get("_done", false):
			due = due or b.rng.randf() < float(d["chance"])
		if due:
			d["_done"] = true
			await _disaster(d)
	# 4. what goes on every round
	await _ongoing()


func announce(t: String) -> void:
	b._set_msg(t)
	_banner.text = t
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.35)
	tw.tween_interval(1.4)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.6)
	await get_tree().create_timer(1.3).timeout


func set_weather(w: String, msg := "") -> void:
	weather = w
	b.weather = w
	await announce(msg if msg != "" else String(WEATHER_NEWS.get(w, w)))
	apply_look(false)
	_set_fx()
	if w == "rain" or w == "typhoon":
		_douse_fires(1.0 if w == "typhoon" else 0.5)
	b._refresh_ui()


# ------------------------------------------------------------------ disasters

func _disaster(d: Dictionary) -> void:
	match String(d["type"]):
		"typhoon":        # {turns}: 폭우와 강풍. 불이 꺼지고, 탁 트인 곳의 부대가 다치고, 화살이 날린다
			_storm_prev = weather if weather != "typhoon" else "rain"
			_storm_turns = int(d.get("turns", 3))
			await set_weather("typhoon")
		"locust":         # {from: [c, r], dir: [dx, dy], speed, radius, turns}
			var f: Array = d.get("from", [0, b.grid.rows / 2])
			var dr: Array = d.get("dir", [1, 0])
			var sw := {"pos": Vector2(float(f[0]) + 0.5, float(f[1]) + 0.5), "dir": Vector2(float(dr[0]), float(dr[1])).normalized(),
				"speed": float(d.get("speed", 3.0)), "radius": float(d.get("radius", 2.0)), "left": int(d.get("turns", 10))}
			sw["node"] = _swarm_node(float(sw["radius"]))
			sw["node"].position = _world(sw["pos"]) + Vector3(0, 0.9, 0)
			_swarms.append(sw)
			await announce("메뚜기떼가 하늘을 뒤덮었다!")
			_swarm_bite(sw)
		"flood":          # {stages, max_h}: 물이 물길에서 낮은 땅으로 한 단계씩 번진다
			_flood_waves.append({"left": int(d.get("stages", 3)), "max_h": float(d.get("max_h", 0.25))})
			await announce("강물이 넘친다 — 홍수!")
			await _flood_step()
		"landslide":      # {cells: [[c, r]...]} 또는 {rect: [...]}: 비탈에서 바위가 쏟아진다
			await announce("산사태다!")
			for c in _cells_of(d):
				await _rockslide(c)
		"earthquake":     # 땅이 흔들려 모두 다치고, 성문이 금 가고, 절벽 밑이 무너진다
			await announce("땅이 갈라진다 — 지진!")
			await _earthquake(d)
		"wildfire":       # {at: [c, r]} 또는 무작위 풀밭: 마른 들에 불이 붙는다
			var at := Vector2i(-1, -1)
			if d.has("at"):
				at = Vector2i(int(d["at"][0]), int(d["at"][1]))
			else:
				for i in 60:
					var c := Vector2i(b.rng.randi_range(0, b.grid.cols - 1), b.rng.randi_range(0, b.grid.rows - 1))
					if b.land.burn_chance(c) > 0.0 and b._unit_at(c) == null:
						at = c
						break
			if at.x >= 0:
				await announce("들불이 번진다!")
				await _bolt(b.grid.world_pos(at))
				b.land.ignite(at, true)
				for dd in BattleGrid.DIRS:
					if b.grid.in_bounds(at + dd) and b.rng.randf() < 0.6:
						b.land.ignite(at + dd)
		"lightning":      # {strikes}: 마른하늘 날벼락
			await announce("벼락이 친다!")
			await _lightning_strikes(int(d.get("strikes", 3)))


func _ongoing() -> void:
	var hurt := false
	# typhoon: open ground is battered, rivers overflow a little, lightning
	if weather == "typhoon":
		for u in b.units.duplicate():
			if u.hp > 0 and not _sheltered(u.cell):
				u.take_damage(maxi(3, int(u.max_hp * 0.04)))
				hurt = true
		await _lightning_strikes(2)
	elif weather == "rain" and b.rng.randf() < 0.35:
		await _lightning_strikes(1)
	elif weather == "sandstorm":
		for u in b.units.duplicate():
			if u.hp > 0 and not _sheltered(u.cell):
				u.take_damage(maxi(2, int(u.max_hp * 0.03)))
				hurt = true
	elif weather == "heat" and b.rng.randf() < 0.15:
		await _disaster({"type": "wildfire"})
	# swarms move on
	for u in b.units:
		u.remove_meta("locust")
	for sw in _swarms.duplicate():
		sw["left"] -= 1
		var p: Vector2 = sw["pos"] + (sw["dir"] as Vector2) * float(sw["speed"])
		p += Vector2(b.rng.randf_range(-0.8, 0.8), b.rng.randf_range(-0.8, 0.8))
		sw["pos"] = p
		var tw := create_tween()
		tw.tween_property(sw["node"], "position", _world(p) + Vector3(0, 0.9, 0), 1.6).set_trans(Tween.TRANS_SINE)
		await get_tree().create_timer(1.0).timeout
		var out: bool = p.x < -3 or p.y < -3 or p.x > b.grid.cols + 3 or p.y > b.grid.rows + 3
		if int(sw["left"]) <= 0 or out:
			(sw["node"] as Node3D).get_child(0).set("emitting", false)
			get_tree().create_timer(3.0).timeout.connect((sw["node"] as Node3D).queue_free)
			_swarms.erase(sw)
		else:
			_swarm_bite(sw)
			hurt = true
	# rising water
	if not _flood_waves.is_empty():
		await _flood_step()
	for u in b.units.duplicate():
		if u.hp > 0 and deluge.has(u.cell):
			u.take_damage(maxi(3, int(u.max_hp * 0.05)))
			hurt = true
	if hurt:
		await get_tree().create_timer(0.5).timeout
	b._refresh_ui()


## Forest, villages, camps and walls give shelter from the storm.
func _sheltered(c: Vector2i) -> bool:
	var t := String(b.grid.tile(c)["type"])
	return t in ["forest", "snow_forest", "village", "camp", "thicket"] or not (b.grid.tile(c)["structures"] as Array).is_empty()


func _cells_of(d: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in d.get("cells", []):
		out.append(Vector2i(int(c[0]), int(c[1])))
	if d.has("rect"):
		var r: Array = d["rect"]
		for y in range(int(r[1]), int(r[3]) + 1):
			for x in range(int(r[0]), int(r[2]) + 1):
				if b.grid.in_bounds(Vector2i(x, y)) and b.grid.passable(Vector2i(x, y)):
					out.append(Vector2i(x, y))
	return out


func _world(p: Vector2) -> Vector3:
	return b.grid.origin + Vector3(p.x, InkTerrain.height_at(b.grid, p.x, p.y), p.y) * b.grid.tile_size


# --- locusts

func _swarm_bite(sw: Dictionary) -> void:
	var p: Vector2 = sw["pos"]
	var r: float = sw["radius"]
	for y in range(int(p.y - r) - 1, int(p.y + r) + 2):
		for x in range(int(p.x - r) - 1, int(p.x + r) + 2):
			var c := Vector2i(x, y)
			if not b.grid.in_bounds(c) or Vector2(x + 0.5, y + 0.5).distance_to(p) > r:
				continue
			if String(b.grid.tile(c)["type"]) in CROPS and not eaten.has(c):
				eaten[c] = true
			var u = b._unit_at(c)
			if u and u.hp > 0:
				u.set_meta("locust", true)
				u.take_damage(maxi(2, int(u.max_hp * 0.04)))
	b.land.update_map()


func _swarm_node(radius: float) -> Node3D:
	var root := Node3D.new()
	b.add_child(root)
	var p := GPUParticles3D.new()
	p.amount = int(900 * radius)
	p.lifetime = 2.5
	p.preprocess = 2.0
	p.local_coords = true
	p.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 6, 12))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = radius * 0.9
	m.gravity = Vector3.ZERO
	m.direction = Vector3(1, 0.1, 0)
	m.spread = 180.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 1.6
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 2.5
	m.turbulence_noise_scale = 1.5
	m.scale_min = 0.6
	m.scale_max = 1.2
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.028)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.18, 0.15, 0.06)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = mat
	p.draw_pass_1 = q
	root.add_child(p)
	return root


# --- flood

func _flood_step() -> void:
	var w: Dictionary = _flood_waves[0]
	var g = b.grid
	var add: Array[Vector2i] = []
	for y in g.rows:
		for x in g.cols:
			var c := Vector2i(x, y)
			if deluge.has(c) or b.land.is_water(c) or not g.tile(c)["pass"] or float(g.tile(c)["h"]) > float(w["max_h"]):
				continue
			for dd in BattleGrid.DIRS:
				var n: Vector2i = c + dd
				if g.in_bounds(n) and (b.land.is_water(n) or deluge.has(n)):
					add.append(c)
					break
	for c in add:
		deluge[c] = true
		g.tile(c)["cost"] = int(g.tile(c)["cost"]) + 2
		if b.land.fire.has(c):
			b.land.douse(c)
	var pts: Array[Vector3] = []
	for c in add:
		pts.append(g.world_pos(c))
	if not pts.is_empty():
		Fx.flood(b, pts[0], pts)
		Sfx.play("water")
		await get_tree().create_timer(0.8).timeout
	b.land.update_map()
	w["left"] -= 1
	if int(w["left"]) <= 0:
		_flood_waves.pop_front()


# --- rocks and quakes

func _rockslide(c: Vector2i) -> void:
	var g = b.grid
	var src: Vector3 = g.world_pos(c) + Vector3(0, 3.0, 0)
	var best := -1.0
	for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		var n: Vector2i = c + dd
		if g.in_bounds(n) and float(g.tile(n)["h"]) > best:
			best = float(g.tile(n)["h"])
			src = g.world_pos(n) + Vector3(0, 2.0, 0)
	await Fx.rockfall(b, src, g.world_pos(c), 5)
	FxSkill.rock_impact(b, g.world_pos(c))
	var u = b._unit_at(c)
	if u and u.hp > 0:
		u.take_damage(maxi(10, int(u.max_hp * 0.3)))
	b.land.leave_rubble(c)
	# a big boulder comes to rest on the cell (a landmark of the slide; the cell stays passable as rubble)
	var k: Dictionary = g.structure_kinds["boulder_big"]
	var rock := MeshMerge.instance(MapLayers.STRUCT_DIR + String(k["glb"]))
	rock.position = g.world_pos(c) + Vector3(b.rng.randf_range(-0.2, 0.2), -0.05, b.rng.randf_range(-0.2, 0.2))
	rock.rotation.y = b.rng.randf() * TAU
	rock.scale = Vector3.ONE * b.rng.randf_range(0.55, 0.75)
	b.add_child(rock)
	Toon.apply(rock, b._unit_outline)


func _earthquake(d: Dictionary) -> void:
	Sfx.play("quake")
	var cam: Camera3D = b._cam
	var tw := create_tween()
	for i in 14:
		tw.tween_property(cam, "h_offset", b.rng.randf_range(-0.25, 0.25), 0.05)
		tw.parallel().tween_property(cam, "v_offset", b.rng.randf_range(-0.2, 0.2), 0.05)
	tw.tween_property(cam, "h_offset", 0.0, 0.1)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.1)
	for u in b.units.duplicate():
		if u.hp > 0:
			u.take_damage(maxi(3, int(u.max_hp * float(d.get("hurt", 0.06)))))
	for c in b.grid.gates.keys():          # gates crack (each gate once, they share their entry)
		var gd: Dictionary = b.grid.gates[c]
		if c == gd["cells"][0] and int(gd["hp"]) > 0:
			gd["hp"] = maxi(int(gd["hp"]) - int(gd["max"] * 0.35), 0)
			if int(gd["hp"]) <= 0:
				b._break_gate(c)
			else:
				b._update_gate_label(c)
	await get_tree().create_timer(0.9).timeout
	# cliff feet give way
	var n := 0
	for y in b.grid.rows:
		for x in b.grid.cols:
			var c := Vector2i(x, y)
			if not b.grid.passable(c) or b.land.rubble.has(c):
				continue
			for dd in BattleGrid.DIRS:
				var m: Vector2i = c + dd
				if b.grid.in_bounds(m) and float(b.grid.tile(m)["h"]) - float(b.grid.tile(c)["h"]) >= 0.75 and b.rng.randf() < 0.12:
					if n < int(d.get("slides", 4)):
						await _rockslide(c)
						n += 1
					break


# --- lightning

func _lightning_strikes(n: int) -> void:
	var g = b.grid
	for i in n:
		# lightning seeks the high ground: pick the highest of a few random cells, units on it are hit
		var best := Vector2i(-1, -1)
		var bh := -9.0
		for k in 8:
			var c := Vector2i(b.rng.randi_range(0, g.cols - 1), b.rng.randi_range(0, g.rows - 1))
			var h := float(g.tile(c)["h"]) + (0.6 if b._unit_at(c) else 0.0)
			if g.passable(c) and h > bh:
				bh = h
				best = c
		if best.x < 0:
			continue
		await _bolt(g.world_pos(best))
		var u = b._unit_at(best)
		if u and u.hp > 0:
			u.take_damage(maxi(8, int(u.max_hp * (0.3 if b.land.is_wet(best) else 0.2))))
		if weather != "typhoon" and weather != "rain":
			b.land.ignite(best)


func _bolt(at: Vector3) -> void:
	Sfx.play("thunder")
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bolts: Array[MeshInstance3D] = []
	for w in [0.08, 0.025]:
		var mi := MeshInstance3D.new()
		mi.mesh = FxSkill._bolt_mesh(at + Vector3(b.rng.randf_range(-1, 1), 7.0, b.rng.randf_range(-1, 1)), at + Vector3(0, 0.05, 0), b._cam, w)
		var mm := m.duplicate() as StandardMaterial3D
		mm.albedo_color = Color(0.5, 0.6, 1.0) if w > 0.05 else Color(1, 1, 1)
		mi.material_override = mm
		b.add_child(mi)
		bolts.append(mi)
	FxSkill.flash(b, at + Vector3(0, 1.5, 0), Color(0.8, 0.85, 1.0), 4.0, 0.25)
	FxSkill.sparks(b, at + Vector3(0, 0.1, 0), 50, Color(0.7, 0.8, 1.0), 4.0, -6.0)
	FxSkill.smoke(b, at, 10, 0.8, Color(0.55, 0.55, 0.55), 1.0, 0.3, 1.5)
	var e0 := env.adjustment_brightness
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.6          # the whole field flashes white
	await get_tree().create_timer(0.08).timeout
	env.adjustment_brightness = e0
	await get_tree().create_timer(0.1).timeout
	for mi in bolts:
		mi.queue_free()
	await get_tree().create_timer(0.25).timeout


func _douse_fires(frac: float) -> void:
	for c in b.land.fire.keys():
		if b.rng.randf() < frac:
			b.land.douse(c)


# ------------------------------------------------------------------ look: light, fog, particles

func _target() -> Dictionary:
	var L := {}
	match phase:
		"dawn":
			L = {"sun": Color(1.0, 0.74, 0.58), "se": 0.9, "pitch": -30.0, "amb": Color(0.88, 0.8, 0.85), "ae": 0.42,
				"exp": 0.9, "fog": Color(0.95, 0.82, 0.74), "fd": 0.006}
		"dusk":
			L = {"sun": Color(1.0, 0.6, 0.35), "se": 0.95, "pitch": -26.0, "amb": Color(0.92, 0.72, 0.62), "ae": 0.4,
				"exp": 0.88, "fog": Color(0.85, 0.55, 0.42), "fd": 0.004}
		"night":
			L = {"sun": Color(0.62, 0.72, 1.0), "se": 0.42, "pitch": -40.0, "amb": Color(0.55, 0.62, 0.9), "ae": 0.27,
				"exp": 0.75, "fog": Color(0.2, 0.23, 0.36), "fd": 0.005}
		_:
			L = {"sun": Color(1.0, 0.92, 0.8), "se": 1.1, "pitch": -52.0, "amb": Color(1.0, 0.9, 0.78), "ae": 0.3,
				"exp": 0.95, "fog": Color(0.85, 0.8, 0.72), "fd": 0.0}
	match weather:
		"rain":
			L["se"] *= 0.55
			L["sun"] = (L["sun"] as Color).lerp(Color(0.8, 0.86, 0.92), 0.6)
			L["amb"] = (L["amb"] as Color).lerp(Color(0.75, 0.8, 0.85), 0.6)
			L["fog"] = (L["fog"] as Color).lerp(Color(0.62, 0.66, 0.68), 0.7)
			L["fd"] = maxf(L["fd"], 0.012)
		"typhoon":
			L["se"] *= 0.35
			L["sun"] = (L["sun"] as Color).lerp(Color(0.7, 0.76, 0.8), 0.7)
			L["amb"] = (L["amb"] as Color).lerp(Color(0.6, 0.66, 0.7), 0.7)
			L["fog"] = (L["fog"] as Color).lerp(Color(0.45, 0.5, 0.52), 0.8)
			L["fd"] = maxf(L["fd"], 0.02)
			L["exp"] *= 0.9
		"snow":
			L["sun"] = (L["sun"] as Color).lerp(Color(0.92, 0.95, 1.0), 0.6)
			L["amb"] = (L["amb"] as Color).lerp(Color(0.9, 0.92, 1.0), 0.6)
			L["fog"] = (L["fog"] as Color).lerp(Color(0.92, 0.93, 0.95), 0.8)
			L["fd"] = maxf(L["fd"], 0.004)
		"fog":
			L["se"] *= 0.7
			L["fog"] = (L["fog"] as Color).lerp(Color(0.86, 0.84, 0.78), 0.8)
			L["fd"] = maxf(L["fd"], 0.011)
		"sandstorm":
			L["se"] *= 0.6
			L["sun"] = (L["sun"] as Color).lerp(Color(1.0, 0.8, 0.55), 0.7)
			L["amb"] = (L["amb"] as Color).lerp(Color(0.9, 0.75, 0.55), 0.6)
			L["fog"] = Color(0.78, 0.62, 0.4)
			L["fd"] = maxf(L["fd"], 0.018)
		"heat":
			L["se"] *= 1.15
			L["sun"] = (L["sun"] as Color).lerp(Color(1.0, 0.86, 0.62), 0.6)
			L["exp"] *= 1.04
			L["fog"] = Color(0.95, 0.85, 0.65)
			L["fd"] = maxf(L["fd"], 0.003)
	return L


func apply_look(instant: bool) -> void:
	var L := _target()
	env.fog_enabled = true
	var sun_rot := Vector3(deg_to_rad(float(L["pitch"])), deg_to_rad(-38.0), 0)
	var glow := 2.2 if dark() or weather in ["rain", "typhoon", "fog", "sandstorm"] else (1.5 if phase in ["dawn", "dusk"] else 1.0)
	if instant:
		sun.light_color = L["sun"]
		sun.light_energy = L["se"]
		sun.rotation = sun_rot
		env.ambient_light_color = L["amb"]
		env.ambient_light_energy = L["ae"]
		env.tonemap_exposure = L["exp"]
		env.fog_light_color = L["fog"]
		env.fog_density = L["fd"]
	else:
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
		tw.tween_property(sun, "light_color", L["sun"], 2.5)
		tw.tween_property(sun, "light_energy", L["se"], 2.5)
		tw.tween_property(sun, "rotation", sun_rot, 2.5)
		tw.tween_property(env, "ambient_light_color", L["amb"], 2.5)
		tw.tween_property(env, "ambient_light_energy", L["ae"], 2.5)
		tw.tween_property(env, "tonemap_exposure", L["exp"], 2.5)
		tw.tween_property(env, "fog_light_color", L["fog"], 2.5)
		tw.tween_property(env, "fog_density", L["fd"], 2.5)
	for o in get_tree().get_nodes_in_group("glow"):
		o.set_meta("mult", glow)
		(o as OmniLight3D).omni_range = float(o.get_meta("base_range")) * (1.4 if glow > 1.5 else 1.0)


var _wind_fx: Node3D


## 바람결: 화면 둘레를 바람 부는 쪽으로 흐르는 가는 줄 (강할수록 많고 빠르다).
func wind_fx() -> void:
	if _wind_fx:
		_wind_fx.queue_free()
		_wind_fx = null
	var s: int = b.land.wind.strength()
	if s == 0 or DisplayServer.get_name() == "headless":
		return
	var to := Vector3(b.land.wind.to().x, 0, b.land.wind.to().y).normalized()
	var p := CPUParticles3D.new()
	var bm := BoxMesh.new()                          # 바람 쪽으로 누운 가는 먹줄
	bm.size = Vector3(1.7 if s == 2 else 1.0, 0.014, 0.014)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	bm.material = m
	p.mesh = bm
	p.local_coords = false
	p.amount = 30 if s == 2 else 12
	p.lifetime = 2.2
	p.preprocess = 2.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(12, 0.8, 12)
	p.direction = Vector3.RIGHT
	p.spread = 0.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 4.5 if s == 2 else 2.0
	p.initial_velocity_max = 6.5 if s == 2 else 3.0
	p.color_ramp = Fx._ramp([Color(0.97, 0.95, 0.9, 0.0), Color(0.97, 0.95, 0.9, 0.55 if s == 2 else 0.35), Color(0.97, 0.95, 0.9, 0.0)], [0.0, 0.45, 1.0])
	p.rotation.y = atan2(-to.z, to.x)                # 로컬 +X 가 바람 부는 쪽
	p.position = b._pivot.position + Vector3(0, 1.9, 0)
	_wind_fx = p
	b.add_child(p)
	_follow()


func _follow() -> void:
	if _wind_fx and is_instance_valid(_wind_fx):
		_wind_fx.position = b._pivot.position + Vector3(0, 1.9, 0)


func _process(_d: float) -> void:
	_follow()


func _set_fx() -> void:
	if b.land.wind.b != null:
		b._wind_changed()                # 태풍·황사는 바람을 강하게 한다
	Sfx.ambience("rain", weather in ["rain", "typhoon"], 5.0 if weather == "typhoon" else 0.0)
	Sfx.ambience("wind", weather in ["typhoon", "sandstorm", "snow"])
	if _fx:
		_fx.queue_free()
		_fx = null
	if not weather in ["rain", "snow", "typhoon", "sandstorm"]:
		return
	_fx = Node3D.new()
	_fx.name = "WeatherFx"
	_fx.position = Vector3(0, 12, 0)
	b._pivot.add_child(_fx)
	match weather:
		"rain":
			_fx.add_child(_particles(1600, 1.1, Vector3(0.15, -1, 0.05), 16.0, 20.0, -9.0, Vector2(0.012, 0.42), Color(0.78, 0.84, 0.9, 0.45), false))
		"snow":
			_fx.add_child(_particles(900, 4.0, Vector3(0.15, -1, 0.05), 2.0, 3.0, -0.5, Vector2(0.06, 0.06), Color(1, 1, 1, 0.9), true))
		"typhoon":
			_fx.add_child(_particles(3200, 0.8, Vector3(0.9, -1, 0.25), 22.0, 28.0, -9.0, Vector2(0.014, 0.55), Color(0.72, 0.78, 0.84, 0.5), false))
			var gust := _particles(260, 1.2, Vector3(1, -0.05, 0.3), 14.0, 20.0, 0.0, Vector2(0.9, 0.02), Color(0.85, 0.88, 0.9, 0.35), false)
			gust.position = Vector3(-14, -10, 0)
			_fx.add_child(gust)
			var leaves := _particles(120, 2.2, Vector3(1, 0.1, 0.2), 9.0, 13.0, -1.0, Vector2(0.07, 0.05), Color(0.35, 0.4, 0.2, 0.9), true)
			leaves.position = Vector3(-14, -10, 0)
			_fx.add_child(leaves)
		"sandstorm":
			var dust := _particles(2200, 1.6, Vector3(1, -0.08, 0.2), 10.0, 15.0, 0.0, Vector2(0.18, 0.12), Color(0.8, 0.64, 0.4, 0.28), true)
			dust.position = Vector3(-14, -10.5, 0)
			_fx.add_child(dust)


func _particles(n: int, life: float, dir: Vector3, v0: float, v1: float, grav: float, size: Vector2, col: Color, round: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.preprocess = 3.0
	p.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(22, 0.5 if dir.y < -0.5 else 4.0, 22)
	m.direction = dir.normalized()
	m.spread = 25.0 if round else 6.0
	m.initial_velocity_min = v0
	m.initial_velocity_max = v1
	m.gravity = Vector3(0, grav, 0)
	if round:
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 0.6
	p.process_material = m
	var q := QuadMesh.new()
	q.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	if round:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.set_color(1, Color(1, 1, 1, 0))
		gt.gradient = gr
		mat.albedo_texture = gt
	else:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	q.material = mat
	p.draw_pass_1 = q
	return p
