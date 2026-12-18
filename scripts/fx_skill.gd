class_name FxSkill
extends RefCounted
## Skill / stratagem effects: seal circles, flame & smoke flipbooks, fire dragon, lightning, water spouts,
## rally auras, slashes, rout. Textures come from tools/fx/make_fx_textures.py (assets/fx/).

const DIR := "res://assets/fx/"
const FIRE := Color(1.0, 0.55, 0.15)
const WATER := Color(0.35, 0.75, 1.0)
const ROCK := Color(0.85, 0.65, 0.35)
const THUNDER := Color(0.65, 0.75, 1.0)
const GOLD := Color(1.0, 0.8, 0.3)

static var _tex := {}


static func tex(n: String) -> Texture2D:
	if not _tex.has(n):
		_tex[n] = load(DIR + n + ".png")
	return _tex[n]


static func _wait(parent: Node, sec: float) -> void:
	await parent.get_tree().create_timer(sec).timeout


## Billboard particle material, optionally a flipbook (h x v frames) and additive.
static func part_mat(t: String, add := true, frames := 1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true          # dead particles are zero-scaled; without this they drew as black discs
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex(t)
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if frames > 1:
		m.particles_anim_h_frames = frames
		m.particles_anim_v_frames = frames
		m.particles_anim_loop = true
	return m


static func emitter(t: String, size: float, add := true, frames := 1) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = part_mat(t, add, frames)
	p.mesh = q
	if frames > 1:
		p.anim_speed_min = 1.0
		p.anim_speed_max = 1.6
		p.anim_offset_max = 1.0
	p.local_coords = false
	return p


static func oneshot(parent: Node, p: CPUParticles3D, pos: Vector3, life := -1.0) -> CPUParticles3D:
	p.one_shot = true
	p.explosiveness = maxf(p.explosiveness, 0.85)
	p.position = pos
	parent.add_child(p)
	p.emitting = true
	parent.get_tree().create_timer((p.lifetime if life < 0 else life) + 0.6).timeout.connect(p.queue_free)
	return p


## Flat additive quad on the ground (seal, ring, glow patch).
static func ground_quad(parent: Node, t: String, pos: Vector3, size: float, col: Color, add := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex(t)
	m.albedo_color = col
	m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = m
	mi.position = pos + Vector3(0, 0.04, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func billboard(parent: Node, t: String, pos: Vector3, size: float, col: Color, add := true) -> MeshInstance3D:
	var mi := ground_quad(parent, t, Vector3.ZERO, size, col, add)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	(mi.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mi.position = pos
	return mi


# ------------------------------------------------------------------ building blocks

## A talisman seal blooms on the ground, spins and fades after `hold` seconds.
static func seal(parent: Node, pos: Vector3, kind: String, size: float, col: Color, hold := 1.2) -> MeshInstance3D:
	var s := ground_quad(parent, "seal_" + kind, pos, size, Color(col, 0.0))
	var m := s.material_override as StandardMaterial3D
	s.scale = Vector3.ONE * 0.3
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 1.0, 0.25)
	tw.parallel().tween_property(s, "rotation:y", PI * 0.6 * (hold + 0.8), hold + 0.8)
	tw.tween_interval(hold)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.parallel().tween_property(s, "scale", Vector3.ONE * 1.25, 0.45)
	tw.tween_callback(s.queue_free)
	# light motes rising off the seal
	var p := emitter("glow", 0.08)
	p.amount = 40
	p.lifetime = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = size * 0.42
	p.emission_ring_inner_radius = size * 0.2
	p.emission_ring_height = 0.0
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3(0, 1.2, 0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.9
	p.color_ramp = Fx._ramp([Color(col, 0.0), Color(col.lightened(0.4), 1.0), Color(col, 0.0)], [0.0, 0.2, 1.0])
	p.explosiveness = 0.0
	p.one_shot = false
	p.position = pos + Vector3(0, 0.05, 0)
	parent.add_child(p)
	p.emitting = true
	parent.get_tree().create_timer(hold + 0.3).timeout.connect(func(): p.emitting = false)
	parent.get_tree().create_timer(hold + 1.6).timeout.connect(p.queue_free)
	return s


static func flash(parent: Node, pos: Vector3, col: Color, size := 2.0, dur := 0.35) -> void:
	var b := billboard(parent, "glow", pos, size, col)
	var m := b.material_override as StandardMaterial3D
	b.scale = Vector3.ONE * 0.3
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector3.ONE, dur * 0.3).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, dur * 0.7)
	tw.tween_callback(b.queue_free)


static func shock_ring(parent: Node, pos: Vector3, col: Color, radius := 1.5, dur := 0.5, add := true) -> void:
	var r := ground_quad(parent, "ring_brush", pos, radius * 2.0, col, add)
	var m := r.material_override as StandardMaterial3D
	r.scale = Vector3.ONE * 0.15
	r.rotation.y = randf() * TAU
	var tw := r.create_tween()
	tw.tween_property(r, "scale", Vector3.ONE, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(r.queue_free)


static func flames(parent: Node, pos: Vector3, n: int, size: float, up: float, radius := 0.2, life := 0.8) -> CPUParticles3D:
	var p := emitter("flame_sheet", size, true, 4)
	p.amount = n
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = up * 0.6
	p.initial_velocity_max = up
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.scale_amount_curve = _curve([0.4, 1.0, 0.0])
	p.color_ramp = Fx._ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 0.6, 0.4, 0.0)], [0.0, 0.15, 1.0])
	return oneshot(parent, p, pos)


static func smoke(parent: Node, pos: Vector3, n: int, size: float, col: Color, up := 0.8, radius := 0.3, life := 1.6) -> CPUParticles3D:
	var p := emitter("smoke_sheet", size, false, 4)
	p.amount = n
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = up * 0.5
	p.initial_velocity_max = up
	p.gravity = Vector3(0.1, 0.2, 0)
	p.damping_min = 0.8
	p.damping_max = 1.5
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	p.scale_amount_curve = _curve([0.5, 1.0, 1.4])
	p.color_ramp = Fx._ramp([Color(col, 0.0), Color(col, 0.75), Color(col.lightened(0.3), 0.0)], [0.0, 0.2, 1.0])
	return oneshot(parent, p, pos)


static func sparks(parent: Node, pos: Vector3, n: int, col: Color, speed := 3.0, grav := -4.0, size := 0.06) -> CPUParticles3D:
	var p := emitter("glow", size)
	p.amount = n
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, grav, 0)
	p.color_ramp = Fx._ramp([Color(col.lightened(0.5), 1.0), Color(col, 0.9), Color(col, 0.0)], [0.0, 0.5, 1.0])
	return oneshot(parent, p, pos)


static func _curve(vals: Array) -> Curve:
	var c := Curve.new()
	c.max_value = 2.0
	for i in vals.size():
		c.add_point(Vector2(float(i) / (vals.size() - 1), vals[i]))
	return c


