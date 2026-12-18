class_name Battle extends Node3D
## 3D 격자 전투: 맵·부대를 세우고, 입력을 받아 차례를 진행하고, 승패를 가린다.
## 나눠 둔 것: 불·물·돌무더기 land · 계책 tactics · 자동 전투 auto · 투시 xray · 정보 카드 card · 미리보기 인자 BattlePreview.
## 실행 인자는 docs/전투맵.md 「실행 인자」.

enum State { PLAYER_SELECT, PLAYER_MOVE, PLAYER_ACTION, BUSY, GAME_OVER }

@export var map_path := "res://data/maps/yingchuan_grand.json"
## 통짜 옛 맵. --style=toon 에서만 쓴다
@export var legacy_map_path := "res://assets/legacy/yingchuan_map.glb"

const UNIT_DIR := "res://assets/units/"
var COL_MOVE := Color(0.15, 0.45, 1.0, 0.62)
var COL_ATTACK := Color(1.0, 0.15, 0.1, 0.7)
const COL_HOVER := Color(1.0, 0.95, 0.5, 0.55)

var grid: BattleGrid
var units: Array[BattleUnit] = []
var state := State.PLAYER_SELECT
var selected: BattleUnit
var reach := {}
var move_cells: Array[Vector2i] = []
var attack_cells: Array[Vector2i] = []
var turn := 1
var rng := RandomNumberGenerator.new()

var _pivot: Node3D
var _cam: Camera3D
var _yaw_target := deg_to_rad(-32.0)
var _zoom := 19.0
var _zoom_max := 24.0
var _hl_root: Node3D
var _hover: MeshInstance3D
var hud: BattleHud                 # 전투 화면 UI (scripts/battle_hud.gd)
var _ui_layer: CanvasLayer
var _ui_end: Button
var _args := {}
var _frame := 0
var ink := true
var _noise: NoiseTexture2D
var _structs: Node3D
var _gate_labels := {}      # cell -> Label3D
var turn_limit := 0
var weather := "clear"
var _nature: Nature            # 주야·날씨·자연재해 (scripts/nature.gd)
var _env: Environment
var _sun: DirectionalLight3D
var _hover_cell := Vector2i(-1, -1)
var land := BattleLand.new(self)           # 불·물바다·진흙·돌무더기
var tactics := BattleTactics.new(self)     # 책사의 계책
var auto := BattleAuto.new(self)           # 양군 자동 전투
var xray := BattleXray.new(self)           # 가리는 성벽·건물을 반투명하게
var card := UnitCard.new(self)             # 마우스를 올린 부대의 카드
var tactic := ""                     # tactic being aimed (fire / water / rock), "" = none
var tactic_cells: Array[Vector2i] = []
## 전술 목록·이름·색·1회 제한은 data/tactics.json (TacticDB) 에서 읽는다 — 숫자키 순서 = hotkey
var TACTICS: Array = TacticDB.ids()
var TACTIC_NAME: Dictionary = TacticDB.names()
var TACTIC_COL: Dictionary = TacticDB.colors()
var ONCE: Array = TacticDB.once()    # 용 계책: 전투당 한 번씩
var _streamer: FieldStreamer      # 큰 맵: 카메라 둘레만 만든다
var _reserve := {}             # 부대 id -> 데이터, 숨어서 기다리는 부대
var _events_done := {}
var _unit_outline: Material
var ext: BattleExt                 # 전투 예측·적 의도·무르기·사기·포획·난이도 (scripts/battle_ext.gd)
var blog: BattleLog                # 행동 로그 --log / --log_dir (scripts/battle_log.gd), 재생 --replay (battle_replay.gd)


func _ready() -> void:
	rng.seed = 7
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _args.has("seed"):                               # 시뮬레이션: 실행마다 다른 난수
		rng.seed = int(_args["seed"])
		seed(int(_args["seed"]))
	ink = _args.get("style", "ink") != "toon"
	HeroInk.style = String(_args.get("hero_style", ""))     # 시험: ink = 장수 수묵 재질
	HeroInk.enabled = HeroInk.style == "ink"
	if ink:
		COL_MOVE = Color(0.16, 0.30, 0.62, 0.55)
		COL_ATTACK = Color(0.78, 0.10, 0.06, 0.62)
		_noise = InkTerrain.make_noise()
	if _args.has("map"):
		map_path = "res://data/maps/%s.json" % _args["map"]
	if _args.has("replay"):
		BattleReplay.prepare(self)                      # 로그의 맵·난이도·육성으로
	var campaign := get_node_or_null("/root/Campaign")
	if campaign and campaign.active and String(campaign.battle_map) != "":
		map_path = "res://data/maps/%s.json" % campaign.battle_map
	var plan := Array(String(_args.get("plan", "")).split(",", false))      # 계책 (전역도에서 고른 것)
	grid = BattlePlan.load_map(map_path, plan if not plan.is_empty() else null)
	var bid := String(map_path).get_file().get_basename()
	if plan.is_empty():
		plan = BattlePlan.current(bid)
	set_meta("plan", BattlePlan.summary(bid, plan))
	if _args.has("region"):
		grid.region = "" if _args["region"] == "jiangbei" else String(_args["region"])
	if _args.has("weather"):       # preview: --weather=rain|snow|fog|night|clear
		grid.rules["weather"] = String(_args["weather"])
	_build_environment()
	_build_map()
	_build_tile_colliders()
	_build_highlights()
	_build_units()
	_build_gates()
	xray.build()
	turn_limit = int(grid.rules.get("turn_limit", 0))
	weather = String(grid.rules.get("weather", "clear"))
	_build_camera()
	_nature = Nature.new()
	add_child(_nature)
	_nature.setup(self, _env, _sun)
	land.wind.setup(self)
	land.wind.changed = _wind_changed
	_nature.wind_fx()
	weather = _nature.weather
	land.update_map()          # clears the global burn map (화공 ash / fire glow)
	if _streamer:
		_streamer.setup(grid, _noise, Toon.outline_material(0.008), _pivot, _structs)
		_streamer.prime()
	_build_ui()
	Sfx.music(String(grid.rules.get("music", Sfx.song_of(String(map_path).get_file().get_basename()))))
	ext = BattleExt.attach(self)
	blog = BattleLog.open(self) if not _args.has("replay") else null
	hud.opening()
	_refresh_ui()
	if _args.has("quit"):
		get_tree().create_timer(float(_args["quit"])).timeout.connect(get_tree().quit)
	await BattlePreview.run(self)


# ---------------------------------------------------------------- scene building

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = InkTerrain.PAPER if ink else Color(0.62, 0.74, 0.82)
	if ink:   # 담채 sky: paper horizon washing into pale indigo, ink-wash clouds drifting
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/ink_sky.gdshader")
		var nt := NoiseTexture2D.new()
		nt.seamless = true
		nt.width = 256
		nt.height = 256
		var fn := FastNoiseLite.new()
		fn.frequency = 0.012
		fn.fractal_octaves = 4
		nt.noise = fn
		sm.set_shader_parameter("noise_tex", nt)
		sm.set_shader_parameter("paper", InkTerrain.PAPER)
		var sky := Sky.new()
		sky.sky_material = sm
		env.sky = sky
		env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.9, 0.78)
	env.ambient_light_energy = 0.3 if ink else 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.adjustment_enabled = not ink
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.08
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.fog_enabled = false
	env.fog_light_color = Color(0.85, 0.8, 0.72)
	env.fog_density = 0.004
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.1 if ink else 1.5
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-38), 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	# 한 장짜리 그림자 맵 + 넉넉한 bias: 카메라가 움직여도 지붕·벽 면이 그림자 여드름으로 검게
	# 깜빡이지 않게 (툰 셰이딩이 반쯤 그늘진 면을 흑/백으로 가르면 깜빡임이 크게 보인다)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.25
	sun.shadow_normal_bias = 3.0
	sun.shadow_blur = 1.5
	sun.shadow_opacity = 0.65         # 그늘이 먹빛 통짜가 되지 않게: 흔들리는 그림자 경계가 덜 보인다
	if _args.has("noshadow"):                       # 진단용
		sun.shadow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(sun)
	_env = env
	_sun = sun


