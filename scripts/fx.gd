class_name Fx
extends RefCounted
## Battle effects in ink: dust, wind streaks, impact splashes, shock rings, arrow volleys.


static func _quad_mat(add := false, tex_radial := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if tex_radial:
		var gt := GradientTexture2D.new()
		var gr := Gradient.new()
		gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		gt.gradient = gr
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		m.albedo_texture = gt
	return m


static func _ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(cols)
	g.offsets = PackedFloat32Array(offs)
	return g


static func _oneshot(parent: Node, p: CPUParticles3D, life: float) -> void:
	p.one_shot = true
	p.emitting = true
	parent.add_child(p)
	parent.get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)


## Puffs of dry earth kicked up by feet and hooves (ink-wash brown, soft).
static func dust(parent: Node, pos: Vector3, back: Vector3, amount := 8) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.28)
	q.material = _quad_mat()
	p.mesh = q
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 0.85
	p.position = pos + Vector3(0, 0.05, 0)
	p.direction = (back + Vector3(0, 0.6, 0)).normalized()
	p.spread = 40.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0, 0.15, 0)
	p.damping_min = 1.5
	p.damping_max = 2.5
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.color_ramp = _ramp([Color(0.55, 0.47, 0.36, 0.0), Color(0.5, 0.43, 0.33, 0.45), Color(0.6, 0.55, 0.47, 0.0)], [0.0, 0.2, 1.0])
	_oneshot(parent, p, p.lifetime)


## Long thin wind streaks trailing a charge (child of the moving block; toggled by `emitting`).
static func streaks() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.01, 0.38)
	var m := _quad_mat(false, false)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	q.material = m
	p.mesh = q
	p.amount = 18
	p.lifetime = 0.35
	p.local_coords = false
	p.emitting = false
	p.one_shot = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.35, 0.18, 0.1)
	p.position = Vector3(0, 0.25, -0.15)
	p.direction = Vector3(0, 0, -1)
	p.spread = 4.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3.ZERO
	p.particle_flag_align_y = true
	p.color_ramp = _ramp([Color(0.95, 0.93, 0.86, 0.0), Color(0.97, 0.95, 0.9, 0.45), Color(0.95, 0.93, 0.86, 0.0)], [0.0, 0.3, 1.0])
	return p


## The blow lands: ink splatter thrown along the hit, a red fleck or two, a flash and a shock ring.
static func impact(parent: Node, pos: Vector3, dir: Vector3, strong := 1.0, full := false) -> void:
	var ink := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	q.material = _quad_mat()
	ink.mesh = q
	ink.amount = int(26 * strong)
	ink.lifetime = 0.6
	ink.explosiveness = 1.0
	ink.position = pos
	ink.direction = (dir + Vector3(0, 0.7, 0)).normalized()
	ink.spread = 55.0
	ink.initial_velocity_min = 1.5 * strong
	ink.initial_velocity_max = 3.8 * strong
	ink.gravity = Vector3(0, -7.0, 0)
	ink.scale_amount_min = 0.5
	ink.scale_amount_max = 1.6
	ink.color_ramp = _ramp([Color(0.05, 0.04, 0.04, 1.0), Color(0.45, 0.04, 0.03, 0.9), Color(0.05, 0.04, 0.04, 0.0)], [0.0, 0.5, 1.0])
	_oneshot(parent, ink, ink.lifetime)
	if not full:
		return
	# white flash
	var fl := CPUParticles3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(0.9, 0.9) * strong
	fq.material = _quad_mat(true)
	fl.mesh = fq
	fl.amount = 1
	fl.lifetime = 0.16
	fl.explosiveness = 1.0
	fl.position = pos
	fl.gravity = Vector3.ZERO
	fl.initial_velocity_max = 0.0
	fl.color_ramp = _ramp([Color(1, 0.95, 0.8, 0.9), Color(1, 0.9, 0.7, 0.0)], [0.0, 1.0])
	_oneshot(parent, fl, fl.lifetime)
	# brush-stroke shock ring on the ground
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.42
	t.outer_radius = 0.5
	ring.mesh = t
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.08, 0.07, 0.06, 0.7)
	ring.material_override = rm
	ring.position = Vector3(pos.x, pos.y - 0.3, pos.z)
	ring.scale = Vector3(0.3, 0.05, 0.3)
	parent.add_child(ring)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(1.3, 0.05, 1.3) * strong, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(rm, "albedo_color:a", 0.0, 0.35)
	tw.tween_callback(ring.queue_free)


static var _arrow_mesh: ArrayMesh