## Rising cast: seal under the caster, a column of light. Awaitable (~0.6 s).
static func cast(parent: Node, at: Vector3, kind: String, col: Color, hold := 1.2) -> void:
	Sfx.play("cast")
	seal(parent, at, kind, 1.6, col, hold)
	var p := emitter("glow", 0.25)
	p.amount = 24
	p.lifetime = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.35
	p.emission_ring_inner_radius = 0.25
	p.emission_ring_height = 0.0
	p.direction = Vector3.UP
	p.spread = 3.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 3.5
	p.scale_amount_curve = _curve([1.0, 0.6, 0.0])
	p.color_ramp = Fx._ramp([Color(col, 0.0), Color(col.lightened(0.3), 0.9), Color(col, 0.0)], [0.0, 0.2, 1.0])
	p.explosiveness = 0.3
	oneshot(parent, p, at + Vector3(0, 0.05, 0))
	flash(parent, at + Vector3(0, 0.6, 0), col, 1.4, 0.5)
	await _wait(parent, 0.6)


# ------------------------------------------------------------------ 화계

## Fire talismans arc from a to b, then the ground erupts: flash, flame pillar, ring of fire, smoke.
static func fire(parent: Node, a: Vector3, b: Vector3) -> void:
	await cast(parent, a, "fire", FIRE)
	Sfx.play("fire", 0.0, 1.0, 0.55)
	var orbs: Array = []
	for i in 5:
		var o := Node3D.new()
		parent.add_child(o)
		o.position = a + Vector3(0, 0.8, 0)
		var core := billboard(o, "glow", Vector3.ZERO, 0.45, Color(1.0, 0.7, 0.3))
		core.name = "core"
		var tr := emitter("flame_sheet", 0.35, true, 4)
		tr.amount = 30
		tr.lifetime = 0.35
		tr.gravity = Vector3(0, 1.0, 0)
		tr.spread = 180.0
		tr.initial_velocity_max = 0.2
		tr.scale_amount_curve = _curve([1.0, 0.5, 0.0])
		o.add_child(tr)
		tr.emitting = true
		orbs.append(o)
	var el := 0.0                     # scaled game time, so slow-motion captures slow the effect too
	var dur := 0.85
	var ends: Array[Vector3] = []
	for i in 5:
		ends.append(b + Vector3(randf_range(-0.5, 0.5), 0.1, randf_range(-0.5, 0.5)) if i > 0 else b + Vector3(0, 0.1, 0))
	var landed := {}
	while landed.size() < 5:
		for i in 5:
			if landed.has(i):
				continue
			var s := clampf((el - i * 0.07) / dur, 0.0, 1.0)
			var side := Vector3(-(b - a).z, 0, (b - a).x).normalized() * (i - 2) * 0.35 * sin(s * PI)
			(orbs[i] as Node3D).position = (a + Vector3(0, 0.8, 0)).lerp(ends[i], s) + Vector3(0, sin(s * PI) * 1.8, 0) + side
			if s >= 1.0:
				landed[i] = true
				flames(parent, ends[i], 10, 0.5, 1.5, 0.15, 0.6)
				(orbs[i] as Node3D).queue_free()
		await parent.get_tree().process_frame
		el += parent.get_process_delta_time()
	_erupt(parent, b, 1.0)


static func _erupt(parent: Node, b: Vector3, big: float) -> void:
	flash(parent, b + Vector3(0, 0.6, 0), Color(1.0, 0.75, 0.4), 3.5 * big, 0.5)
	shock_ring(parent, b, Color(1.0, 0.5, 0.15), 1.6 * big, 0.55)
	seal(parent, b, "fire", 2.2 * big, FIRE, 0.4)
	# flame pillar
	var pil := flames(parent, b, int(40 * big), 0.9 * big, 4.0 * big, 0.25 * big, 0.9)
	pil.spread = 8.0
	# ring of fire racing outward
	var ring := emitter("flame_sheet", 0.6 * big, true, 4)
	ring.amount = int(48 * big)
	ring.lifetime = 0.8
	ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	ring.emission_ring_axis = Vector3.UP
	ring.emission_ring_radius = 0.3
	ring.emission_ring_inner_radius = 0.2
	ring.emission_ring_height = 0.0
	ring.direction = Vector3.UP
	ring.spread = 15.0
	ring.initial_velocity_min = 0.5
	ring.initial_velocity_max = 1.2
	ring.radial_accel_min = 4.0 * big
	ring.radial_accel_max = 6.0 * big
	ring.gravity = Vector3.ZERO
	ring.scale_amount_curve = _curve([0.5, 1.0, 0.0])
	oneshot(parent, ring, b + Vector3(0, 0.05, 0))
	sparks(parent, b + Vector3(0, 0.3, 0), int(60 * big), Color(1.0, 0.6, 0.2), 5.0 * big)
	smoke(parent, b + Vector3(0, 0.6 * big, 0), int(14 * big), 1.1 * big, Color(0.66, 0.6, 0.55), 1.4, 0.6 * big, 2.2)


# ------------------------------------------------------------------ 화룡계

## A fire dragon: rises spiralling out of the caster's seal, coils high over the target and dives into it.
static func dragon(parent: Node, a: Vector3, b: Vector3, cam: Camera3D) -> void:
	await cast(parent, a, "fire", FIRE, 2.6)
	Sfx.play("dragon")
	Sfx.play("fire", 0.0, 0.85, 1.4)
	seal(parent, b, "fire", 4.5, Color(1.0, 0.35, 0.1), 2.4)
	var rig := dragon_rig(parent, false)
	var head := rig["head"] as Node3D
	# path: spiral up from the caster, swing over the target, dive
	var up := b + Vector3(0, 2.6, 0)
	var pts: Array[Vector3] = []
	for i in 9:
		var t := i / 8.0
		var ang := t * TAU * 1.25
		pts.append(a + Vector3(cos(ang) * 0.9 * t, 0.4 + t * 2.0, sin(ang) * 0.9 * t))
	var mid := (a + up) * 0.5 + Vector3(0, 0.6, 0)
	pts.append(mid)
	for i in 8:
		var ang := i / 8.0 * TAU
		pts.append(up + Vector3(cos(ang) * 1.8, sin(i * 0.9) * 0.3, sin(ang) * 1.8))
	pts.append(b + Vector3(0, 1.6, 0))
	pts.append(b + Vector3(0, 0.2, 0))
	var curve := Curve3D.new()
	for p in pts:
		curve.add_point(p)
	# smooth handles (Catmull-Rom style)
	for i in curve.point_count:
		var pv := curve.get_point_position(maxi(i - 1, 0))
		var nx := curve.get_point_position(mini(i + 1, curve.point_count - 1))
		var h := (nx - pv) * 0.25
		curve.set_point_in(i, -h)
		curve.set_point_out(i, h)
	var length := curve.get_baked_length()
	var dur := 3.0
	var el := 0.0                     # scaled game time, so slow-motion captures slow the effect too
	var prev := curve.sample_baked(0.0)
	while true:
		var s := clampf(el / dur, 0.0, 1.0)
		var k := s * s * (3.0 - 2.0 * s) * 0.35 + s * 0.65        # gathers pace for the dive
		k = minf(1.0, k + pow(s, 6.0) * 0.2)
		var p := curve.sample_baked(k * length)
		head.position = p
		orient_head(rig, p - prev, cam)
		prev = p
		rig_step(rig, cam)
		if s >= 1.0:
			break
		await parent.get_tree().process_frame
		el += parent.get_process_delta_time()
	dismiss_rig(parent, rig)
	# the dragon strikes: everything bigger
	_erupt(parent, b, 1.9)
	shock_ring(parent, b, Color(1.0, 0.3, 0.05), 3.2, 0.8)
	flames(parent, b, 60, 0.8, 1.2, 1.6, 1.4)