func _build_map() -> void:
	if ink:
		# 3 layers: field (ground + dressing) / structures / backdrop
		var outline := Toon.outline_material(0.008)
		MapLayers.view = {"dist": _start_zoom(), "pitch": 34.0, "fov": 32.0}
		MapLayers.prepare(grid)
		if not grid.streaming.is_empty():
			_structs = MapLayers.build_structures(grid, outline)
			add_child(_structs)
			_streamer = FieldStreamer.new()
			_streamer.name = "FieldStreamer"
			add_child(_streamer)
			return                      # set up once the camera exists (_ready)
		add_child(MapLayers.build_field(grid, _noise, outline))
		_structs = MapLayers.build_structures(grid, outline)
		add_child(_structs)
		add_child(MapLayers.build_backdrop(grid, _noise, outline))
		return
	var ps := load(legacy_map_path) as PackedScene
	var map := ps.instantiate()
	add_child(map)
	Toon.apply(map, Toon.outline_material(0.008))


func _start_zoom() -> float:
	if _args.has("zoom"):
		return float(_args["zoom"])
	return float(grid.camera.get("zoom", _default_zoom()))


func _default_zoom() -> float:
	return maxf(grid.cols * 1.1, grid.rows * 1.55)


func _build_tile_colliders() -> void:
	if not grid.streaming.is_empty():
		return                          # huge maps pick by ray-marching the ground (_pick)
	# one thin box per tile on physics layer 2, so mouse picks follow tile heights
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	add_child(body)
	for r in grid.rows:
		for c in grid.cols:
			var cell := Vector2i(c, r)
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(grid.tile_size, 0.1, grid.tile_size)
			cs.shape = box
			cs.position = grid.world_pos(cell) + Vector3(0, -0.05, 0)
			body.add_child(cs)


func _build_highlights() -> void:
	_hl_root = Node3D.new()
	add_child(_hl_root)
	_hover = _tile_quad(COL_HOVER)
	_hover.visible = false
	add_child(_hover)


func _tile_quad(color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.86, 0.86) * grid.tile_size
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.render_priority = 1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _show_cells(cells: Array[Vector2i], color: Color) -> void:
	for c in cells:
		var q := _tile_quad(color)
		q.position = grid.world_pos(c) + Vector3(0, 0.06, 0)
		_hl_root.add_child(q)


func _clear_highlights() -> void:
	for n in _hl_root.get_children():
		n.queue_free()


## The general's model: its glb, or (no glb, e.g. a 책사) a larger figure from the troop's soldier model.
func _unit_model(d: Dictionary) -> Node3D:
	var glb := String(d.get("glb", ""))
	var hero := HeroModels.glb_for(d)        # 이름 있는 장수: 병종·무장에 맞는 장수 모델 (data/hero_models.json)
	if hero != "":
		glb = hero
	if glb == "":
		var col = d.get("color", null)
		var c: Color = Color(col[0], col[1], col[2]) if col is Array else TroopBlock.ARMY.get(String(d["side"]), TroopBlock.ARMY["player"])
		var n := TroopBlock.leader_model(TroopBlock.troop_for(d), c.lightened(0.25), 0.78)
		n.set_meta("leader", true)
		return n
	return MeshMerge.figure(UNIT_DIR + glb)


func _build_units() -> void:
	Loadout.map_gear = int(grid.rules.get("enemy_gear", -1))   # 적 장비의 기준 등급
	Loadout.configure(_args)                       # 시뮬 장비·스킬·제거 실험: 부대를 세우기 전에 (--loadout --skills --ablate)
	var outline := Toon.outline_material(0.012)
	_unit_outline = outline
	for d in grid.units:
		if d.get("hidden", false):
			_reserve[String(d["id"])] = d
			continue
		d = Growth.apply(d, _roster())                 # 캠페인 육성: 단계·경험치·장수 레벨·보물
		var u := BattleUnit.new()
		add_child(u)
		u.setup(d, _unit_model(d), outline)
		TroopRules.apply_unit(u, d)                    # 장수 능력치·병종 → HP·공격·이동·사거리
		BattleExt.unit_built(self, u)                  # 난이도 배율·사기 시작값
		u.position = grid.world_pos(u.cell)
		u.died.connect(_on_unit_died)
		u.hurt.connect(_on_unit_hurt)
		units.append(u)


var _sim_roster: Variant = null


## 지금 쓰는 명부: 캠페인의 것, 또는 시뮬레이션의 것 (--roster=파일).
func _roster() -> Dictionary:
	var cpn := get_node_or_null("/root/Campaign")
	if cpn and cpn.active:
		return cpn.roster
	if _sim_roster == null:
		_sim_roster = {}
		if _args.has("roster") and FileAccess.file_exists(String(_args["roster"])):
			var r: Variant = BattleGrid.read_json(String(_args["roster"]))
			if r is Dictionary:
				_sim_roster = r.get("roster", r)
		elif _args.has("glv"):                         # 시뮬레이션: 아군 장수 모두 Lv·단계를 가정 (--glv=5 --tier=2)
			for d in grid.units:
				if String(d.get("side", "")) == "player":
					var gid := TroopRules.general_id(d)
					if gid != "":
						var lv := int(_args["glv"])
						_sim_roster[gid] = Loadout.sim_entry(gid, lv, int(_args.get("tier", "1")), TroopRules.klass(TroopBlock.troop_for(d)))   # --loadout/--skills
	return _sim_roster


func _build_camera() -> void:
	_pivot = Node3D.new()
	_pivot.position = grid.origin + Vector3(grid.cols * 0.5, 0, grid.rows * 0.56 + 0.5) * grid.tile_size
	if grid.camera.has("focus"):
		var f: Array = grid.camera["focus"]
		_pivot.position = grid.origin + Vector3(float(f[0]) + 0.5, 0, float(f[1]) + 0.5) * grid.tile_size
	if _args.has("focus"):          # preview: --focus=c,r
		var fa := String(_args["focus"]).split(",")
		_pivot.position = grid.origin + Vector3(float(fa[0]) + 0.5, 0, float(fa[1]) + 0.5) * grid.tile_size
	_pivot.rotation = Vector3(0, _yaw_target, 0)
	add_child(_pivot)
	var arm := Node3D.new()
	arm.rotation.x = deg_to_rad(-float(_args.get("pitch", 34.0)))   # preview: --pitch=deg
	_pivot.add_child(arm)
	_cam = Camera3D.new()
	_cam.fov = 32
	_zoom = _start_zoom()
	_zoom_max = maxf(_default_zoom() * 1.3, _start_zoom())
	if not grid.streaming.is_empty():
		_zoom_max = maxf(float(grid.streaming.get("radius", 44)) * 0.85, _start_zoom())
	_cam.position = Vector3(0, 0, _zoom)
	arm.add_child(_cam)
	_cam.current = true
	if ink:
		_cam.add_child(InkTerrain.build_post(_noise))


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_layer = layer
	hud = BattleHud.new()
	hud.setup(self)
	layer.add_child(hud)
	_ui_end = hud.end_b
	card.build(layer)