## Arrow: dark shaft, steel head, pale fletching (pointing +Z, ~0.26 long).
static func arrow_mesh() -> ArrayMesh:
	if _arrow_mesh:
		return _arrow_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := [[Vector3(0.006, 0.006, 0.24), Vector3(0, 0, 0), Color(0.12, 0.09, 0.07)],
		[Vector3(0.016, 0.004, 0.04), Vector3(0, 0, 0.13), Color(0.7, 0.7, 0.72)],
		[Vector3(0.03, 0.002, 0.05), Vector3(0, 0, -0.1), Color(0.88, 0.86, 0.8)],
		[Vector3(0.002, 0.03, 0.05), Vector3(0, 0, -0.1), Color(0.88, 0.86, 0.8)]]
	for pp in parts:
		var bm := BoxMesh.new()
		bm.size = pp[0]
		var arr := bm.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in idx:
			st.set_color(pp[2])
			st.set_normal(nrm[i])
			st.add_vertex(v[i] + pp[1])
	_arrow_mesh = st.commit()
	return _arrow_mesh


## A volley: arrows loosed from each point in `from` (staggered), arcing onto `to`; the ones that
## land stick in the ground for a moment. Awaitable: returns when the first arrows strike.
static func volley(parent: Node, from: Array[Vector3], to: Vector3, n := 7) -> void:
	var dur := 0.6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	var mesh := arrow_mesh()
	var arrows: Array[MeshInstance3D] = []
	var starts: Array[Vector3] = []
	var ends: Array[Vector3] = []
	var delays: Array[float] = []
	for i in n:
		var ar := MeshInstance3D.new()
		ar.mesh = mesh
		ar.material_override = m
		ar.visible = false
		parent.add_child(ar)
		arrows.append(ar)
		starts.append(from[i % from.size()])
		ends.append(to + Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35)))
		delays.append(randf_range(0.0, 0.12))
	var tree := parent.get_tree()
	var el := 0.0
	var arc := clampf(from[0].distance_to(to) * 0.35, 0.6, 2.2)
	while true:
		var all_done := true
		for i in n:
			var s := clampf((el - delays[i]) / dur, 0.0, 1.0)
			if s < 1.0:
				all_done = false
			arrows[i].visible = el >= delays[i]
			var p := starts[i].lerp(ends[i], s) + Vector3(0, sin(s * PI) * arc, 0)
			var s2 := minf(s + 0.02, 1.0)
			var p2 := starts[i].lerp(ends[i], s2) + Vector3(0, sin(s2 * PI) * arc, 0)
			if s >= 1.0:
				p2 = p + (ends[i] - starts[i]).normalized() * 0.1 + Vector3(0, -0.12, 0)
			arrows[i].position = p
			if (p2 - p).length() > 0.0001:
				arrows[i].look_at(p2, Vector3.UP)
		if all_done:
			break
		await tree.process_frame
		el += parent.get_process_delta_time()
	# stuck arrows fade out a little later
	for ar in arrows:
		var tw := ar.create_tween()
		tw.tween_interval(0.9)
		tw.tween_property(ar, "scale", Vector3(1, 1, 0.01), 0.3)
		tw.tween_callback(ar.queue_free)


## 계략 (stratagem): paper talismans spiral up from the strategist and stream to the target, where
## an ink vortex wells up and bursts. Awaitable: returns at the burst.
static func stratagem(parent: Node, a: Vector3, b: Vector3) -> void:
	var tree := parent.get_tree()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.06, 0.12)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_color = Color(0.92, 0.86, 0.62)
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = pm
	var cards: Array[MeshInstance3D] = []
	for i in 6:
		var c := MeshInstance3D.new()
		c.mesh = qm
		parent.add_child(c)
		cards.append(c)
	# ink vortex at the target (grows while the talismans fly)
	var vortex := CPUParticles3D.new()
	var vq := QuadMesh.new()
	vq.size = Vector2(0.22, 0.22)
	vq.material = _quad_mat()
	vortex.mesh = vq
	vortex.amount = 40
	vortex.lifetime = 0.9
	vortex.position = b + Vector3(0, 0.05, 0)
	vortex.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	vortex.emission_ring_axis = Vector3.UP
	vortex.emission_ring_radius = 0.45
	vortex.emission_ring_inner_radius = 0.3
	vortex.emission_ring_height = 0.0
	vortex.direction = Vector3.UP
	vortex.spread = 10.0
	vortex.initial_velocity_min = 0.6
	vortex.initial_velocity_max = 1.1
	vortex.orbit_velocity_min = 0.8
	vortex.orbit_velocity_max = 1.2
	vortex.radial_accel_min = -1.5
	vortex.radial_accel_max = -0.8
	vortex.gravity = Vector3.ZERO
	vortex.color_ramp = _ramp([Color(0.06, 0.05, 0.08, 0.0), Color(0.1, 0.08, 0.16, 0.75), Color(0.2, 0.1, 0.3, 0.0)], [0.0, 0.3, 1.0])
	parent.add_child(vortex)
	var el := 0.0
	var dur := 0.9
	while true:
		if el > dur:
			break
		for i in cards.size():
			var s := clampf(el / dur - i * 0.05, 0.0, 1.0)
			var ang := s * 9.0 + i * TAU / cards.size()
			var r := 0.25 * (1.0 - s) + 0.08
			var p := a.lerp(b + Vector3(0, 0.4, 0), smoothstep(0.15, 1.0, s)) + Vector3(cos(ang) * r, sin(s * PI) * 0.8, sin(ang) * r)
			cards[i].position = p
		await tree.process_frame
		el += parent.get_process_delta_time()
	for c in cards:
		c.queue_free()
	vortex.emitting = false
	tree.create_timer(1.2).timeout.connect(vortex.queue_free)
	impact(parent, b + Vector3(0, 0.35, 0), Vector3.UP, 1.3)