static func _head_quad(head: Node3D, t: String, size: Vector2, col: Color, add: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex(t)
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = m
	head.add_child(mi)
	return mi


# ------------------------------------------------------------------ 수계

## A water spout rears out of the river, a wave runs to the target and crashes.
static func water(parent: Node, a: Vector3, src: Vector3, b: Vector3) -> void:
	await cast(parent, a, "water", WATER)
	Sfx.play("water")
	seal(parent, src, "water", 1.8, WATER, 1.0)
	var col := emitter("smoke_sheet", 0.55, false, 4)
	col.amount = 70
	col.lifetime = 0.9
	col.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	col.emission_sphere_radius = 0.25
	col.direction = Vector3.UP
	col.spread = 6.0
	col.initial_velocity_min = 3.5
	col.initial_velocity_max = 5.0
	col.gravity = Vector3(0, -6.0, 0)
	col.color_ramp = Fx._ramp([Color(0.85, 0.95, 1.0, 0.0), Color(0.7, 0.85, 0.95, 0.85), Color(0.5, 0.7, 0.8, 0.0)], [0.0, 0.2, 1.0])
	col.explosiveness = 0.2
	oneshot(parent, col, src)
	sparks(parent, src + Vector3(0, 0.4, 0), 60, Color(0.7, 0.9, 1.0), 4.5, -7.0, 0.05)
	await _wait(parent, 0.45)
	# the wave: a moving crest shedding foam and spray
	var crest := Node3D.new()
	parent.add_child(crest)
	var foam := emitter("smoke_sheet", 0.7, false, 4)
	foam.amount = 120
	foam.lifetime = 0.7
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	foam.emission_box_extents = Vector3(0.9, 0.1, 0.2)
	foam.direction = Vector3.UP
	foam.spread = 20.0
	foam.initial_velocity_min = 1.0
	foam.initial_velocity_max = 2.2
	foam.gravity = Vector3(0, -4.0, 0)
	foam.color_ramp = Fx._ramp([Color(0.9, 0.97, 1.0, 0.9), Color(0.45, 0.65, 0.75, 0.6), Color(0.3, 0.5, 0.6, 0.0)], [0.0, 0.5, 1.0])
	crest.add_child(foam)
	var drops := emitter("glow", 0.05)
	drops.amount = 80
	drops.lifetime = 0.6
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(0.9, 0.1, 0.2)
	drops.direction = Vector3.UP
	drops.spread = 40.0
	drops.initial_velocity_min = 1.5
	drops.initial_velocity_max = 3.0
	drops.gravity = Vector3(0, -6.0, 0)
	drops.color_ramp = Fx._ramp([Color(0.9, 1, 1, 1), Color(0.6, 0.85, 1, 0)], [0.0, 1.0])
	crest.add_child(drops)
	foam.emitting = true
	drops.emitting = true
	var flat := Vector3(b.x - src.x, 0, b.z - src.z)
	crest.position = src
	if flat.length() > 0.01:
		crest.look_at_from_position(src, src + flat, Vector3.UP)
	var dur := 0.7
	var el := 0.0                     # scaled game time, so slow-motion captures slow the effect too
	while true:
		var s := clampf(el / dur, 0.0, 1.0)
		crest.position = src.lerp(b, s) + Vector3(0, sin(s * PI) * 0.5, 0)
		if s >= 1.0:
			break
		await parent.get_tree().process_frame
		el += parent.get_process_delta_time()
	foam.emitting = false
	drops.emitting = false
	parent.get_tree().create_timer(1.0).timeout.connect(crest.queue_free)
	flash(parent, b + Vector3(0, 0.5, 0), Color(0.7, 0.9, 1.0), 2.5, 0.4)
	shock_ring(parent, b, Color(0.7, 0.9, 1.0), 2.0, 0.6)
	var burst := emitter("smoke_sheet", 0.8, false, 4)
	burst.amount = 50
	burst.lifetime = 1.0
	burst.direction = Vector3.UP
	burst.spread = 50.0
	burst.initial_velocity_min = 2.0
	burst.initial_velocity_max = 4.0
	burst.gravity = Vector3(0, -6.0, 0)
	burst.color_ramp = foam.color_ramp
	oneshot(parent, burst, b + Vector3(0, 0.1, 0))
	sparks(parent, b + Vector3(0, 0.2, 0), 90, Color(0.75, 0.92, 1.0), 5.0, -8.0, 0.05)
	smoke(parent, b, 14, 1.4, Color(0.85, 0.92, 0.95), 0.3, 1.2, 2.0)          # mist


# ------------------------------------------------------------------ 낙석

static func rock_cast(parent: Node, a: Vector3, b: Vector3) -> void:
	await cast(parent, a, "rock", ROCK, 1.0)
	smoke(parent, a, 10, 0.9, Color(0.55, 0.47, 0.36), 0.5, 0.5, 1.5)


static func rock_impact(parent: Node, b: Vector3) -> void:
	Sfx.play("hit_heavy", 0.0, 0.8)
	flash(parent, b + Vector3(0, 0.3, 0), Color(1.0, 0.85, 0.6), 1.8, 0.25)
	shock_ring(parent, b, Color(0.3, 0.24, 0.18, 0.9), 1.8, 0.6, false)
	var deb := emitter("glow", 0.09, false)
	((deb.mesh as QuadMesh).material as StandardMaterial3D).albedo_texture = null
	deb.amount = 40
	deb.lifetime = 1.0
	deb.direction = Vector3.UP
	deb.spread = 60.0
	deb.initial_velocity_min = 2.0
	deb.initial_velocity_max = 4.0
	deb.gravity = Vector3(0, -9.0, 0)
	deb.scale_amount_min = 0.4
	deb.scale_amount_max = 1.3
	deb.color_ramp = Fx._ramp([Color(0.3, 0.26, 0.2, 1), Color(0.35, 0.3, 0.24, 1)], [0.0, 1.0])
	oneshot(parent, deb, b + Vector3(0, 0.1, 0))
	smoke(parent, b, 24, 1.3, Color(0.6, 0.52, 0.4), 1.0, 0.6, 2.2)


# ------------------------------------------------------------------ 낙뢰계

static func _bolt_mesh(a: Vector3, b: Vector3, cam: Camera3D, width: float, branches := true) -> ImmediateMesh:
	var im := ImmediateMesh.new()
	var pts: Array[Vector3] = [a, b]
	for k in 5:                                   # midpoint displacement
		var np: Array[Vector3] = []
		var amp := a.distance_to(b) * 0.16 / pow(1.8, k)
		for i in pts.size() - 1:
			np.append(pts[i])
			np.append((pts[i] + pts[i + 1]) * 0.5 + Vector3(randf_range(-amp, amp), randf_range(-amp, amp) * 0.3, randf_range(-amp, amp)))
		np.append(pts[-1])
		pts = np
	var view := cam.global_transform.basis.z if cam else Vector3.BACK
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var d := pts[i + 1] - pts[i]
		var side := d.cross(view).normalized() * width * (1.0 - 0.5 * float(i) / pts.size())
		var p0 := pts[i]
		var p1 := pts[i + 1]
		for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
			im.surface_add_vertex(v)
	if branches:
		for j in 3:
			var i0 := randi_range(pts.size() / 4, pts.size() * 3 / 4)
			var q0 := pts[i0]
			var q1 := q0 + Vector3(randf_range(-0.8, 0.8), -randf_range(0.5, 1.2), randf_range(-0.8, 0.8))
			var sd := (q1 - q0).cross(view).normalized() * width * 0.4
			for v in [q0 - sd, q0 + sd, q1, ]:
				im.surface_add_vertex(v)
	im.surface_end()
	return im


static func lightning(parent: Node, a: Vector3, b: Vector3, cam: Camera3D) -> void:
	await cast(parent, a, "thunder", THUNDER)
	# a storm cloud boils up over the target
	var cloud := emitter("smoke_sheet", 1.6, false, 4)
	cloud.amount = 30
	cloud.lifetime = 2.2
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cloud.emission_box_extents = Vector3(1.2, 0.2, 1.2)
	cloud.gravity = Vector3.ZERO
	cloud.initial_velocity_max = 0.2
	cloud.color_ramp = Fx._ramp([Color(0.15, 0.15, 0.2, 0.0), Color(0.12, 0.12, 0.18, 0.85), Color(0.2, 0.2, 0.25, 0.0)], [0.0, 0.3, 1.0])
	cloud.explosiveness = 0.6
	oneshot(parent, cloud, b + Vector3(0, 4.0, 0))
	seal(parent, b, "thunder", 2.0, THUNDER, 1.1)
	await _wait(parent, 0.6)
	Sfx.play("thunder")
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.8, 0.88, 1.0)
	for strike in 3:
		var bolts: Array[MeshInstance3D] = []
		for w in [0.09, 0.03]:
			var mi := MeshInstance3D.new()
			mi.mesh = _bolt_mesh(b + Vector3(randf_range(-0.4, 0.4), 4.0, randf_range(-0.4, 0.4)), b + Vector3(0, 0.05, 0), cam, w)
			var mm := m.duplicate() as StandardMaterial3D
			mm.albedo_color = Color(0.45, 0.55, 1.0) if w > 0.05 else Color(1, 1, 1)
			mi.material_override = mm
			parent.add_child(mi)
			bolts.append(mi)
		flash(parent, b + Vector3(0, 1.5, 0), Color(0.75, 0.82, 1.0), 4.0 if strike == 2 else 2.5, 0.25)
		if strike == 2:
			shock_ring(parent, b, Color(0.7, 0.8, 1.0), 2.0, 0.5)
			sparks(parent, b + Vector3(0, 0.1, 0), 70, Color(0.7, 0.8, 1.0), 4.5, -6.0)
			smoke(parent, b, 14, 0.9, Color(0.6, 0.58, 0.56), 1.2, 0.3, 1.8)
			flames(parent, b, 14, 0.5, 1.4, 0.3, 0.7)
		await _wait(parent, 0.09)
		for mi in bolts:
			mi.visible = false
		await _wait(parent, 0.05)
		for mi in bolts:
			mi.visible = true
		await _wait(parent, 0.08)
		for mi in bolts:
			mi.queue_free()
		await _wait(parent, 0.12)