func _refresh_ui() -> void:
	if hud == null:
		return
	if card.unit:
		card.show(card.unit)
	hud.refresh()


## Tactic cut-in: the caster's portrait sweeps in from the side with the tactic's name in big brush type.
func _cut_in(u: BattleUnit, title: String, col: Color) -> void:
	var t: Texture2D = Portraits.for_name(u.display_name) if u else null
	if t == null or _ui_layer == null:
		return
	Sfx.play("cutin")
	var vs := get_viewport().get_visible_rect().size
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size = vs
	_ui_layer.add_child(root)
	# ink band across the screen
	var band := ColorRect.new()
	band.color = Color(0.06, 0.05, 0.04, 0.0)
	band.position = Vector2(0, vs.y * 0.18)
	band.size = Vector2(vs.x, vs.y * 0.5)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(band)
	var face := TextureRect.new()
	face.texture = t
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var fh := vs.y * 0.78
	face.size = Vector2(fh * 0.68, fh)
	face.position = Vector2(-face.size.x, vs.y * 0.06)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(face)
	var lab := Label.new()
	lab.text = title
	lab.add_theme_font_size_override("font_size", int(vs.y * 0.11))
	lab.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 1.0).lerp(Color(1, 0.95, 0.85), 0.25))
	lab.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02))
	lab.add_theme_constant_override("outline_size", 18)
	lab.position = Vector2(vs.x, vs.y * 0.33)
	lab.modulate.a = 0.0
	root.add_child(lab)
	var name_l := Label.new()
	name_l.text = u.display_name
	name_l.add_theme_font_size_override("font_size", int(vs.y * 0.04))
	name_l.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
	name_l.position = Vector2(vs.x * 0.42, vs.y * 0.26)
	name_l.modulate.a = 0.0
	root.add_child(name_l)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(band, "color:a", 0.55, 0.2)
	tw.tween_property(face, "position:x", vs.x * 0.04, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lab, "position:x", vs.x * 0.42, 0.3).set_delay(0.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lab, "modulate:a", 1.0, 0.2).set_delay(0.1)
	tw.tween_property(name_l, "modulate:a", 1.0, 0.2).set_delay(0.2)
	tw.chain().tween_interval(0.75)
	tw.chain().tween_property(root, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(root.queue_free)
	await get_tree().create_timer(0.9).timeout


var _phase_player := true
func _set_msg(t: String) -> void:
	if hud:
		hud.say(t)


# ---------------------------------------------------------------- camera + input


func _process(delta: float) -> void:
	xray.update(delta)
	_pivot.rotation.y = lerp_angle(_pivot.rotation.y, _yaw_target, 1.0 - exp(-8.0 * delta))
	_cam.position.z = lerpf(_cam.position.z, _zoom, 1.0 - exp(-8.0 * delta))
	var pan := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): pan.z -= 1
	if Input.is_physical_key_pressed(KEY_S): pan.z += 1
	if Input.is_physical_key_pressed(KEY_A): pan.x -= 1
	if Input.is_physical_key_pressed(KEY_D): pan.x += 1
	if pan != Vector3.ZERO:
		_pivot.position += _pivot.basis * pan.normalized() * _zoom * 0.45 * delta
	if _args.has("frames"):
		_frame += 1
		if _frame % 3 == 0:
			_save_shot("%s/f_%05d.png" % [_args["frames"], _frame / 3])


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_Q: _yaw_target += PI / 2
		elif e.physical_keycode == KEY_E: _yaw_target -= PI / 2
		elif e.physical_keycode == KEY_ESCAPE:
			if tactic != "" or state in [State.PLAYER_MOVE, State.PLAYER_ACTION]:
				_cancel()
			else:
				hud.open_menu()
		elif e.physical_keycode == KEY_Z: _undo_move()
		elif e.physical_keycode == KEY_I and ext: ext.toggle_intents()
		elif e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_8:
			_aim_tactic(TACTICS[e.physical_keycode - KEY_1])
		elif e.physical_keycode == KEY_T:
			xray.mode = (xray.mode + 1) % 3
			_set_msg(["투시: 자동 (가린 성벽·건물 반투명)", "투시: 전체 반투명", "투시: 끔"][xray.mode])
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: _zoom = maxf(_zoom - 1.0, 7.0)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom = minf(_zoom + 1.0, _zoom_max)
			MOUSE_BUTTON_RIGHT: _cancel()
			MOUSE_BUTTON_LEFT:
				var c = _pick(e.position)
				if c != null:
					_on_cell_clicked(c)
	elif e is InputEventMouseMotion:
		var c = _pick(e.position)
		_hover.visible = c != null and state != State.BUSY and state != State.GAME_OVER
		if c != null:
			_hover.position = grid.world_pos(c) + Vector3(0, 0.05, 0)
		_hover_cell = c if c != null else Vector2i(-1, -1)
		card.show(_unit_at(c) if c != null and state != State.GAME_OVER else null)
		if ext:
			ext.hover(c)                               # 전투 예측 창


func _pick(screen: Vector2) -> Variant:
	var from := _cam.project_ray_origin(screen)
	var to := from + _cam.project_ray_normal(screen) * 200.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() and not grid.streaming.is_empty():
		# no colliders: intersect the ground plane, then refine with the tile height
		var dir := _cam.project_ray_normal(screen)
		var y := 0.0
		var pt := from
		for i in 3:
			if absf(dir.y) < 1e-4:
				return null
			pt = from + dir * ((y - from.y) / dir.y)
			var cc := grid.world_to_cell(pt)
			if not grid.in_bounds(cc):
				return null
			y = float(grid.tile(cc)["h"])
		var c0 := grid.world_to_cell(pt)
		return c0 if grid.in_bounds(c0) and grid.active.has_point(c0) else null
	if hit.is_empty():
		return null
	var c := grid.world_to_cell(hit["position"] + Vector3(0, 0.01, 0))
	return c if grid.in_bounds(c) else null


# ---------------------------------------------------------------- player turn

func _unit_at(c: Vector2i) -> BattleUnit:
	for u in units:
		if u.hp > 0 and u.cell == c:
			return u
	return null


func _cells_of(side: String) -> Dictionary:
	var d := {}
	for u in units:
		if u.hp > 0 and u.side == side:
			d[u.cell] = true
	return d


func _all_cells() -> Dictionary:
	var d := {}
	for u in units:
		if u.hp > 0:
			d[u.cell] = true
	return d


func _on_cell_clicked(c: Vector2i) -> void:
	if tactic != "" and selected and state in [State.PLAYER_MOVE, State.PLAYER_ACTION]:
		if c in tactic_cells:
			_do_tactic(selected, tactic, c)
		else:
			tactic = ""
			_set_msg("전술 취소")
			_restore_highlights()
		return
	match state:
		State.PLAYER_SELECT:
			var u := _unit_at(c)
			if u and u.side == "player" and not u.acted:
				_select(u)
			elif u:
				_set_msg("%s  HP %d/%d  공격 %d  이동 %d" % [u.display_name, u.hp, u.max_hp, u.atk, u.move])
			elif grid.gates.has(c):
				var gd: Dictionary = grid.gates[c]
				_set_msg("%s  내구 %d/%d — 장수로 공격해 부수면 길이 열린다" % [gd["name"], gd["hp"], gd["max"]])
		State.PLAYER_MOVE:
			if c in attack_cells:
				_attack_from_here_or_move(c)
			elif c in move_cells:
				_do_move(selected, c, true)
			else:
				var u := _unit_at(c)
				if u and u.side == "player" and not u.acted:
					_select(u)
		State.PLAYER_ACTION:
			if c in attack_cells:
				if grid.gates.has(c):
					_attack_gate(selected, c)
				elif _unit_at(c) == null:
					_ignite_attack(selected, c)
				else:
					_do_attack(selected, _unit_at(c), true)


