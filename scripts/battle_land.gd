class_name BattleLand extends RefCounted
## 싸움터에 남는 흔적: 불(큰불 → 잦아드는 불 → 재), 물바다와 진흙, 돌무더기. 규칙은 docs/전투맵.md.

## 큰불은 FIRE_BIG 턴 동안 길을 막고 번진다. FIRE_LIFE 턴이 지나면 재가 되어 평지와 같다.
const FIRE_BIG := 2
const FIRE_LIFE := 4
## 큰불이 되는 것은 땔감이 많은 곳(숲·덤불·갈대·밭·진영·배)뿐이다. 풀밭 같은 일반 지형은 작은 불로 시작해
## 길을 막지도 번지지도 않고 곧 꺼진다 (data/rules/battlefield.json fire).

var wind_on := false               # 동남풍이 불기 시작했다 (적벽)
var fire := {}                     # 칸 -> 붙은 뒤 지난 턴
var gen := {}                      # 칸 -> 처음 붙은 불에서 몇 걸음 번져 왔나 (한도: spread_limit)
var burnt := {}
var flood := {}                    # 칸 -> 잠긴 뒤 지난 턴
var mud := {}
var rubble := {}
var scorch := {}                   # 벼락 자국
var smoulder := {}                 # 칸 -> [흰 연기, 남은 턴]
var fire_nodes := {}
var _burn_img: Image
var _burn_tex: ImageTexture

var battle: Battle
var wind := Wind.new()


func _init(b: Battle) -> void:
	battle = b


func cell_of(p: Vector3) -> Vector2i:
	var q := (p - battle.grid.origin) / battle.grid.tile_size
	return Vector2i(int(floor(q.x)), int(floor(q.z)))


## Wet ground for 낙뢰: floodwater, mud, or right at the water's edge (or in it).
func is_wet(c: Vector2i) -> bool:
	if not battle.grid.in_bounds(c):
		return false
	if flood.has(c) or mud.has(c) or is_water(c) or (battle._nature and battle._nature.deluge.has(c)):
		return true
	for d in BattleGrid.DIRS:
		if is_water(c + d):
			return true
	return false


func is_water(c: Vector2i) -> bool:
	return battle.grid.in_bounds(c) and String(battle.grid.tile(c)["type"]) in ["river", "sea", "moat"]


func near_water(c: Vector2i, r := 3) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := 1 << 20
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var n := c + Vector2i(dx, dy)
			if absi(dx) + absi(dy) <= r and is_water(n) and absi(dx) + absi(dy) < bd:
				bd = absi(dx) + absi(dy)
				best = n
	return best


func leave_rubble(c: Vector2i) -> void:
	if rubble.has(c):
		return
	rubble[c] = true
	var tl := battle.grid.tile(c)
	tl["cost"] = int(tl["cost"]) + 1                          # rough going
	tl["defense"] = minf(float(tl["defense"]) + 0.1, 0.5)     # but some cover
	var rr := RandomNumberGenerator.new()
	rr.seed = c.x * 7919 + c.y * 104729
	for i in rr.randi_range(2, 4):
		var rock := MeshMerge.instance(MapLayers.FIELD_DIR + "rock_small.glb")
		var p := battle.grid.world_pos(c) + Vector3(rr.randf_range(-0.35, 0.35), 0, rr.randf_range(-0.35, 0.35))
		p.y = InkTerrain.height_at(battle.grid, p.x, p.z) - 0.03
		rock.position = p
		rock.rotation.y = rr.randf() * TAU
		rock.scale = Vector3.ONE * rr.randf_range(1.4, 2.6)
		battle.add_child(rock)
		Toon.apply(rock, battle._unit_outline)
	for n in battle.get_tree().get_nodes_in_group("dressing"):   # trees in the path are knocked over
		if cell_of((n as Node3D).global_position) == c:
			var tw := (n as Node3D).create_tween()
			tw.tween_property(n, "rotation:z", rr.randf_range(1.1, 1.4) * (1 if rr.randf() < 0.5 else -1), 0.4).set_ease(Tween.EASE_IN)