# ------------------------------------------------------------------ 고무 (rally)

static func rally(parent: Node, a: Vector3, allies: Array[Vector3]) -> void:
	await cast(parent, a, "rally", GOLD, 1.4)
	Sfx.play("rally")
	shock_ring(parent, a, GOLD, 2.6, 0.7)
	for p in allies:
		seal(parent, p, "rally", 0.9, GOLD, 0.8)
		var col := emitter("glow", 0.3)
		col.amount = 30
		col.lifetime = 0.8
		col.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		col.emission_ring_axis = Vector3.UP
		col.emission_ring_radius = 0.4
		col.emission_ring_inner_radius = 0.3
		col.emission_ring_height = 0.0
		col.direction = Vector3.UP
		col.spread = 2.0
		col.initial_velocity_min = 1.5
		col.initial_velocity_max = 2.5
		col.gravity = Vector3.ZERO
		col.explosiveness = 0.2
		col.scale_amount_curve = _curve([1.0, 0.5, 0.0])
		col.color_ramp = Fx._ramp([Color(GOLD, 0.0), Color(1, 0.95, 0.7, 0.9), Color(GOLD, 0.0)], [0.0, 0.2, 1.0])
		oneshot(parent, col, p)
		sparks(parent, p + Vector3(0, 0.6, 0), 20, GOLD, 1.5, 1.0, 0.07)
	await _wait(parent, 0.6)


## A small rising buff aura (attached to a unit while its rally lasts).
static func buff_aura(col: Color) -> CPUParticles3D:
	var p := emitter("glow", 0.07)
	p.local_coords = true
	p.amount = 10
	p.lifetime = 1.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.38
	p.emission_ring_inner_radius = 0.3
	p.emission_ring_height = 0.0
	p.direction = Vector3.UP
	p.spread = 5.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.8
	p.gravity = Vector3.ZERO
	p.color_ramp = Fx._ramp([Color(col, 0.0), Color(col.lightened(0.3), 0.9), Color(col, 0.0)], [0.0, 0.3, 1.0])
	p.emitting = true
	return p


# ------------------------------------------------------------------ battle: slash, critical, rout

## A brush-stroke crescent across the target, facing the camera. `crit` adds a cross slash and ink spray.
static func slash(parent: Node, pos: Vector3, dir: Vector3, cam: Camera3D, crit := false) -> void:
	var n := 2 if crit else 1
	for i in n:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.3, 1.3) * (1.35 if crit else 1.0)
		mi.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = tex("slash")
		m.albedo_color = Color(1.0, 0.95, 0.85) if i == 0 else Color(1.0, 0.35, 0.2)
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.no_depth_test = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		parent.add_child(mi)
		mi.global_position = pos
		if cam:
			var cb := cam.global_transform.basis
			var sx := dir.dot(cb.x)
			var roll := (0.6 if sx >= 0.0 else -0.6) + (PI * 0.5 if i == 1 else 0.0) + randf_range(-0.2, 0.2)
			mi.global_transform.basis = cb * Basis(Vector3(0, 0, 1), roll)
		mi.scale = Vector3(0.4, 0.4, 1.0)
		var tw := mi.create_tween()
		tw.tween_interval(i * 0.06)
		tw.tween_property(mi, "scale", Vector3(1.1, 1.1, 1.0), 0.12).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
		tw.tween_callback(mi.queue_free)
	if crit:
		flash(parent, pos, Color(1.0, 0.6, 0.35), 2.2, 0.3)
		var ink := emitter("smoke_sheet", 0.22, false, 4)
		ink.amount = 26
		ink.lifetime = 0.7
		ink.direction = dir + Vector3(0, 0.5, 0)
		ink.spread = 45.0
		ink.initial_velocity_min = 2.0
		ink.initial_velocity_max = 4.0
		ink.gravity = Vector3(0, -6.0, 0)
		ink.color_ramp = Fx._ramp([Color(0.08, 0.05, 0.05, 1.0), Color(0.3, 0.04, 0.03, 0.0)], [0.0, 1.0])
		oneshot(parent, ink, pos)
		shock_ring(parent, Vector3(pos.x, pos.y - 0.35, pos.z), Color(1, 0.5, 0.3), 1.2, 0.4)