func _select(u: BattleUnit) -> void:
	if selected:
		selected.set_selected(false)
	selected = u
	u.set_selected(true)
	state = State.PLAYER_MOVE
	Sfx.play("select")
	reach = grid.reachable(u.cell, _move_of(u), land.walls(_cells_of("enemy")), _cost_fn(u))
	move_cells = BattleGrid.destinations(reach, u.cell, _all_cells())
	attack_cells = _attackable_from_any(move_cells)
	_clear_highlights()
	_show_cells(move_cells, COL_MOVE)
	_show_cells(attack_cells, COL_ATTACK)
	_set_msg("%s — 파란 칸으로 이동, 붉은 적을 누르면 다가가 공격" % u.display_name)
	_refresh_ui()


func _range_of(u: BattleUnit, at: Vector2i) -> int:
	var r := u.attack_range + grid.range_bonus(at)
	if r >= 2 and _nature:
		r -= _nature.range_penalty()      # 밤·안개·태풍·황사: 궁병 사거리 -1
	return r


## Per-unit move cost: troop terrain table, 산악행군·초원·도하 abilities, traits (TroopRules.move_cost).
func _cost_fn(u: BattleUnit) -> Callable:
	var w := String(_nature.weather) if _nature else "clear"
	return func(c: Vector2i) -> int: return TroopRules.move_cost(u, grid, c, w)


## Move points after weather and time of day (Nature.move_of).
func _move_of(u: BattleUnit) -> int:
	return _nature.move_of(u) if _nature else u.move