## Burnt-out land: ash ground, charred stumps, and a thicket or forest loses its cover.
func _burn_out(c: Vector2i) -> void:
	var tl := battle.grid.tile(c)
	var was := String(tl["type"])
	var rb := battle.grid.range_bonus(c)                              # a burnt knoll is still high ground
	tl["type"] = "ash"
	if rb > 0:
		tl["range_bonus"] = rb
	tl["cost"] = 1
	tl["defense"] = 0.0
	if was == "thicket" and tl["structures"].is_empty():
		tl["pass"] = true                                     # the burnt thicket can be crossed
	for n in battle.get_tree().get_nodes_in_group("dressing"):
		if cell_of((n as Node3D).global_position) == c:
			if n is SpriteBase3D:
				(n as SpriteBase3D).modulate = Color(0.22, 0.2, 0.18)
			(n as Node3D).scale *= Vector3(0.85, 0.6, 0.85)


## Floodwater stands two turns, then drains and leaves mud (slow going for the rest of the battle).
func _flood_phase() -> void:
	if flood.is_empty():
		return
	for c in flood.keys():
		flood[c] += 1
		if flood[c] >= 2:
			flood.erase(c)
			battle.grid.tile(c)["cost"] = int(battle.grid.tile(c)["cost"]) - 2
			if not mud.has(c):
				mud[c] = true
				battle.grid.tile(c)["cost"] = int(battle.grid.tile(c)["cost"]) + 1
	update_map()


## Paint the fire / ash state into the global burn map the terrain shader reads.
## r 그을림, g 불빛, b 물, a 0.5 = 진창 / 1 = 낙석. 불과 재는 a 를 0 으로 둔다.
func update_map() -> void:
	Sfx.ambience("fire", not fire.is_empty())
	if _burn_img == null:
		_burn_img = Image.create(battle.grid.cols, battle.grid.rows, false, Image.FORMAT_RGBA8)
		_burn_tex = ImageTexture.create_from_image(_burn_img)
		var o := battle.grid.world_pos(Vector2i.ZERO)
		RenderingServer.global_shader_parameter_set("burn_rect", Vector4(o.x - 0.5, o.z - 0.5, battle.grid.cols, battle.grid.rows))
		RenderingServer.global_shader_parameter_set("burn_map", _burn_tex)
	_burn_img.fill(Color(0, 0, 0, 0))
	for c in burnt:
		_burn_img.set_pixel(c.x, c.y, Color(1, 0, 0, 0))
	for c in fire:
		var px := _burn_img.get_pixel(c.x, c.y)
		_burn_img.set_pixel(c.x, c.y, Color(px.r, 1.0 if is_big(c) else 0.42, 0, 0))
	for c in scorch:
		var px := _burn_img.get_pixel(c.x, c.y)
		_burn_img.set_pixel(c.x, c.y, Color(maxf(px.r, 0.6), px.g, px.b, px.a))
	for c in mud:
		var px := _burn_img.get_pixel(c.x, c.y)
		_burn_img.set_pixel(c.x, c.y, Color(px.r, px.g, px.b, 0.5))
	for c in rubble:
		var px := _burn_img.get_pixel(c.x, c.y)
		_burn_img.set_pixel(c.x, c.y, Color(px.r, px.g, px.b, 1.0))
	for c in flood:
		var px := _burn_img.get_pixel(c.x, c.y)
		_burn_img.set_pixel(c.x, c.y, Color(px.r, 0, 1, maxf(px.a, 0.01)))
	if battle._nature:
		for c in battle._nature.deluge:                  # 홍수에 잠긴 칸
			var px := _burn_img.get_pixel(c.x, c.y)
			_burn_img.set_pixel(c.x, c.y, Color(px.r, 0, 1, maxf(px.a, 0.01)))
		for c in battle._nature.eaten:                   # 메뚜기가 휩쓴 밭: 누렇게 그을린 듯
			var px := _burn_img.get_pixel(c.x, c.y)
			_burn_img.set_pixel(c.x, c.y, Color(maxf(px.r, 0.35), px.g, px.b, px.a))
	_burn_tex.update(_burn_img)


