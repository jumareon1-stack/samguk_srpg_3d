extends SceneTree
## Debug: spawn each effect building block side by side and save a screenshot.
func _init() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var cam := Camera3D.new()
	cam.position = Vector3(3, 2.5, 7)
	root.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(3, 0.6, 0))
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(l)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.8, 0.85, 0.9)
	env.environment.glow_enabled = true
	env.environment.glow_intensity = 0.35
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	root.add_child(env)
	await process_frame
	var mode := OS.get_cmdline_user_args()[1]
	if OS.has_environment("SLOW"):
		Engine.time_scale = 0.35
	if mode == "blocks":
		FxSkill.sparks(root, Vector3(0, 0.5, 0), 40, Color(0.7, 0.9, 1.0), 2.0, -2.0, 0.05)
		FxSkill.smoke(root, Vector3(1.5, 0.3, 0), 10, 0.8, Color(0.8, 0.85, 0.9), 0.5, 0.3, 2.0)
		FxSkill.flames(root, Vector3(3, 0.0, 0), 20, 0.6, 1.0, 0.2, 1.5)
		FxSkill.seal(root, Vector3(4.5, 0, 0), "water", 1.2, FxSkill.WATER, 2.0)
		FxSkill.flash(root, Vector3(6, 0.6, 0), Color(0.7, 0.9, 1.0), 1.5, 2.0)
	elif mode == "seal18":
		FxSkill.seal(root, Vector3(1, 0, -1), "water", 1.8, FxSkill.WATER, 1.0)
	elif mode == "sparks":
		FxSkill.sparks(root, Vector3(1, 0.4, -1), 60, Color(0.7, 0.9, 1.0), 4.5, -7.0, 0.05)
	elif mode.begins_with("spout"):
		var col := FxSkill.emitter("smoke_sheet", 0.55, false, 4)
		col.amount = 70
		col.lifetime = 0.9
		col.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		col.emission_sphere_radius = 0.25
		col.direction = Vector3.UP
		col.spread = 6.0
		col.initial_velocity_min = 3.5
		col.initial_velocity_max = 5.0
		col.gravity = Vector3(0, -6.0, 0)
		if mode == "spout_noramp":
			pass
		else:
			col.color_ramp = Fx._ramp([Color(1, 0, 0, 0.0), Color(1, 0, 0, 0.85), Color(1, 0, 0, 0.0)], [0.0, 0.2, 1.0])
		FxSkill.oneshot(root, col, Vector3(1, 0, -1))
	elif mode == "impact":
		FxSkill.flash(root, Vector3(0, 0.5, 0), Color(0.7, 0.9, 1.0), 2.5, 0.4)
		FxSkill.shock_ring(root, Vector3(1.5, 0, 0), Color(0.7, 0.9, 1.0), 2.0, 0.6)
		FxSkill.sparks(root, Vector3(3, 0.2, 0), 90, Color(0.75, 0.92, 1.0), 5.0, -8.0, 0.05)
		FxSkill.smoke(root, Vector3(4.5, 0, 0), 14, 1.4, Color(0.85, 0.92, 0.95), 0.3, 1.2, 2.0)
		var burst := FxSkill.emitter("smoke_sheet", 0.8, false, 4)
		burst.amount = 50
		burst.lifetime = 1.0
		burst.direction = Vector3.UP
		burst.spread = 50.0
		burst.initial_velocity_min = 2.0
		burst.initial_velocity_max = 4.0
		burst.gravity = Vector3(0, -6.0, 0)
		FxSkill.oneshot(root, burst, Vector3(6, 0.1, 0))
	elif mode == "smokes":
		for k in 4:
			var sm := FxSkill.smoke(root, Vector3(k * 1.6, 0, 0), 14, 1.0, Color(0.85, 0.92, 0.95), 0.3, 0.6, 2.0)
			if k == 1:
				sm.scale_amount_curve = null
			elif k == 2:
				sm.damping_min = 0.0
				sm.damping_max = 0.0
			elif k == 3:
				sm.anim_speed_min = 0.0
				sm.anim_speed_max = 0.0
				sm.anim_offset_max = 0.0
	elif mode == "cast":
		FxSkill.cast(root, Vector3(3, 0, 0), "water", FxSkill.WATER)
	elif mode == "water":
		FxSkill.water(root, Vector3(0, 0, 0), Vector3(1, 0, -1), Vector3(5, 0, 0))
	var wait := float(OS.get_cmdline_user_args()[2])
	var el := 0.0
	while el < wait:
		await process_frame
		el += root.get_process_delta_time()
	for n in root.find_children("*", "", true, false):
		var info: String = n.get_class() + " " + str(n.name)
		if n is CPUParticles3D:
			var cp := n as CPUParticles3D
			info += " mesh=%s mat=%s amount=%d emitting=%s pos=%s" % [cp.mesh, (cp.mesh as PrimitiveMesh).material if cp.mesh is PrimitiveMesh else null, cp.amount, cp.emitting, cp.global_position]
		elif n is MeshInstance3D:
			info += " mesh=%s pos=%s" % [(n as MeshInstance3D).mesh, (n as Node3D).global_position]
		print(info)
	var img := get_root().get_texture().get_image()
	img.save_png(OS.get_cmdline_user_args()[0])
	quit()