## Enemy units within the attacker's reach from `at`, and closed gates next to it.
func _targets_from(u: BattleUnit, at: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := _range_of(u, at)
	for t in units:
		var dd := BattleGrid.manhattan(at, t.cell)
		if t.hp > 0 and t.side != u.side and dd <= r and TroopRules.can_attack(u, dd):
			out.append(t.cell)
	if u.side == "player":
		for d in BattleGrid.DIRS:
			if grid.gates.has(at + d) or (_can_ignite(u, at + d) and _unit_at(at + d) == null):
				out.append(at + d)
	return out


func _can_ignite(u: BattleUnit, c: Vector2i) -> bool:
	return u.fire_attack and land.wind_on and grid.in_bounds(c) and grid.tile(c).has("flammable") \
		and not land.fire.has(c) and not land.burnt.has(c)


func _can_hit(u: BattleUnit, at: Vector2i, target: Vector2i) -> bool:
	if grid.gates.has(target) or (_unit_at(target) == null and _can_ignite(u, target)):
		return BattleGrid.manhattan(at, target) == 1
	var dd := BattleGrid.manhattan(at, target)
	return dd <= _range_of(u, at) and TroopRules.can_attack(u, dd)


func _attackable_from_any(cells: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in cells:
		for t in _targets_from(selected, c):
			if not out.has(t):
				out.append(t)
	return out


func _attack_from_here_or_move(target_cell: Vector2i) -> void:
	# pick the cheapest reachable stop next to the target, walk there, then attack
	var best := Vector2i(-1, -1)
	var best_cost := 1 << 20
	for s in move_cells:
		if _can_hit(selected, s, target_cell) and reach[s]["cost"] < best_cost:
			best = s
			best_cost = reach[s]["cost"]
	if best.x < 0:
		return
	var u := selected
	var target := _unit_at(target_cell)
	state = State.BUSY
	_clear_highlights()
	await u.walk(grid, grid.path_to(reach, best))
	if target == null and grid.gates.has(target_cell):
		await _attack_gate(u, target_cell)
	elif target == null:
		await _ignite_attack(u, target_cell)
	else:
		await _do_attack(u, target, true)


func _do_move(u: BattleUnit, c: Vector2i, player: bool) -> void:
	state = State.BUSY
	_clear_highlights()
	if player:                                        # 무르기 (Z): 공격·계책 전이면 턴마다 한 번 되돌린다
		u.set_meta("undo_from", [u.cell, u.rotation.y, int(u.get_meta("moved", 0))])
		u.set_meta("undo_turn", turn)
	await u.walk(grid, grid.path_to(reach, c))
	if player and await _check_events(u):
		_finish_unit(u)
		return
	if player:
		state = State.PLAYER_ACTION
		attack_cells = _targets_from(u, u.cell)
		_show_cells(attack_cells, COL_ATTACK)
		_set_msg("공격할 적을 고르거나 [대기]" if not attack_cells.is_empty() else "공격할 적이 없습니다 — [대기]")
		_refresh_ui()


func _damage(a: BattleUnit, t: BattleUnit) -> int:
	return _damage_ex(a, t, false)[0]


## [damage, crit bonus] — 상성·능력·특성·지형·병종 방어 (TroopRules.combat, docs/병종_특성.md 3.2).
func _damage_ex(a: BattleUnit, t: BattleUnit, counter: bool) -> Array:
	var rd := Forecast.raw_damage(self, a, t, counter)   # 불·고무·자연·사기 배율까지 (전투 예측과 같은 순수 계산, scripts/forecast.gd)
	var base: float = float(rd["base"]) * rng.randf_range(0.85, 1.15)
	return [maxi(1, int(round(base))), float(rd["crit"])]


func _do_attack(a: BattleUnit, t: BattleUnit, player: bool) -> void:
	state = State.BUSY
	_clear_highlights()
	a.face_cell(grid, t.cell)
	t.face_cell(grid, a.cell)
	var dist := BattleGrid.manhattan(a.cell, t.cell)
	var can_counter := t.hp > 0 and dist <= _range_of(t, t.cell) and TroopRules.can_attack(t, dist)
	can_counter = BattleExt.can_counter(self, a, t, can_counter)   # 공포·기절·반격 불가 / 호치: 무조건 반격
	if can_counter and TroopRules.first_strike(t, a):      # 선등사: 기병 돌격을 먼저 받아친다
		var fc := maxi(int(_damage_ex(t, a, true)[0] * TroopRules.counter_mult(t, a)), 1)
		await _strike(t, a, fc, 0.6)
		TroopRules.gain_exp(t, TroopRules.exp_for(t, a, fc, a.hp <= 0, true))     # 병종 단계 경험치
		_set_msg("%s의 선제 반격! %d 피해" % [t.display_name, fc])
		await get_tree().create_timer(0.45).timeout
		can_counter = false
		if a.hp <= 0:
			await _death_events()
			if player:
				_finish_unit(a)
			return
	var dx := _damage_ex(a, t, false)
	var dmg: int = dx[0]
	var crit := rng.randf() < 0.12 + (TacticDB.power("rally", "crit_add", 0.1) if a.has_meta("rally") else 0.0) + float(dx[1])     # 조합: 고무 → 필살 확률 +10%
	if crit:
		dmg = int(dmg * 1.5)
	tactics.clear_rally(a)
	await _strike(a, t, dmg, 1.0, crit)
	TroopRules.gain_exp(a, TroopRules.exp_for(a, t, dmg, t.hp <= 0))              # 병종 단계 경험치 (승급하면 외침·모습 교체)
	await BattleExt.on_hit(self, a, t, dmg)            # 특성·패시브 절차: 연격·관통·흡혈·상태 부여·반사
	a.set_meta("attacked_once", true)
	if TroopRules.klass(a.troop) in ["archer", "crossbow", "horse_archer"]:
		t.set_meta("shot_round", turn)                 # 일제사격: 같은 라운드 두 번째 사격부터 보너스
	_set_msg("%s의 %s%s! %s에게 %d 피해" % [a.display_name, "필살 " if crit else "", "돌격" if TroopBlock.base_kind(a.troop) == "cavalry" and BattleGrid.manhattan(a.cell, t.cell) == 1 else "공격", t.display_name, dmg])
	await get_tree().create_timer(0.45).timeout
	if can_counter and t.hp > 0 and a.hp > 0:
		var c := maxi(int(_damage_ex(t, a, true)[0] * TroopRules.counter_mult(t, a)), 1)
		await _strike(t, a, c, 0.6)
		TroopRules.gain_exp(t, TroopRules.exp_for(t, a, c, a.hp <= 0, true))
		await BattleExt.on_hit(self, t, a, c, true)
		_set_msg("%s의 반격! %d 피해" % [t.display_name, c])
		await get_tree().create_timer(0.45).timeout
	await _death_events()
	if player:
		_finish_unit(a)


func _on_wait() -> void:
	if state == State.PLAYER_ACTION and selected:
		_finish_unit(selected)


func _finish_unit(u: BattleUnit) -> void:
	u.set_acted(true)
	u.set_selected(false)
	selected = null
	_clear_highlights()
	if _check_end():
		return
	state = State.PLAYER_SELECT
	_set_msg("다음 장수를 고르세요")
	_refresh_ui()
	var left := units.filter(func(x): return x.hp > 0 and x.side == "player" and not x.acted)
	if left.is_empty():
		_end_player_turn()


func _cancel() -> void:
	if tactic != "":
		tactic = ""
		_set_msg("전술 취소")
		_restore_highlights()
		return
	if state == State.PLAYER_ACTION and BattleExt.can_undo(self):
		_undo_move()
		return
	if state == State.PLAYER_MOVE and selected:
		selected.set_selected(false)
		selected = null
		_clear_highlights()
		state = State.PLAYER_SELECT
		_set_msg("선택 취소")
		_refresh_ui()


## 무르기: 공격·계책 전이면 방금 옮긴 장수를 원래 칸·방향으로 되돌리고 다시 고르게 한다 (장수마다 턴에 한 번).
func _undo_move() -> void:
	if not BattleExt.can_undo(self):
		return
	var u := selected
	var from: Array = u.get_meta("undo_from")
	u.set_meta("undo_used", turn)
	u.cell = from[0]
	u.position = grid.world_pos(u.cell)
	u.rotation.y = float(from[1])
	u.set_meta("moved", int(from[2]))
	if u.block:
		u.block.snap()
	_select(u)
	_set_msg("%s 무르기 — 다시 움직이세요" % u.display_name)


# ---------------------------------------------------------------- gates (destructible)

func _build_gates() -> void:
	for c in grid.gates:
		if _gate_labels.has(c):
			continue
		var cells: Array = grid.gates[c]["cells"]
		var mid := Vector3.ZERO
		for cc in cells:
			mid += grid.world_pos(cc)
		mid /= cells.size()
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.font_size = 24
		l.fixed_size = true
		l.pixel_size = 0.0004
		l.outline_size = 10
		l.modulate = Color(1.0, 0.62, 0.5)
		l.position = mid + Vector3(0, 2.3, 0)
		add_child(l)
		for cc in cells:
			_gate_labels[cc] = l
		_update_gate_label(c)


func _update_gate_label(c: Vector2i) -> void:
	var gd: Dictionary = grid.gates[c]
	_gate_labels[c].text = "%s %d/%d" % [gd["name"], gd["hp"], gd["max"]]


func _attack_gate(a: BattleUnit, c: Vector2i) -> void:
	state = State.BUSY
	_clear_highlights()
	a.face_cell(grid, c)
	await a.attack_anim()
	var gd: Dictionary = grid.gates[c]
	Sfx.play("gate_hit")
	var dmg := maxi(1, int(round(a.atk * a.siege * rng.randf_range(0.9, 1.1))))
	gd["hp"] = maxi(int(gd["hp"]) - dmg, 0)
	_score().gate(a, dmg)
	_set_msg("%s이(가) %s을(를) 친다! %d 피해" % [a.display_name, gd["name"], dmg])
	if int(gd["hp"]) <= 0:
		await get_tree().create_timer(0.4).timeout
		_break_gate(c)
	else:
		_update_gate_label(c)
	await get_tree().create_timer(0.6).timeout
	_finish_unit(a)


var _swung := {}                  # 성문 index -> [닫힌 모형, 열린 모형]: 적이 출격하느라 잠깐 연 문


## 부대의 길에 닫힌 성문이 있으면 (적의 출격·복귀) 문짝을 열어 보인다. 규칙으로는 닫힌 채라 아군은 지나지 못하고,
## 적 차례가 끝나면 shut_gates() 가 도로 닫는다.
func swing_gates(u: BattleUnit, path: Array[Vector2i]) -> void:
	for c in path:
		if not grid.gates.has(c) or _swung.has(int(grid.gates[c]["index"])):
			continue
		var gd: Dictionary = grid.gates[c]
		var s: Dictionary = grid.structures[int(gd["index"])]
		var k: Dictionary = grid.structure_kinds[s["kind"]]
		var old := _structs.get_node_or_null("%s_%d_%d" % [s["kind"], int(s["cell"][0]), int(s["cell"][1])]) as Node3D if _structs else null
		var n: Node3D = null
		if old and k.has("open_glb"):
			n = MeshMerge.instance(MapLayers.STRUCT_DIR + MapLayers.styled(String(k["open_glb"]), String(s.get("style", grid.region))))
			n.transform = old.transform
			_structs.add_child(n)
			Toon.apply(n, Toon.outline_material(0.008))
			old.visible = false
		_swung[int(gd["index"])] = [old, n]
		Sfx.play("gate_hit")
		_set_msg("%s이(가) 열리고 %s이(가) 나선다!" % [gd["name"], u.display_name])
		await get_tree().create_timer(0.35).timeout


func shut_gates() -> void:
	for i in _swung:
		if is_instance_valid(_swung[i][0]):
			_swung[i][0].visible = true
		if is_instance_valid(_swung[i][1]):
			_swung[i][1].queue_free()
	_swung.clear()


## opened: 안에서 스스로 연 문 (돌파 보너스 턴이 없다)
func _break_gate(c: Vector2i, opened := false) -> void:
	Sfx.play("gate_break")
	var gd: Dictionary = grid.gates[c]
	var s: Dictionary = grid.structures[int(gd["index"])]
	var k: Dictionary = grid.structure_kinds[s["kind"]]
	var old := _structs.get_node_or_null("%s_%d_%d" % [s["kind"], int(s["cell"][0]), int(s["cell"][1])]) as Node3D
	if old and k.has("open_glb"):
		var glb := MapLayers.styled(String(k["open_glb"]), String(s.get("style", grid.region)))
		var n := MeshMerge.instance(MapLayers.STRUCT_DIR + glb)
		n.transform = old.transform
		_structs.add_child(n)
		Toon.apply(n, Toon.outline_material(0.008))
		old.queue_free()
	_gate_labels[c].queue_free()
	for cc in gd["cells"]:
		_gate_labels.erase(cc)
	grid.open_gate(c)
	var bonus := 0 if opened else int(grid.rules.get("gate_bonus", 0))
	turn_limit += bonus if turn_limit > 0 else 0
	_set_msg("%s %s%s" % [gd["name"], "열림" if opened else "돌파!", ("  제한 +%d턴" % bonus) if turn_limit > 0 and bonus > 0 else ""])
	_refresh_ui()


# ---------------------------------------------------------------- 전술 (화계 · 수계 · 낙석)


func _aim_tactic(kind: String) -> void:
	if selected == null or not (state in [State.PLAYER_MOVE, State.PLAYER_ACTION]):
		return
	if not (kind in selected.tactics):
		_set_msg("%s은(는) %s을(를) 쓸 수 없다 (책사 전용)" % [selected.display_name, TACTIC_NAME[kind]])
		return
	if kind in ONCE and selected.has_meta("used_" + kind):
		_set_msg("%s은(는) 한 전투에 한 번뿐이다" % TACTIC_NAME[kind])
		return
	tactic_cells = tactics.targets(selected, selected.cell, kind)
	if tactic_cells.is_empty():
		_set_msg({"fire": "불붙일 풀·숲이 2칸 안에 없다", "water": "끌어올 강·바다가 가까이 없다",
			"rock": "낙석은 높은 곳에서 낮은 곳으로만 — 언덕·동산·대지 위에서 쓴다",
			"dragon": "화룡을 부를 땅이 없다", "thunder": "%d칸 안에 벼락을 내릴 적이 없다" % TacticDB.range_of("thunder").y, "rally": "",
			"dragon_line": "화룡이 달릴 곧은 길이 없다", "tail": "청룡을 부를 땅이 없다"}[kind])
		return
	tactic = kind
	_clear_highlights()
	_show_cells(tactic_cells, TACTIC_COL[kind])
	_set_msg("%s — 칸을 고르면 실행 (우클릭 취소)" % TACTIC_NAME[kind])


func _restore_highlights() -> void:
	_clear_highlights()
	if state == State.PLAYER_MOVE:
		_show_cells(move_cells, COL_MOVE)
		_show_cells(attack_cells, COL_ATTACK)
	elif state == State.PLAYER_ACTION:
		_show_cells(attack_cells, COL_ATTACK)


func _do_tactic(u: BattleUnit, kind: String, c: Vector2i) -> void:
	tactic = ""
	state = State.BUSY
	_clear_highlights()
	u.face_cell(grid, c)
	u.play("attack")
	if u.block:
		u.block.thrust()
	if kind in ONCE:
		u.set_meta("used_" + kind, true)
	await tactics.cast(kind, c, u.position + Vector3(0, 0.7, 0), u)
	Morale.on_tactic(self, u, kind, c)                 # 고무: 사기 진작
	_score().cast_end(u, kind)
	dmg_src = {}
	await get_tree().create_timer(0.5).timeout
	if _check_end():
		return
	await _death_events()
	_finish_unit(u)


# ---------------------------------------------------------------- strikes (charge, volley, impact)

var _slowmo := 1.0                  # 미리보기가 느리게 찍을 때


## a 가 t 를 한 번 친다: 근접은 달려들고 원거리는 일제사격. 맞는 순간 잠깐 멈추고 밀려난다.
func _strike(a: BattleUnit, t: BattleUnit, dmg: int, power: float, crit := false) -> void:
	var home := a.position
	var dir := (t.position - a.position)
	dir.y = 0.0
	dir = dir.normalized()
	var melee := BattleGrid.manhattan(a.cell, t.cell) == 1
	if melee:
		await a.charge(t.position, power)
	elif a.troop == "strategist":
		a.play("attack")
		if a.block:
			a.block.thrust()
		Sfx.play("cast")
		await Fx.stratagem(self, a.position + Vector3(0, 0.7, 0), t.position)
	else:
		a.play("attack")
		var from: Array[Vector3] = [a.position + Vector3(0, 0.6, 0)]
		if a.block:
			a.block.draw_bows()
			from.append_array(a.block.soldier_points())
		await get_tree().create_timer(0.22).timeout
		Sfx.play("bow")
		await Fx.volley(self, from, t.position + Vector3(0, 0.15, 0), 9 if TroopBlock.base_kind(a.troop) == "bow" else 6)
	var heavy := (1.25 if TroopBlock.base_kind(a.troop) == "cavalry" and melee else 1.0) * power * (1.4 if crit else 1.0)
	if dmg > 0:
		var horse := TroopBlock.base_kind(a.troop) == "cavalry"
		Sfx.play("crit" if crit else "hit_heavy" if melee and horse else "hit" if melee or a.troop == "strategist" else "arrow")
	Fx.impact(self, t.position + Vector3(0, 0.35, 0) - dir * 0.2, dir, heavy * 0.6)
	if melee or crit:
		FxSkill.slash(self, t.position + Vector3(0, 0.45, 0), dir, _cam, crit)
	if crit:
		t.shout("필살!", Color(1.0, 0.35, 0.2))
	t.knockback(dir, 0.14 * heavy)
	dmg = BattleExt.pre_hit(self, a, t, dmg)           # 회피 (특성·장비)
	var cap := Capture.check(self, a, t, dmg)          # 포획: 15% 이하로 몰린 적장 (scripts/capture.gd)
	if cap:
		dmg = clampi(dmg, 0, t.hp - 1)
	if blog: blog.strike(a, t, dmg, power, crit, cap)
	dmg_src = {"by": a, "kind": "attack"}
	t.take_damage(dmg)
	dmg_src = {}
	if cap and t.hp > 0:
		Capture.take(self, a, t)
	await _hitstop(0.075 * heavy)
	if melee:
		await a.recover(home)


func _hitstop(sec: float) -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(sec / _slowmo, true, false, true).timeout
	Engine.time_scale = _slowmo


# ---------------------------------------------------------------- events (ambush, widening field)

## A player unit stepped somewhere: fire the first untriggered event whose trigger rect holds it.
## Returns true if one fired (the unit's action ends there - it was ambushed).
func _check_events(u: BattleUnit) -> bool:
	for i in grid.events.size():
		if _events_done.has(i):
			continue
		var ev: Dictionary = grid.events[i]
		if not ev.has("trigger"):                # 턴·전사 이벤트는 _turn_events·_death_events 가 부른다
			continue
		var t: Array = ev["trigger"]
		if u.cell.x < int(t[0]) or u.cell.y < int(t[1]) or u.cell.x > int(t[2]) or u.cell.y > int(t[3]):
			continue
		_events_done[i] = true
		await _run_event(ev)
		return true
	return false


## Events with "turn": N fire at the start of round N (reinforcements on a schedule), in map order;
## events with "when" fire at the start of the first round that meets the condition (EnemyAI.cond).
func _turn_events() -> void:
	await _death_events()                         # 불·상태 이상으로 쓰러졌을 때
	for i in grid.events.size():
		var ev: Dictionary = grid.events[i]
		if _events_done.has(i) or ev.has("trigger") or not (ev.has("turn") or ev.has("when")) or turn < int(ev.get("turn", 0)):
			continue
		if ev.has("when") and not _enemy_ai().cond(ev["when"], {}):
			continue
		_events_done[i] = true
		await _run_event(ev)


## Events with "unit_dead": id fire once that unit has fallen (after the blow that felled it).
func _death_events() -> void:
	for i in grid.events.size():
		var ev: Dictionary = grid.events[i]
		if _events_done.has(i) or not ev.has("unit_dead"):
			continue
		var d := _unit_by_id(String(ev["unit_dead"]))
		if d == null or d.hp > 0:
			continue
		_events_done[i] = true
		await _run_event(ev)


func _run_event(ev: Dictionary) -> void:
	if blog: blog.event(ev)
	state = State.BUSY
	_clear_highlights()
	for f in ev.get("comics", []):                # 전투 중 만화 (이미 본 것은 건너뛴다)
		await ComicBookViewer.play(self, String(f))
	if ev.has("objective"):                       # 목표가 바뀐다
		grid.objective = String(ev["objective"])
		hud.refresh_goal()
		_new_goal = true                          # 다음 '제 N 턴' 띠에 새 목표를 알린다
	for gid in ev.get("orders", {}):              # 이야기의 고비: 적 그룹이 명령을 바꾼다
		_enemy_ai().give_order(String(gid), ev["orders"][gid])
	if ev.has("open_gate"):
		var gc := Vector2i(int(ev["open_gate"][0]), int(ev["open_gate"][1]))
		if grid.gates.has(gc):
			_break_gate(gc, true)
	_set_msg(String(ev.get("message", "")))
	for c in ev.get("ignite", []):                # 계책의 불: 그 칸들에 한꺼번에
		land.ignite(Vector2i(int(c[0]), int(c[1])), true)
	if ev.has("ignite"):
		await land.flare(land.fire.keys(), int(BattleLand.tinder_num("burst", 2)))
	if ev.has("reveal"):
		var r: Array = ev["reveal"]
		grid.active = Rect2i(int(r[0]), int(r[1]), int(r[2]) - int(r[0]) + 1, int(r[3]) - int(r[1]) + 1)
		if _streamer:
			_streamer.reveal(grid.active)
	if ev.has("look") and (ev.has("reveal") or ev.has("unit_dead") or ev.has("when")):
		var lk: Array = ev["look"]
		var tw := create_tween()
		tw.tween_property(_pivot, "position", grid.world_pos(Vector2i(int(lk[0]), int(lk[1]))) * Vector3(1, 0, 1), 1.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var zr := float(ev.get("zoom", 0.0))
		if zr > 0.0:
			_zoom = clampf(zr, 8.0, _zoom_max)
	for id in ev.get("spawn", []):
		if not _reserve.has(String(id)):
			continue
		var d: Dictionary = Growth.apply(_reserve[String(id)], _roster())
		_reserve.erase(String(id))
		var at := _free_near(Vector2i(int(d["tile"][0]), int(d["tile"][1])))
		d["tile"] = [at.x, at.y]
		var nu := BattleUnit.new()
		add_child(nu)
		nu.setup(d, _unit_model(d), _unit_outline)
		TroopRules.apply_unit(nu, d)
		BattleExt.unit_built(self, nu)
		nu.position = grid.world_pos(nu.cell) + Vector3(0, -0.6, 0)
		nu.died.connect(_on_unit_died)
		nu.hurt.connect(_on_unit_hurt)
		units.append(nu)
		var tw2 := create_tween()
		tw2.tween_interval(randf() * 0.6)
		tw2.tween_property(nu, "position", grid.world_pos(nu.cell), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(2.4).timeout
	_refresh_ui()


## c 가 비어 있으면 c, 누가 서 있으면 걸어 닿는 가장 가까운 빈칸.
func _free_near(c: Vector2i) -> Vector2i:
	var seen := {c: true}
	var q: Array[Vector2i] = [c]
	while not q.is_empty():
		var x: Vector2i = q.pop_front()
		if _unit_at(x) == null:
			return x
		for d in BattleGrid.DIRS:
			if not seen.has(x + d) and grid.passable(x + d) and grid.can_step(x, x + d):
				seen[x + d] = true
				q.append(x + d)
	return c


# ---------------------------------------------------------------- 화공 (fire attack)

func _ignite_attack(a: BattleUnit, c: Vector2i) -> void:
	state = State.BUSY
	_clear_highlights()
	a.face_cell(grid, c)
	await a.attack_anim()
	land.ignite(c)
	_set_msg("%s이(가) 배에 불을 지른다! 연환으로 묶인 배들로 불이 번진다" % a.display_name)
	await get_tree().create_timer(0.6).timeout
	_finish_unit(a)


# ---------------------------------------------------------------- enemy turn

func _end_player_turn() -> void:
	if state == State.GAME_OVER:
		return
	if selected:
		selected.set_selected(false)
		selected = null
	_clear_highlights()
	state = State.BUSY
	_phase_player = false
	_refresh_ui()
	hud.phase("적군의 차례", "", false)
	await get_tree().create_timer(0.6).timeout
	BattleExt.enemy_phase(self)                        # 사기: 적 차례 시작
	for e in units.duplicate():
		if e.hp <= 0 or e.side != "enemy":
			continue
		await _enemy_act(e)
		if _check_end():
			return
	shut_gates()
	turn += 1
	var surv := _survived()
	if surv != "":
		_game_over(surv, true)
		return
	await _nature.round_start(turn)
	if _check_end():
		return
	if turn_limit > 0 and turn > turn_limit:
		_game_over(String(grid.rules.get("timeout_text", "시간 초과 — 적 원군이 도착해 작전 실패")))
		return
	await land.fire_phase()
	if _check_end():
		return
	land.wind.round_end(turn)                          # 불이 번진 뒤에 바뀐다: 화면의 바람이 늘 이번 라운드의 불을 민다
	await _turn_events()
	if _check_end():
		return
	for u in units:
		u.set_acted(false)
		u.set_meta("moved_last", int(u.get_meta("moved", 0)))
		u.set_meta("moved", 0)
	for line in TroopRules.round_start(self):         # 수송대 보급·치유 특성
		_set_msg(line)
	await BattleExt.player_phase(self)                # 사기 (명장: 와해한 아군은 달아나 이번 차례 통제 불능)
	if _check_end():
		return
	_phase_player = true
	state = State.PLAYER_SELECT
	var rest := turn_limit - turn + 1
	var sub := "남은 턴 %d" % rest if turn_limit > 0 and rest <= 3 else ""
	if _new_goal:
		_new_goal = false
		sub = "새 목표 — %s" % BattleHud.goals(String(grid.objective))[0] + ("  ·  " + sub if sub != "" else "")
	hud.phase("제 %d 턴" % turn, sub, true)
	_refresh_ui()


func _wind_changed() -> void:
	land.wind_changed()
	if _nature:
		_nature.wind_fx()
	if hud and hud.wind_v:
		hud.wind_v.refresh()


func _exit_tree() -> void:
	Sfx.quiet()


var _ai: EnemyAI
var _new_goal := false             # 이벤트가 목표를 바꿨다 — 다음 차례 띠에 알린다


func _enemy_ai() -> EnemyAI:
	if _ai == null:
		_ai = EnemyAI.new(self)
	return _ai


## 적 한 부대의 차례 (scripts/enemy_ai.gd, docs/적AI.md). --ai=legacy 는 가까운 적에게 달려드는 비교용 AI.
func _enemy_act(e: BattleUnit) -> void:
	if not units.any(func(x): return x.hp > 0 and x.side == "player"):
		return
	if Morale.is_routed(e):                            # 와해: 가장자리로 달아난다 (scripts/morale.gd)
		await Morale.flee(self, e)
		return
	if await BattleExt.status_act(self, e):            # 기절·혼란·도발 (scripts/status.gd)
		return
	if String(_args.get("ai", "")) == "legacy":
		await auto.legacy_enemy(e)
		return
	await _enemy_ai().act(e)


# ---------------------------------------------------------------- end + misc

var score: BattleScore             # 전투 점수 (scripts/battle_score.gd)
var dmg_src := {}                  # 지금 피해를 주는 쪽


func _score() -> BattleScore:
	if score == null:
		score = BattleScore.new(self)
	return score


func _on_unit_hurt(u: BattleUnit, amount: int) -> void:
	if blog: blog.hurt(u, amount, dmg_src)
	BattleExt.hurt(self, u, amount)                  # 사기 (scripts/morale.gd)
	_score().hurt(u, amount, dmg_src)


func _show_scoreboard() -> void:
	if _ui_layer == null or score == null:
		return
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.91, 0.82, 0.94)
	sb.border_color = Color(0.25, 0.2, 0.15)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(12)
	pc.add_theme_stylebox_override("panel", sb)
	pc.anchor_left = 1.0
	pc.anchor_right = 1.0
	pc.offset_left = -470
	pc.offset_right = -16
	pc.offset_top = 90
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.custom_minimum_size = Vector2(440, 0)
	rt.add_theme_color_override("default_color", Color(0.12, 0.1, 0.08))
	rt.text = "[b]전공[/b]\n" + score.board_text()
	pc.add_child(rt)
	_ui_layer.add_child(pc)


func _on_unit_died(u: BattleUnit) -> void:
	if blog: blog.died(u, dmg_src)
	BattleExt.died(self, u)                          # 사기: 지휘관·곁의 아군 전사
	get_tree().create_timer(0.35).timeout.connect(func(): FxSkill.rout(self, u.position))
	_refresh_ui()


## 맵 rules 의 win·lose 를 본다. 조건의 종류는 docs/전투맵.md 「승패」.
func _check_end() -> bool:
	var R: Dictionary = grid.rules
	var lose: Array = R.get("lose", [{"type": "dead", "ids": [String(R.get("commander", "caocao"))]}])
	for c in lose:
		match String(c.get("type", "")):
			"dead":
				for id in c.get("ids", []):
					var u := _unit_by_id(String(id))
					if u and u.hp <= 0:
						_game_over(String(c.get("text", "패배 — %s이(가) 쓰러졌다" % u.display_name)))
						return true
			"enemy_reach":
				for x in units:
					if x.side == "enemy" and x.hp > 0 and _in_rect(x.cell, c["rect"]):
						_game_over(String(c.get("text", "패배 — 적이 방어선을 돌파했다")))
						return true
	var win: Array = R.get("win", [{"type": "boss"}, {"type": "rout"}])
	for c in win:
		var ok := false
		match String(c.get("type", "")):
			"boss":
				ok = units.any(func(x): return x.is_boss and x.hp <= 0)
			"rout":
				ok = not units.any(func(x): return x.side == "enemy" and x.hp > 0) and _reserve.is_empty()
			"defeat":
				ok = true
				for id in c.get("ids", []):
					var u := _unit_by_id(String(id))
					ok = ok and (u == null and not _reserve.has(String(id)) or u != null and u.hp <= 0)
			"reach":
				var ids: Array = c.get("ids", [])
				var rect: Array = c["rect"]
				for x in units:
					if x.side == "player" and x.hp > 0 and (ids.is_empty() or ids.has(x.id)) and _in_rect(x.cell, rect):
						ok = true
		if ok:
			_game_over(String(c.get("text", R.get("win_text", "승리!"))), true)
			return true
	return false


## A survive condition is met when the turn counter has just passed its turn count; returns its text
## ("" = not yet).
func _survived() -> String:
	for c in grid.rules.get("win", []):
		if String(c.get("type", "")) == "survive" and turn > int(c["turns"]):
			return String(c.get("text", grid.rules.get("win_text", "승리! 끝까지 버텨냈다")))
	return ""


func _unit_by_id(id: String) -> BattleUnit:
	for u in units:
		if u.id == id:
			return u
	return null


static func _in_rect(c: Vector2i, r: Array) -> bool:
	return c.x >= int(r[0]) and c.y >= int(r[1]) and c.x <= int(r[2]) and c.y <= int(r[3])


func _game_over(t: String, won := false) -> void:
	if state == State.GAME_OVER:
		return
	if _args.has("autoplay"):
		var alive := func(side: String) -> String:
			var a := units.filter(func(x): return x.side == side and x.hp > 0)
			return "%d/%d" % [a.size(), units.filter(func(x): return x.side == side).size()]
		print("[BATTLE] %s 끝: %s — 턴 %d, 아군 %s 생존, 적 %s 생존 — %s" % [grid.map_name, "승리" if won else "패배", turn, alive.call("player"), alive.call("enemy"), t])
		print("[SCORE] ", JSON.stringify(_score().summary()))
		_save_shot(String(_args.get("wshot", "user://sim.png")).get_basename() + "_end_%s.png" % String(map_path.get_file().get_basename()))
	t = BattleExt.game_over(self, t, won)              # 포획·와해 줄 ([CAPTURE] 로그, 캠페인 등용 대기)
	# 육성 기록: 이번 전투의 경험치를 명부에 쌓는다 (지더라도 쌓인다 — 다시 도전할 힘)
	var ros := _roster()
	if not ros.is_empty():
		var glog := Growth.record(units, ros, won)
		var ups: Array[String] = []
		for g in glog:
			if int(g[2]) > int(g[1]):
				ups.append("%s Lv%d" % [g[0], g[2]])
			if int(g[4]) > int(g[3]):
				ups.append("%s %d단계" % [g[0], g[4]])
		if not ups.is_empty():
			t += "  ·  성장: " + ", ".join(ups)
		var cpn := get_node_or_null("/root/Campaign")
		if cpn and cpn.active:
			cpn.last_growth = glog
		if _args.has("roster_out"):
			var f := FileAccess.open(String(_args["roster_out"]), FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify({"roster": ros}, " "))
		if _args.has("autoplay"):
			print("[GROWTH] ", JSON.stringify(glog))
	var campaign := get_node_or_null("/root/Campaign")
	var in_c: bool = campaign != null and campaign.active
	state = State.GAME_OVER
	_clear_highlights()
	_ui_end.disabled = true
	card.panel.visible = false
	if BattleHud.fancy():
		await get_tree().create_timer(0.7).timeout       # 마지막 일격이 보이고 나서
		if in_c:
			hud.result(won, t, score, func(): campaign.battle_over(won, 0.0),
				Callable() if won else func(): campaign.retry())
		else:
			hud.result(won, t, score, func(): InkWipe.go(get_tree(), "res://scenes/title.tscn"),
				Callable() if won else func(): InkWipe.go(get_tree(), scene_file_path, grid.map_name))
	else:
		_set_msg(t)
		_show_scoreboard()
		if in_c and not _args.has("shot"):
			campaign.battle_over(won)            # back to the world map after a pause
	if blog: blog.end(t, won)


func _save_shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":      # 헤드리스 시뮬레이션: 화면이 없다
		return
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)