## Ash flakes and a thin smoke thread rising from a burnt-out cell.
func _ash_flakes(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	p.amount = 5
	p.lifetime = 4.0
	p.preprocess = 2.0
	p.position = pos + Vector3(0, 0.1, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.4, 0.05, 0.4)
	p.direction = Vector3(0, 1, 0)
	p.spread = 30.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.2
	p.gravity = Vector3(0.08, 0.06, 0.05)
	p.angular_velocity_min = -90.0
	p.angular_velocity_max = 90.0
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.35, 0.33, 0.31, 0.0), Color(0.55, 0.53, 0.5, 0.8), Color(0.7, 0.68, 0.64, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	p.color_ramp = ramp
	battle.add_child(p)


func burn_chance(c: Vector2i) -> float:
	var k: float = battle._nature.burn_mult() if battle._nature else 1.0
	return float(battle.grid.terrain_types[battle.grid.tile(c)["type"]].get("burn", 0.0)) * k


## 칸 c 에 큰불이 붙을 만큼 땔감이 있나.
func rich(c: Vector2i) -> bool:
	var t: Dictionary = battle.grid.tile(c)
	return t.has("flammable") or float(battle.grid.terrain_types[t["type"]].get("burn", 0.0)) >= RulesData.num("battlefield", "fire.big_burn", 0.5)


## 마른 갈대밭처럼 평소에는 보통 땅이지만 불이 닿으면 확 타오르는 칸 (terrain_types.json tinder).
func is_tinder(c: Vector2i) -> bool:
	return battle.grid.in_bounds(c) and bool(battle.grid.terrain_types[battle.grid.tile(c)["type"]].get("tinder", false))


static func tinder_num(k: String, d: float) -> float:
	return RulesData.num("battlefield", "fire.tinder." + k, d)


## 비나 태풍에 젖으면 갈대도 화약처럼 타지는 않는다.
func _tinder_dry() -> bool:
	return battle._nature == null or battle._nature.burn_mult() >= 1.0


func _can_flare(c: Vector2i) -> bool:
	return is_tinder(c) and not fire.has(c) and not burnt.has(c) and not flood.has(c) and not mud.has(c)


## from 의 갈대 불이 한 걸음에 닿는 갈대 칸: 이웃 칸과, 좁은 길(gap 칸까지) 너머.
func _tinder_next(from: Vector2i) -> Array:
	var out := []
	for d in BattleGrid.DIRS:
		for k in range(1, int(tinder_num("gap", 2)) + 2):
			var n: Vector2i = from + d * k
			if not battle.grid.in_bounds(n):
				break
			if is_tinder(n):
				if _can_flare(n):
					out.append(n)
				break
			if not battle.grid.tile(n)["pass"] or is_water(n):
				break
	return out


## 양쪽 갈대가 다 타는 좁은 길에도 불똥이 쏟아진다. 작은 불이라 지날 수는 있지만 그 안의 부대는 데인다.
func _light_lanes() -> void:
	var gap := int(tinder_num("gap", 2))
	for c in fire.keys():
		if not is_tinder(c) or not is_big(c):
			continue
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var between := []
			for k in range(1, gap + 2):
				var n: Vector2i = c + d * k
				if not battle.grid.in_bounds(n) or not battle.grid.tile(n)["pass"] or is_water(n):
					break
				if is_tinder(n):
					if is_big(n):
						for r in between:
							if not fire.has(r):
								ignite(r, true, 99)
					break
				between.append(n)


## 갈대밭이 확 타오른다: cells 에서 steps 걸음 안의 갈대가 한꺼번에 붙고, 그 안의 부대는 그 자리에서 데인다.
func flare(cells: Array, steps: int) -> int:
	if not _tinder_dry():
		return 0
	var front := cells.filter(func(c): return is_tinder(c) and is_big(c))
	var caught := front.filter(func(c): return int(fire[c]) == 0)
	var lit := 0
	for k in steps:
		var next := []
		for c in front:
			for n in _tinder_next(c):
				if not fire.has(n):
					ignite(n, false, int(gen.get(c, 0)) + 1)
					next.append(n)
		if next.is_empty():
			break
		lit += next.size()
		caught += next
		front = next
		if battle.is_inside_tree():
			await battle.get_tree().create_timer(0.12).timeout
	_light_lanes()
	if caught.size() > 0:
		_engulf(caught)
		update_map()
	return lit


## 새로 붙은 불의 나이: 일반 지형은 큰불 단계를 건너뛴다.
func first_age(c: Vector2i) -> int:
	if rich(c):
		return 0
	return clampi(FIRE_LIFE - int(RulesData.num("battlefield", "fire.plain_life", 1)), FIRE_BIG, FIRE_LIFE - 1)


## 칸 c 의 큰불이 이웃 d 쪽으로 번질 확률 (지형·날씨·바람).
func catch_chance(c: Vector2i, d: Vector2i) -> float:
	var n := c + d
	var left := spread_limit(c) - int(gen.get(c, 0))
	if left <= 0:
		return 0.0                                     # 불길이 다했다: 여기서 더 번지지 않는다
	if battle.grid.tile(n).has("flammable") and battle.grid.tile(c).has("flammable"):
		return 1.0 if wind.strength() == 0 or wind.to().x * d.x + wind.to().y * d.y >= 0 else float(battle.grid.rules.get("chain_fire", Wind.num("ship_up", 0.5)))
	return minf(0.95, burn_chance(n) * Wind.num("spread", 0.35) * wind.mult(d))


## 칸 c 의 불이 처음 붙은 자리에서 번져 갈 수 있는 걸음 수 (바람이 셀수록 멀리, 묶인 배는 따로).
func spread_limit(c: Vector2i) -> int:
	if battle.grid.tile(c).has("flammable"):
		return int(Wind.num("reach.ship", 12))
	return int(Wind.num("reach." + ["calm", "weak", "strong"][wind.strength()], [3, 4, 5][wind.strength()]))


## 다음 불의 차례에 칸 c 로 불이 번져 올 확률 (AI 가 피한다).
func fire_risk(c: Vector2i) -> float:
	if fire.is_empty() or fire.has(c) or burnt.has(c) or flood.has(c) or mud.has(c):
		return 0.0
	if is_tinder(c) and _tinder_dry():                # 불붙은 갈대밭: 몇 칸 떨어져 있어도 다음 차례면 삼킨다
		var far := int(tinder_num("steps", 3)) + 1
		for f in fire:
			if is_tinder(f) and is_big(f) and BattleGrid.manhattan(f, c) <= far:
				return 1.0
	var safe := 1.0
	for d in BattleGrid.DIRS:
		if is_big(c - d):
			safe *= 1.0 - catch_chance(c - d, d)
	return 1.0 - safe


## 불꽃·연기가 바람에 눕는다.
func _lean(n: Node3D) -> void:
	var push: Vector3 = Vector3(wind.to().x, 0, wind.to().y).normalized() * float([0.0, 0.7, 1.7][wind.strength()])
	for p in n.find_children("*", "CPUParticles3D", true, false):
		if not p.has_meta("g0"):
			p.set_meta("g0", (p as CPUParticles3D).gravity)
		(p as CPUParticles3D).gravity = p.get_meta("g0") + push


func wind_changed() -> void:
	for c in fire_nodes:
		_lean(fire_nodes[c])


func is_big(c: Vector2i) -> bool:
	return fire.has(c) and int(fire[c]) < FIRE_BIG


## Big fires are walls: nobody moves into or through them.
func walls(blocked: Dictionary) -> Dictionary:
	var out := blocked.duplicate()
	for c in fire:
		if is_big(c):
			out[c] = true
	return out


func ignite(c: Vector2i, force := false, steps := 0) -> void:
	if flood.has(c) and force:
		FxSkill.steam(battle, battle.grid.world_pos(c))                         # 조합: 물바다에 불 → 김만 오른다
		return
	if fire.has(c) or burnt.has(c) or flood.has(c) or mud.has(c):
		return
	var ship := battle.grid.tile(c).has("flammable")
	if not ship and burn_chance(c) <= 0.0 and not (force and battle.grid.tile(c)["pass"] and not is_water(c)):
		return
	fire[c] = first_age(c)
	gen[c] = steps
	var fn := FxSkill.cell_fire(3 if is_big(c) and is_tinder(c) else 2 if is_big(c) else 1)
	Sfx.play("ignite")
	fn.position = battle.grid.world_pos(c) + (Vector3(0, float(battle.grid.tile(c)["h"]), 0) if ship else Vector3.ZERO)
	battle.add_child(fn)
	fire_nodes[c] = fn
	_lean(fn)
	if ship:
		_tint_struct(int(battle.grid.tile(c)["flammable"]), Color(0.45, 0.10, 0.02, 0.35))
	update_map()


## Put out the fire on a cell (rain, typhoon, flood): a hiss of steam, the ground is left burnt.
func douse(c: Vector2i) -> void:
	if not fire.has(c):
		return
	fire.erase(c)
	if fire_nodes.has(c):
		(fire_nodes[c] as Node3D).queue_free()
		fire_nodes.erase(c)
	FxSkill.steam(battle, battle.grid.world_pos(c))
	update_map()


## Once the south-east wind rises the fire ships drift into the fleet; then fire spreads
## along the chained ships one ring a turn, burns whoever stands in it and burns out.
func fire_phase() -> void:
	var wt := int(battle.grid.rules.get("wind_turn", 0))
	if wt > 0 and not wind_on and battle.turn >= wt:
		wind_on = true
		wind.set_now("SE", 2, true)
		battle._set_msg("동남풍이 분다! 화선들이 연환선으로 돌진한다")
		for i in battle.grid.structures.size():
			var s: Dictionary = battle.grid.structures[i]
			if not battle.grid.structure_kinds[s["kind"]].get("fire_ship", false):
				continue
			var fc := Vector2i(int(s["cell"][0]), int(s["cell"][1]))
			_ship_fire(battle.grid.world_pos(fc) + Vector3(0, 0.1, 0))
			var rr := int(battle.grid.rules.get("fire_ship_reach", 2))      # 고육계: 더 깊이 파고든다
			for dy in range(-rr, rr + 1):
				for dx in range(-rr, rr + 1):
					var c := fc + Vector2i(dx, dy)
					if absi(dx) + absi(dy) <= rr and battle.grid.in_bounds(c):
						ignite(c)
		_engulf(fire.keys())
		battle._refresh_ui()
		await battle.get_tree().create_timer(1.4).timeout
		return
	_flood_phase()
	for c in smoulder.keys():                # the white wisps over burnt ground thin out and go
		smoulder[c][1] -= 1
		if smoulder[c][1] <= 0:
			for p in (smoulder[c][0] as Node3D).find_children("*", "CPUParticles3D", true, false):
				(p as CPUParticles3D).emitting = false
			battle.get_tree().create_timer(3.5).timeout.connect((smoulder[c][0] as Node3D).queue_free)
			smoulder.erase(c)
	if fire.is_empty():
		return
	var reeds := fire.keys().filter(func(c): return is_tinder(c) and is_big(c))
	# burn units standing in the fire: caught in a blaze hurts badly, lingering in the embers wears you down
	var hurt := false
	battle.dmg_src = {"kind": "fire"}
	for u in battle.units.duplicate():
		if u.hp > 0 and fire.has(u.cell):
			u.take_damage(int((maxi(12, int(u.max_hp * 0.25)) if is_big(u.cell) else maxi(6, int(u.max_hp * 0.08))) * TroopRules.fire_mult(u)))
			hurt = true
	battle.dmg_src = {}
	# age, burn out, spread
	var spread := {}                                 # 칸 -> 번진 걸음 수
	for c in fire.keys():
		var was_big := is_big(c)
		fire[c] += 1
		if was_big and not is_big(c) and fire_nodes.has(c):
			fire_nodes[c] = _restage(fire_nodes[c], 1)     # the blaze dies down
		for d in BattleGrid.DIRS:
			if not was_big:
				break                                  # only a big fire spreads
			var n: Vector2i = c + d
			if not battle.grid.in_bounds(n) or fire.has(n) or burnt.has(n) or spread.has(n):
				continue
			var p := catch_chance(c, d)
			if p >= 1.0 or battle.rng.randf() < p:
				spread[n] = int(gen.get(c, 0)) + 1     # chained ships always catch (not against the wind); grass / forest by chance
		var em: Vector2i = c + wind.ember_step()
		if was_big and em != c and int(gen.get(c, 0)) + 2 <= spread_limit(c) and battle.grid.in_bounds(em) and not fire.has(em) and not burnt.has(em) and not spread.has(em):
			var eb := 0.4 if battle.grid.tile(em).has("flammable") else burn_chance(em)
			if battle.rng.randf() < eb * Wind.num("ember", 0.25):
				spread[em] = int(gen.get(c, 0)) + 2                      # 강풍: 불씨가 한 칸을 건너뛴다
		if fire[c] >= FIRE_LIFE:
			fire.erase(c)
			burnt[c] = true
			(fire_nodes[c] as Node3D).queue_free()
			fire_nodes.erase(c)
			battle.grid.tile(c)["defense"] = 0.0
			if battle.grid.tile(c).has("flammable"):
				_tint_struct(int(battle.grid.tile(c)["flammable"]), Color(0.05, 0.04, 0.03, 0.62), true)
			else:
				_burn_out(c)
			_ash_flakes(battle.grid.world_pos(c))
			smoulder[c] = [FxSkill.cell_fire(0), 2]
			smoulder[c][0].position = battle.grid.world_pos(c)
			battle.add_child(smoulder[c][0])
	if wind_on:                                  # 동남풍: 묶인 배에서는 한 턴에 여러 척을 건너 번진다
		var front: Array = spread.keys()
		for k in int(battle.grid.rules.get("chain_step", Wind.num("ship_steps", 2))) - 1:      # 연환계: 더 여러 척
			var next := []
			for c in front:
				for d in BattleGrid.DIRS:
					var n: Vector2i = c + d
					if not battle.grid.in_bounds(n) or not battle.grid.tile(n).has("flammable") or not battle.grid.tile(c).has("flammable") \
							or fire.has(n) or burnt.has(n) or spread.has(n) or int(spread[c]) >= spread_limit(c):
						continue
					if wind.to().x * d.x + wind.to().y * d.y >= 0 or float(battle.grid.rules.get("chain_fire", 0.0)) >= 1.0:
						spread[n] = int(spread[c]) + 1
						next.append(n)
			front = next
	for n in spread:
		ignite(n, false, int(spread[n]))
	if wind_on:
		_engulf(spread.keys())
	var swept := await flare(reeds + spread.keys(), int(tinder_num("steps", 3)))
	update_map()
	var big := 0
	for c in fire:
		if is_big(c):
			big += 1
	battle._set_msg(("불길이 연환선을 타고 번진다" if wind_on else "마른 갈대밭이 맹렬히 타오른다!" if swept > 0 else "불길이 번진다") + " (큰불 %d · 잦아드는 불 %d)" % [big, fire.size() - big])
	await battle.get_tree().create_timer(0.9 if hurt or swept > 0 or not spread.is_empty() else 0.1).timeout


## 연환선과 마른 갈대밭: 불길이 새로 덮친 칸의 부대는 그 자리에서 데인다 (사슬에 묶여 피할 틈이 없다).
## 이것이 없으면 다음 화재 판정 전에 모두 걸어 나가 아무도 타지 않는다.
func _engulf(cells: Array) -> void:
	battle.dmg_src = {"kind": "fire"}
	for u in battle.units.duplicate():
		if u.hp > 0 and cells.has(u.cell) and fire.has(u.cell) and (battle.grid.tile(u.cell).has("flammable") or is_tinder(u.cell)):
			u.take_damage(int(maxf(12.0, u.max_hp * (tinder_num("catch", 0.25) if is_tinder(u.cell) else Wind.num("ship_catch", 0.25))) * TroopRules.fire_mult(u)))
	battle.dmg_src = {}


func _tint_struct(i: int, col: Color, sink := false) -> void:
	var s: Dictionary = battle.grid.structures[i]
	var n := battle._structs.get_node_or_null("%s_%d_%d" % [s["kind"], int(s["cell"][0]), int(s["cell"][1])]) as Node3D
	if n == null:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as GeometryInstance3D).material_overlay = m
	if sink and not n.has_meta("sunk"):
		n.set_meta("sunk", true)
		n.position.y -= 0.12