## A routed unit: an ink cloud swallows it and scraps of banner paper scatter.
static func rout(parent: Node, pos: Vector3) -> void:
	smoke(parent, pos + Vector3(0, 0.3, 0), 22, 1.0, Color(0.45, 0.42, 0.42), 0.8, 0.4, 1.8)
	var bits := emitter("glow", 0.07, false)
	((bits.mesh as QuadMesh).material as StandardMaterial3D).albedo_texture = null
	bits.amount = 24
	bits.lifetime = 1.6
	bits.direction = Vector3.UP
	bits.spread = 70.0
	bits.initial_velocity_min = 1.0
	bits.initial_velocity_max = 2.5
	bits.gravity = Vector3(0.3, -1.2, 0)
	bits.damping_min = 1.0
	bits.damping_max = 2.0
	bits.angular_velocity_min = -400
	bits.angular_velocity_max = 400
	bits.color_ramp = Fx._ramp([Color(0.85, 0.8, 0.65, 1), Color(0.7, 0.2, 0.12, 1), Color(0.7, 0.6, 0.5, 0)], [0.0, 0.5, 1.0])
	oneshot(parent, bits, pos + Vector3(0, 0.5, 0))


# ------------------------------------------------------------------ fire stages (map fire)

## Fire on a map cell, by stage: 2 = big fire (tall flames, sparks, heat glow, black smoke column),
## 1 = dying fire (low licks, red embers, heavy grey smoke), 0 = smouldering (thin white wisps only).
static func cell_fire(stage: int) -> Node3D:
	var root := Node3D.new()
	root.set_meta("stage", stage)
	var glow_col := Color(1.0, 0.45, 0.1, 0.55) if stage >= 2 else Color(0.9, 0.2, 0.05, 0.4)
	if stage > 0:
		var g := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(1.6, 1.6) if stage >= 2 else Vector2(1.1, 1.1)
		g.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.albedo_texture = tex("glow")
		gm.albedo_color = glow_col
		g.material_override = gm
		g.position.y = 0.06
		g.name = "heat"
		root.add_child(g)
	match stage:
		2, 3:                                        # 3 = 마른 갈대밭: 더 크고 높은 불기둥
			var f := emitter("flame_sheet", 0.75 if stage == 2 else 1.15, true, 4)
			f.local_coords = false
			f.amount = 16
			f.lifetime = 0.9
			f.preprocess = 1.0
			f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			f.emission_box_extents = Vector3(0.4, 0.05, 0.4)
			f.direction = Vector3.UP
			f.spread = 10.0
			f.initial_velocity_min = 0.8 if stage == 2 else 1.2
			f.initial_velocity_max = 1.4 if stage == 2 else 2.1
			f.gravity = Vector3(0, 0.5, 0)
			f.scale_amount_min = 0.8
			f.scale_amount_max = 1.5
			f.scale_amount_curve = _curve([0.6, 1.0, 0.2])
			f.color_ramp = Fx._ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 0.5, 0.3, 0)], [0.0, 0.15, 1.0])
			root.add_child(f)
			var s := emitter("smoke_sheet", 0.9, false, 4)
			s.amount = 10
			s.lifetime = 2.6
			s.preprocess = 2.0
			s.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			s.emission_box_extents = Vector3(0.3, 0.05, 0.3)
			s.direction = Vector3.UP
			s.spread = 8.0
			s.initial_velocity_min = 0.9
			s.initial_velocity_max = 1.3
			s.gravity = Vector3(-0.15, 0.2, -0.1)
			s.scale_amount_curve = _curve([0.6, 1.2, 1.8])
			s.color_ramp = Fx._ramp([Color(0.4, 0.36, 0.33, 0), Color(0.42, 0.38, 0.35, 0.6), Color(0.6, 0.58, 0.55, 0)], [0.0, 0.25, 1.0])
			s.position.y = 1.0
			root.add_child(s)
			var sp := emitter("glow", 0.05)
			sp.amount = 16
			sp.lifetime = 1.6
			sp.preprocess = 1.0
			sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			sp.emission_box_extents = Vector3(0.4, 0.1, 0.4)
			sp.direction = Vector3.UP
			sp.spread = 25.0
			sp.initial_velocity_min = 1.0
			sp.initial_velocity_max = 2.0
			sp.gravity = Vector3(-0.3, 0.4, -0.3)
			sp.color_ramp = Fx._ramp([Color(1, 0.9, 0.5, 1), Color(1, 0.4, 0.1, 0.8), Color(0.6, 0.1, 0, 0)], [0.0, 0.5, 1.0])
			sp.position.y = 0.4
			root.add_child(sp)
		1:
			var f := emitter("flame_sheet", 0.32, true, 4)
			f.amount = 7
			f.lifetime = 0.6
			f.preprocess = 1.0
			f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			f.emission_box_extents = Vector3(0.4, 0.02, 0.4)
			f.direction = Vector3.UP
			f.spread = 15.0
			f.initial_velocity_min = 0.2
			f.initial_velocity_max = 0.4
			f.gravity = Vector3.ZERO
			f.scale_amount_curve = _curve([0.5, 1.0, 0.0])
			f.color_ramp = Fx._ramp([Color(1, 0.7, 0.5, 0), Color(1, 0.6, 0.4, 0.9), Color(0.7, 0.2, 0.1, 0)], [0.0, 0.2, 1.0])
			root.add_child(f)
			var e := emitter("glow", 0.12)
			e.amount = 14
			e.lifetime = 1.4
			e.preprocess = 1.0
			e.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			e.emission_box_extents = Vector3(0.42, 0.0, 0.42)
			e.gravity = Vector3.ZERO
			e.initial_velocity_max = 0.02
			e.color_ramp = Fx._ramp([Color(1, 0.3, 0.05, 0), Color(1, 0.35, 0.05, 1), Color(0.6, 0.1, 0.02, 0)], [0.0, 0.5, 1.0])
			e.position.y = 0.05
			root.add_child(e)
			var s := emitter("smoke_sheet", 0.8, false, 4)
			s.amount = 14
			s.lifetime = 3.0
			s.preprocess = 2.0
			s.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			s.emission_box_extents = Vector3(0.4, 0.05, 0.4)
			s.direction = Vector3.UP
			s.spread = 15.0
			s.initial_velocity_min = 0.3
			s.initial_velocity_max = 0.6
			s.gravity = Vector3(-0.1, 0.15, -0.08)
			s.scale_amount_curve = _curve([0.5, 1.2, 2.0])
			s.color_ramp = Fx._ramp([Color(0.5, 0.48, 0.45, 0), Color(0.45, 0.43, 0.42, 0.65), Color(0.7, 0.68, 0.65, 0)], [0.0, 0.25, 1.0])
			s.position.y = 0.2
			root.add_child(s)
		0:
			var s := emitter("smoke_sheet", 0.5, false, 4)
			s.amount = 5
			s.lifetime = 3.0
			s.preprocess = 2.0
			s.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			s.emission_box_extents = Vector3(0.35, 0.02, 0.35)
			s.direction = Vector3.UP
			s.spread = 5.0
			s.initial_velocity_min = 0.25
			s.initial_velocity_max = 0.45
			s.gravity = Vector3(-0.05, 0.05, 0)
			s.scale_amount_curve = _curve([0.3, 0.8, 1.5])
			s.color_ramp = Fx._ramp([Color(0.85, 0.83, 0.8, 0), Color(0.82, 0.8, 0.78, 0.4), Color(0.9, 0.9, 0.88, 0)], [0.0, 0.3, 1.0])
			root.add_child(s)
	for c in root.get_children():
		if c is CPUParticles3D:
			(c as CPUParticles3D).emitting = true
	return root