## 수계: a wall of water bursts over `cells` (world centres), foam and spray riding its front.
## Awaitable: returns when the water has spread.
static func flood(parent: Node, src: Vector3, cells: Array[Vector3]) -> void:
	var tree := parent.get_tree()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.22, 0.40, 0.46, 0.75)
	var sheets: Array[MeshInstance3D] = []
	for c in cells:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(1.05, 1.05)
		mi.mesh = pm
		mi.material_override = m
		mi.position = c + Vector3(0, 0.02, 0)
		mi.scale = Vector3(0.05, 1, 0.05)
		parent.add_child(mi)
		sheets.append(mi)
		var d := src.distance_to(c)
		var tw := mi.create_tween()
		tw.tween_interval(d * 0.12)
		tw.tween_property(mi, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(mi, "position:y", c.y + 0.12, 0.25)
		# spray at the front
		var p := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.14, 0.14)
		q.material = _quad_mat()
		p.mesh = q
		p.amount = 14
		p.lifetime = 0.7
		p.explosiveness = 0.9
		p.one_shot = true
		p.emitting = false
		p.position = c + Vector3(0, 0.15, 0)
		p.direction = Vector3(0, 1, 0)
		p.spread = 50.0
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 1.8
		p.gravity = Vector3(0, -5, 0)
		p.color_ramp = _ramp([Color(0.9, 0.95, 0.95, 0.9), Color(0.6, 0.75, 0.8, 0.0)], [0.0, 1.0])
		parent.add_child(p)
		tw.parallel().tween_callback(func(): p.emitting = true)
		tree.create_timer(d * 0.12 + 1.5).timeout.connect(p.queue_free)
	await tree.create_timer(1.1).timeout
	for mi in sheets:   # the burst drains; the terrain shader keeps the standing water
		var tw := mi.create_tween()
		tw.tween_property(m, "albedo_color:a", 0.0, 0.8)
		tw.tween_callback(mi.queue_free)


## 낙석: boulders tumble from `a` down onto `b` (bouncing, spinning, trailing dust); returns when they land.
static func rockfall(parent: Node, a: Vector3, b: Vector3, n := 5) -> void:
	Sfx.play("rock")
	var tree := parent.get_tree()
	var scene := load("res://assets/field/rock_small.glb") as PackedScene
	var rocks: Array[Node3D] = []
	var ends: Array[Vector3] = []
	var starts: Array[Vector3] = []
	for i in n:
		var r := scene.instantiate() as Node3D
		r.scale = Vector3.ONE * randf_range(1.6, 3.0)
		r.position = a + Vector3(randf_range(-0.4, 0.4), 0.2 + randf() * 0.3, randf_range(-0.4, 0.4))
		parent.add_child(r)
		Toon.apply(r, Toon.outline_material(0.012))
		var trail := FxSkill.emitter("smoke_sheet", 0.4, false, 4)
		trail.amount = 24
		trail.lifetime = 0.8
		trail.spread = 180.0
		trail.initial_velocity_max = 0.2
		trail.gravity = Vector3(0, 0.2, 0)
		trail.color_ramp = _ramp([Color(0.55, 0.47, 0.36, 0.0), Color(0.5, 0.43, 0.33, 0.6), Color(0.6, 0.55, 0.47, 0.0)], [0.0, 0.2, 1.0])
		r.add_child(trail)
		trail.emitting = true
		rocks.append(r)
		starts.append(r.position)
		ends.append(b + Vector3(randf_range(-0.45, 0.45), 0.08, randf_range(-0.45, 0.45)))
	var dur := 0.9
	var el := 0.0
	var landed := {}
	while landed.size() < n:
		for i in n:
			if landed.has(i):
				continue
			var s := clampf((el - i * 0.06) / dur, 0.0, 1.0)
			var bounce := absf(sin(s * PI * 3.0)) * (1.0 - s) * 0.6
			rocks[i].position = starts[i].lerp(ends[i], s * s * (3.0 - 2.0 * s)) + Vector3(0, bounce, 0)
			rocks[i].rotation += Vector3(0.25, 0.08, 0.18)
			if s >= 1.0:
				landed[i] = true
				dust(parent, ends[i], Vector3.UP, 6)
		await tree.process_frame
		el += parent.get_process_delta_time()
	for r in rocks:
		var tw := r.create_tween()
		tw.tween_interval(0.6)
		tw.tween_property(r, "scale", Vector3.ONE * 0.01, 0.4)
		tw.tween_callback(r.queue_free)