## Swap a cell's fire for another stage (big → dying); the old one stops emitting and fades out.
func _restage(old: Node3D, stage: int) -> Node3D:
	var n := FxSkill.cell_fire(stage)
	n.position = old.position
	battle.add_child(n)
	_lean(n)
	for p in old.find_children("*", "CPUParticles3D", true, false):
		(p as CPUParticles3D).emitting = false
	var heat := old.get_node_or_null("heat")
	if heat:
		heat.queue_free()
	battle.get_tree().create_timer(3.0).timeout.connect(old.queue_free)
	return n


func _ship_fire(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	battle.add_child(root)
	# embers: bright sparks spiralling up out of the blaze
	var em := CPUParticles3D.new()
	var eq := QuadMesh.new()
	eq.size = Vector2(0.035, 0.035)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	emat.billboard_keep_scale = true
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	emat.vertex_color_use_as_albedo = true
	eq.material = emat
	em.mesh = eq
	em.amount = 14
	em.lifetime = 1.6
	em.preprocess = 1.0
	em.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	em.emission_box_extents = Vector3(0.4, 0.1, 0.4)
	em.direction = Vector3(0, 1, 0)
	em.spread = 25.0
	em.initial_velocity_min = 0.8
	em.initial_velocity_max = 1.6
	em.gravity = Vector3(-0.3, 0.4, -0.35)
	em.orbit_velocity_min = -0.3
	em.orbit_velocity_max = 0.3
	var er := Gradient.new()
	er.colors = PackedColorArray([Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.4, 0.08, 0.9), Color(0.6, 0.1, 0.02, 0.0)])
	er.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	em.color_ramp = er
	em.position.y = 0.3
	root.add_child(em)
	for smoke in [false, true]:
		var p := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.55, 0.55) if smoke else Vector2(0.32, 0.4)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		if not smoke:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var gt := GradientTexture2D.new()
		var gr := Gradient.new()
		gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		gt.gradient = gr
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		m.albedo_texture = gt
		q.material = m
		p.mesh = q
		p.amount = 10 if smoke else 22
		p.lifetime = 2.6 if smoke else 0.8
		p.preprocess = 1.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.35, 0.05, 0.35)
		p.direction = Vector3(0, 1, 0)
		p.spread = 15.0
		p.gravity = Vector3(-0.25, 0.6, -0.35) if smoke else Vector3(-0.1, 1.2, -0.15)
		p.initial_velocity_min = 0.3 if smoke else 0.5
		p.initial_velocity_max = 0.6 if smoke else 1.0
		p.scale_amount_min = 0.8
		p.scale_amount_max = 1.6 if smoke else 1.2
		var ramp := Gradient.new()
		if smoke:
			ramp.colors = PackedColorArray([Color(0.2, 0.18, 0.16, 0.0), Color(0.18, 0.16, 0.15, 0.55), Color(0.3, 0.28, 0.26, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
			p.position.y = 0.5
		else:
			ramp.colors = PackedColorArray([Color(1.0, 0.85, 0.35, 0.95), Color(0.95, 0.35, 0.05, 0.8), Color(0.5, 0.05, 0.02, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		p.color_ramp = ramp
		root.add_child(p)
	return root