# ------------------------------------------------------------------ dragon rig (shared by 화룡계 / 화룡돌격 / 청룡)

## Head (ink painting quad + glow) with a body trail of flipbook particles. blue = 청룡 (water dragon).
static func dragon_rig(parent: Node, blue := false) -> Dictionary:
	var head := Node3D.new()
	parent.add_child(head)
	var ht := tex("dragon_head")
	var hs := Vector2(1.7 * ht.get_width() / ht.get_height(), 1.7)
	var gcol := Color(0.2, 0.75, 1.0, 0.85) if blue else Color(1.0, 0.45, 0.1, 0.9)
	var glow := _head_quad(head, "dragon_head_glow", hs * 1.12, gcol, true)
	var face := _head_quad(head, "dragon_head_blue" if blue else "dragon_head", hs, Color(1, 1, 1, 1), false)
	face.position = Vector3(0, 0, 0.02)
	var body := emitter("smoke_sheet" if blue else "flame_sheet", 0.45, true, 4)
	body.amount = 50
	body.lifetime = 0.9
	body.spread = 180.0
	body.initial_velocity_max = 0.15
	body.gravity = Vector3(0, 0.15, 0)
	body.scale_amount_curve = _curve([1.3, 1.0, 0.2])
	if blue:
		body.color_ramp = Fx._ramp([Color(0.6, 0.95, 1.0, 0.8), Color(0.15, 0.55, 0.85, 0.6), Color(0.05, 0.2, 0.4, 0.0)], [0.0, 0.45, 1.0])
	else:
		body.color_ramp = Fx._ramp([Color(1, 0.75, 0.45, 0.75), Color(0.95, 0.35, 0.1, 0.55), Color(0.5, 0.08, 0.02, 0.0)], [0.0, 0.45, 1.0])
	head.add_child(body)
	var scales := emitter("smoke_sheet", 0.4, not blue, 4)
	scales.amount = 30
	scales.lifetime = 0.9
	scales.spread = 180.0
	scales.initial_velocity_max = 0.1
	scales.gravity = Vector3.ZERO
	scales.scale_amount_curve = _curve([1.0, 0.8, 0.0])
	if blue:
		scales.color_ramp = Fx._ramp([Color(0.1, 0.35, 0.55, 0.0), Color(0.08, 0.3, 0.5, 0.8), Color(0.3, 0.55, 0.7, 0.0)], [0.0, 0.25, 1.0])
	else:
		scales.color_ramp = Fx._ramp([Color(0.9, 0.25, 0.05, 0.0), Color(0.8, 0.2, 0.04, 0.5), Color(0.4, 0.08, 0.02, 0.0)], [0.0, 0.25, 1.0])
	head.add_child(scales)
	var sp := emitter("glow", 0.07)
	sp.amount = 80
	sp.lifetime = 1.0
	sp.spread = 180.0
	sp.initial_velocity_min = 0.3
	sp.initial_velocity_max = 1.0
	sp.gravity = Vector3(0, -0.8, 0)
	sp.color_ramp = Fx._ramp([Color(0.8, 0.95, 1, 1), Color(0.2, 0.6, 1, 0)] if blue else [Color(1, 0.9, 0.5, 1), Color(1, 0.4, 0.1, 0)], [0.0, 1.0])
	head.add_child(sp)
	for e in [body, scales, sp]:
		(e as CPUParticles3D).emitting = true
	# the head draws over its own neck
	(face.material_override as StandardMaterial3D).render_priority = 3
	(glow.material_override as StandardMaterial3D).render_priority = 2
	var rig := {"head": head, "face": face, "glow": glow, "emitters": [body, scales, sp], "blue": blue,
		"hist": [] as Array[Vector3], "length": 3.6, "width": 0.36}
	rig.merge(_body_parts(parent, blue))
	return rig


## Body ribbon (scaled band texture, camera-facing, tapering to the tail), an additive glow under it,
## two pairs of clawed legs and a tuft of fire / spray at the tail tip.
static func _body_parts(parent: Node, blue: bool) -> Dictionary:
	var kind := "blue" if blue else "fire"
	var mk := func(texname: String, col: Color, add: bool, prio: int) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_texture = tex(texname)
		m.albedo_color = col
		m.texture_repeat = true
		m.render_priority = prio
		if add:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		return mi
	var aura: MeshInstance3D = mk.call("glow", Color(0.3, 0.8, 1.0, 0.55) if blue else Color(1.0, 0.45, 0.1, 0.6), true, 0)
	var band: MeshInstance3D = mk.call("dragon_body_" + kind, Color(1, 1, 1, 1), false, 1)
	var claws: Array[MeshInstance3D] = []
	for i in 4:
		var c := billboard(parent, "dragon_claw_" + kind, Vector3.ZERO, 0.5, Color(1, 1, 1, 1), false)
		(c.material_override as StandardMaterial3D).render_priority = 1
		c.visible = false
		claws.append(c)
	var tuft := emitter("flame_sheet" if not blue else "smoke_sheet", 0.45, not blue, 4)
	tuft.amount = 40
	tuft.lifetime = 0.5
	tuft.spread = 60.0
	tuft.initial_velocity_min = 0.3
	tuft.initial_velocity_max = 0.8
	tuft.gravity = Vector3(0, 0.5, 0)
	tuft.color_ramp = Fx._ramp([Color(0.8, 0.95, 1.0, 0.8), Color(0.3, 0.6, 0.8, 0.0)] if blue else [Color(1, 0.85, 0.5, 0.9), Color(0.8, 0.2, 0.05, 0.0)], [0.0, 1.0])
	parent.add_child(tuft)
	tuft.emitting = false
	return {"band": band, "aura": aura, "claws": claws, "tuft": tuft}


## Record the head's position and redraw the body along the path it has flown.
static func rig_step(rig: Dictionary, cam: Camera3D) -> void:
	var hp := (rig["head"] as Node3D).global_position
	var hist: Array = rig["hist"]
	if hist.is_empty() or hist[hist.size() - 1].distance_to(hp) > 0.02:
		hist.append(hp)
	# walk back from the head along the history, resampled every `step`
	var pts: Array[Vector3] = [hp]
	var want: float = rig["length"]
	var step := 0.08
	var acc := 0.0
	var i := hist.size() - 1
	var cur := hp
	while i > 0 and acc < want:
		var nxt: Vector3 = hist[i - 1]
		var seg := cur.distance_to(nxt)
		if seg < 0.0001:
			i -= 1
			continue
		if seg >= step:
			cur = cur + (nxt - cur) / seg * step
			acc += step
			pts.append(cur)
		else:
			acc += seg
			cur = nxt
			i -= 1
	body_draw(rig, pts, cam)


## Draw the body through `pts` (head end first).
static func body_draw(rig: Dictionary, pts: Array[Vector3], cam: Camera3D) -> void:
	var band := rig["band"] as MeshInstance3D
	var aura := rig["aura"] as MeshInstance3D
	var claws: Array = rig["claws"]
	var tuft := rig["tuft"] as CPUParticles3D
	var w0: float = rig["width"]
	var bim := band.mesh as ImmediateMesh
	var aim := aura.mesh as ImmediateMesh
	bim.clear_surfaces()
	aim.clear_surfaces()
	if pts.size() < 3 or cam == null:
		for c in claws:
			(c as Node3D).visible = false
		tuft.emitting = false
		return
	var view := cam.global_transform.basis.z
	var up := cam.global_transform.basis.y
	var total := 0.0
	for k in range(1, pts.size()):
		total += pts[k].distance_to(pts[k - 1])
	var sides: Array[Vector3] = []
	var widths: Array[float] = []
	var us: Array[float] = []
	var run := 0.0
	for k in pts.size():
		var tng := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var side := tng.cross(view).normalized()
		if side.dot(up) < 0.0:
			side = -side                   # fins on the side that faces up on screen
		if k > 0:
			run += pts[k].distance_to(pts[k - 1])
		var t := run / maxf(total, 0.001)
		var w := w0 * (0.8 + 0.2 * sin(minf(t * 5.0, 1.0) * PI * 0.5)) * (1.0 - 0.88 * pow(t, 1.4))
		sides.append(side)
		widths.append(w)
		us.append(run / (w0 * 4.0))
	for pass_i in 2:
		var im := bim if pass_i == 0 else aim
		var grow := 1.0 if pass_i == 0 else 1.9
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in pts.size():
			var o := sides[k] * widths[k] * grow
			im.surface_set_uv(Vector2(us[k] if pass_i == 0 else 0.5, 0.0 if pass_i == 0 else 0.5))
			im.surface_add_vertex(pts[k] + o)
			im.surface_set_uv(Vector2(us[k] if pass_i == 0 else 0.5, 1.0 if pass_i == 0 else 0.5))
			im.surface_add_vertex(pts[k] - o)
		im.surface_end()
	# legs hang from the belly side at 22% / 30% (fore) and 58% / 66% (hind)
	var at := [0.22, 0.3, 0.58, 0.66]
	for c in 4:
		var idx := mini(int(at[c] * (pts.size() - 1)), pts.size() - 1)
		var cl := claws[c] as MeshInstance3D
		cl.visible = idx > 2
		cl.position = pts[idx] - sides[idx] * widths[idx] * 1.25 + view * (0.02 if c % 2 == 0 else -0.02)
		cl.scale = Vector3.ONE * (0.9 if c < 2 else 0.8)
	tuft.position = pts[pts.size() - 1]
	tuft.emitting = true


## Face the painted head along its screen-space motion (texture looks left).
static func orient_head(rig: Dictionary, v: Vector3, cam: Camera3D) -> void:
	if cam == null or v.length() < 0.0001:
		return
	var cb := cam.global_transform.basis
	var sx := v.dot(cb.x)
	var sy := v.dot(cb.y)
	var roll := atan2(sy, absf(sx))
	var flip := sx > 0.0
	(rig["head"] as Node3D).global_transform.basis = cb * Basis(Vector3(0, 0, 1), roll if flip else -roll)
	(rig["face"] as Node3D).scale.x = -1.0 if flip else 1.0
	(rig["glow"] as Node3D).scale.x = (rig["face"] as Node3D).scale.x


static func dismiss_rig(parent: Node, rig: Dictionary) -> void:
	for e in rig["emitters"]:
		(e as CPUParticles3D).emitting = false
	(rig["face"] as Node3D).visible = false
	(rig["glow"] as Node3D).visible = false
	(rig["tuft"] as CPUParticles3D).emitting = false
	# the body dissolves into embers / spray from the head back to the tail
	var band := rig["band"] as MeshInstance3D
	var aura := rig["aura"] as MeshInstance3D
	var tw := band.create_tween()
	tw.tween_property(band.material_override, "albedo_color:a", 0.0, 0.45)
	tw.parallel().tween_property(aura.material_override, "albedo_color:a", 0.0, 0.45)
	for c in rig["claws"]:
		tw.parallel().tween_property(c, "scale", Vector3.ONE * 0.01, 0.3)
	var nodes: Array = [rig["head"], band, aura, rig["tuft"]] + Array(rig["claws"])
	parent.get_tree().create_timer(1.5).timeout.connect(func():
		for n in nodes:
			if is_instance_valid(n):
				(n as Node).queue_free())


# ------------------------------------------------------------------ 화룡돌격 (fire dragon charges down a line)

## The dragon bursts from the seal and skims low along `cells` (world centres, in order), setting each ablaze
## as it passes; `on_cell(i)` is called when it crosses cell i. Awaitable.
static func dragon_line(parent: Node, a: Vector3, cells: Array[Vector3], cam: Camera3D, on_cell: Callable) -> void:
	await cast(parent, a, "fire", FIRE, 1.6)
	Sfx.play("dragon")
	var rig := dragon_rig(parent, false)
	var head := rig["head"] as Node3D
	var start := a + Vector3(0, 1.6, 0)
	var last := cells[cells.size() - 1]
	var dir := (last - a)
	dir.y = 0.0
	dir = dir.normalized()
	var end := last + dir * 1.2 + Vector3(0, 0.6, 0)
	var dur := 0.5 + 0.18 * cells.size()
	var el := 0.0
	var prev := start
	var crossed := 0
	var total := start.distance_to(end)
	while true:
		var s := clampf(el / dur, 0.0, 1.0)
		var p := start.lerp(end, s)
		p.y = lerpf(start.y, 0.55, smoothstep(0.0, 0.25, s)) + sin(s * TAU * 2.0) * 0.12 + smoothstep(0.85, 1.0, s) * 0.8
		head.position = p
		orient_head(rig, p - prev, cam)
		prev = p
		rig_step(rig, cam)
		while crossed < cells.size() and start.distance_to(Vector3(cells[crossed].x, start.y, cells[crossed].z)) <= s * total + 0.2:
			var c := cells[crossed]
			flames(parent, c, 24, 0.7, 2.2, 0.35, 0.9)
			sparks(parent, c + Vector3(0, 0.3, 0), 24, Color(1.0, 0.6, 0.2), 3.0)
			shock_ring(parent, c, Color(1.0, 0.45, 0.1), 0.8, 0.4)
			on_cell.call(crossed)
			crossed += 1
		if s >= 1.0:
			break
		await parent.get_tree().process_frame
		el += parent.get_process_delta_time()
	dismiss_rig(parent, rig)
	smoke(parent, last + Vector3(0, 0.8, 0), 12, 1.2, Color(0.62, 0.56, 0.52), 1.2, 0.8, 2.0)


# ------------------------------------------------------------------ 청룡 꼬리 후려치기 (azure dragon tail sweep)

## The azure dragon rears from a water seal at `pivot`; its tail sweeps an arc of `radius` across `hits`
## (world points), smacking each in turn (`on_hit(i)`), with a spray wall riding the tail. Awaitable.
static func tail_sweep(parent: Node, a: Vector3, pivot: Vector3, aim: Vector3, hits: Array[Vector3], cam: Camera3D, on_hit: Callable) -> void:
	await cast(parent, a, "water", WATER, 1.4)
	Sfx.play("dragon", 0.0, 1.15)
	Sfx.play("water", -3.0, 1.0, 0.3)
	seal(parent, pivot, "water", 2.4, Color(0.3, 0.8, 1.0), 2.0)
	sparks(parent, pivot + Vector3(0, 0.3, 0), 50, Color(0.7, 0.9, 1.0), 4.0, -6.0, 0.05)
	# head rises out of the seal and glares at the target
	var rig := dragon_rig(parent, true)
	var head := rig["head"] as Node3D
	head.position = pivot
	var rise := 0.0
	while rise < 0.45:
		head.position = pivot + Vector3(0, 0.2 + rise * 4.0, 0)
		orient_head(rig, (aim - pivot) * 0.05 + Vector3(0, 0.01, 0), cam)
		await parent.get_tree().process_frame
		rise += parent.get_process_delta_time()
	# the tail: a chain of segments swinging round the pivot
	var to_aim := aim - pivot
	to_aim.y = 0.0
	var radius := maxf(to_aim.length(), 1.2)
	var base_ang := atan2(to_aim.z, to_aim.x)
	var n := 30
	var segs: Array[Vector3] = []
	segs.resize(n)
	rig["width"] = 0.42
	var spray := emitter("smoke_sheet", 0.6, false, 4)
	spray.amount = 120
	spray.lifetime = 0.7
	spray.spread = 60.0
	spray.direction = Vector3.UP
	spray.initial_velocity_min = 1.0
	spray.initial_velocity_max = 2.5
	spray.gravity = Vector3(0, -5.0, 0)
	spray.color_ramp = Fx._ramp([Color(0.9, 0.97, 1.0, 0.85), Color(0.5, 0.75, 0.85, 0.0)], [0.0, 1.0])
	parent.add_child(spray)
	spray.emitting = true
	var hit_ang: Array[float] = []
	for h in hits:
		var d := h - pivot
		hit_ang.append(wrapf(atan2(d.z, d.x) - base_ang, -PI, PI))
	var done := {}
	var sweep_from := -1.7
	var sweep_to := 1.7
	var dur := 0.8
	var el := 0.0
	while true:
		var s := clampf(el / dur, 0.0, 1.0)
		var k := s * s * (3.0 - 2.0 * s)
		var tip_ang := lerpf(sweep_from, sweep_to, k)
		for i in n:
			var t := float(i) / (n - 1)
			var ang := base_ang + tip_ang - (1.0 - t) * 0.9 * signf(sweep_to - sweep_from)
			var r := radius * (0.25 + 0.85 * t)
			segs[i] = pivot + Vector3(cos(ang) * r, 0.35 + 0.9 * (1.0 - t) + sin(t * PI) * 0.25, sin(ang) * r)
		spray.position = segs[n - 1]
		# body: from the reared head down into the seal, then out along the sweeping tail
		var hp := head.global_position
		var body_pts: Array[Vector3] = []
		for kk in 8:
			var q := float(kk) / 8.0
			body_pts.append(hp.lerp(pivot + Vector3(0, 0.5, 0), q) + Vector3(sin(q * PI) * 0.25, 0, 0))
		body_pts.append_array(segs)
		body_draw(rig, body_pts, cam)
		for j in hits.size():
			if not done.has(j) and tip_ang >= hit_ang[j]:
				done[j] = true
				flash(parent, hits[j] + Vector3(0, 0.4, 0), Color(0.6, 0.9, 1.0), 1.8, 0.3)
				shock_ring(parent, hits[j], Color(0.6, 0.9, 1.0), 1.0, 0.4)
				sparks(parent, hits[j] + Vector3(0, 0.3, 0), 30, Color(0.7, 0.92, 1.0), 3.5, -6.0, 0.05)
				on_hit.call(j)
		if s >= 1.0:
			break
		await parent.get_tree().process_frame
		el += parent.get_process_delta_time()
	spray.emitting = false
	parent.get_tree().create_timer(1.0).timeout.connect(spray.queue_free)
	# the dragon sinks back into the water
	var tw2 := head.create_tween()
	tw2.tween_property(head, "position:y", pivot.y - 0.5, 0.5).set_ease(Tween.EASE_IN)
	await _wait(parent, 0.3)
	dismiss_rig(parent, rig)
	smoke(parent, pivot, 10, 1.2, Color(0.85, 0.92, 0.95), 0.4, 0.8, 1.6)


# ------------------------------------------------------------------ combo bits

## A crackling arc of current between two points (낙뢰 through water).
static func zap(parent: Node, a: Vector3, b: Vector3, cam: Camera3D) -> void:
	Sfx.play("thunder", -8.0, 1.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.7, 0.85, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _bolt_mesh(a, b, cam, 0.035, false)
	mi.material_override = m
	parent.add_child(mi)
	flash(parent, b, Color(0.6, 0.8, 1.0), 1.0, 0.25)
	var tw := mi.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func(): mi.visible = false)
	tw.tween_interval(0.05)
	tw.tween_callback(func(): mi.visible = true)
	tw.tween_interval(0.12)
	tw.tween_callback(mi.queue_free)


## Fire meets water: a hiss of white steam.
static func steam(parent: Node, pos: Vector3) -> void:
	Sfx.play("steam")
	smoke(parent, pos + Vector3(0, 0.1, 0), 16, 0.9, Color(0.95, 0.96, 0.97), 1.4, 0.4, 1.6)
	sparks(parent, pos + Vector3(0, 0.2, 0), 12, Color(0.9, 0.95, 1.0), 1.5, 0.5, 0.05)
