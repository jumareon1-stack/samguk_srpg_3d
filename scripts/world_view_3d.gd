extends Node3D
## 월드맵 3D 보기: 대륙을 수묵 지형으로. assets/world/height.png (tools/world/bake_world.py 가 geo.json 으로 굽는다:
## r 높이, g 물, b 땅) 를 셰이더가 정점 높이·색으로 쓰고, 그 위에 도시 모형·지명·길·판도 물들임·행군 군기.
## 지도 단위 1 = 0.1 m. world_view_2d.gd 와 같은 인터페이스(setup/set_active/focus/get_focus/refresh_control/march/mark).

const HEIGHT_PNG := "res://assets/world/height.png"
const U := 0.1                      # metres per map unit
const HSCALE := 3.2
const PAPER := Color(0.9, 0.86, 0.76)
const INK := Color(0.14, 0.11, 0.08)

var w: Node
var cam: Camera3D
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _himg: Image
var _terr_img: Image
var _terr_tex: ImageTexture
var _mat: ShaderMaterial
var _place_nodes: Dictionary = {}   # id -> Node3D (its roof / flag gets the faction colour)
var _armies: Node3D
var _marks: Dictionary = {}
var _focus := Vector2.ZERO          # map units
var _zoom := 1.0


func setup(world: Node) -> void:
	w = world
	var size: Vector2 = w.map_size() * U
	if ResourceLoader.exists(HEIGHT_PNG):
		_himg = (load(HEIGHT_PNG) as Texture2D).get_image()
	else:
		_himg = Image.create(64, 64, false, Image.FORMAT_RGB8)
		_himg.fill(Color(0.1, 0, 1))
	if _himg.is_compressed():
		_himg.decompress()
	# ground
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = mini(_himg.get_width() - 1, 520)
	pm.subdivide_depth = mini(_himg.get_height() - 1, 480)
	var ground := MeshInstance3D.new()
	ground.mesh = pm
	ground.position = Vector3(size.x * 0.5, 0, size.y * 0.5)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/world_terrain.gdshader")
	_mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(_himg))
	_mat.set_shader_parameter("noise_tex", InkTerrain.make_noise())
	_mat.set_shader_parameter("world_size", size)
	_mat.set_shader_parameter("height_scale", HSCALE)
	_terr_img = Image.create(260, 242, false, Image.FORMAT_RGBA8)
	_terr_tex = ImageTexture.create_from_image(_terr_img)
	_mat.set_shader_parameter("territory_tex", _terr_tex)
	ground.material_override = _mat
	ground.extra_cull_margin = 50.0
	add_child(ground)
	# a paper sheet far below so the edges never show void
	var under := MeshInstance3D.new()
	var um := PlaneMesh.new()
	um.size = size * 4.0
	under.mesh = um
	under.position = Vector3(size.x * 0.5, -0.3, size.y * 0.5)
	var umat := StandardMaterial3D.new()
	umat.albedo_color = PAPER       # the sheet continues as blank paper past the map's edge
	umat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	under.material_override = umat
	add_child(under)
	_build_light()
	_build_routes()
	_build_places()
	_armies = Node3D.new()
	add_child(_armies)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 800.0
	add_child(cam)
	refresh_control()
	focus(w.map_size() * 0.5, 1.0, 0.0)


func _build_light() -> void:
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = PAPER
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.82, 0.75)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = PAPER
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	_env.environment = env
	add_child(_env)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48, -35, 0)
	_sun.light_energy = 0.9
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 220.0
	add_child(_sun)


func set_active(on: bool) -> void:
	visible = on
	if on:
		cam.make_current()
		if _env.get_parent() == null:
			add_child(_env)
	else:
		cam.clear_current(false)
		if _env.get_parent() == self:
			remove_child(_env)       # the 2D view keeps its own clear colour


## Ground height (metres) under a map-unit point.
func ground_y(p: Vector2) -> float:
	var x := clampi(int(p.x / w.map_size().x * _himg.get_width()), 0, _himg.get_width() - 1)
	var y := clampi(int(p.y / w.map_size().y * _himg.get_height()), 0, _himg.get_height() - 1)
	var c := _himg.get_pixel(x, y)
	return c.r * HSCALE if c.b >= 0.5 else 0.0


func at3(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x * U, ground_y(p) + lift, p.y * U)


func focus(p: Vector2, zoom: float, dur: float) -> void:
	_focus = p
	_zoom = zoom
	for id in _place_nodes:        # small places only show their names close up
		for c in (_place_nodes[id] as Node3D).get_children():
			if c is Label3D and c.get_meta("minor", false):
				c.visible = zoom >= 2.4
	var dist := 120.0 / maxf(zoom, 0.3)
	var pitch := deg_to_rad(lerpf(62.0, 48.0, clampf((zoom - 1.0) / 4.0, 0.0, 1.0)))
	var target := _clamp_target(p * U, dist, pitch)
	var pos := target + Vector3(0, sin(pitch), cos(pitch)) * dist
	var xf := Transform3D(Basis(), pos).looking_at(target, Vector3.UP)
	if dur <= 0.0 or not visible:
		cam.transform = xf
		return
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(cam, "transform", xf, dur)
	await tw.finished


## Keep the framed ground on the map: the far (north) edge of the view, the near (south) edge and
## the sides at the target's distance must stay inside the sheet when zoomed in.
func _clamp_target(t: Vector2, dist: float, pitch: float) -> Vector3:
	var size: Vector2 = w.map_size() * U
	var half_v := deg_to_rad(cam.fov * 0.5) if cam else deg_to_rad(20.0)
	var h := dist * sin(pitch)
	var back := dist * cos(pitch)                     # camera sits this far south of the target
	var far_dep := maxf(pitch - half_v, deg_to_rad(8.0))
	var near_dep := minf(pitch + half_v, deg_to_rad(89.0))
	var north := h / tan(far_dep) - back              # view reaches this far north of the target
	var south := back - h / tan(near_dep)             # and this far south
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var side := dist * tan(half_v) * aspect           # half width at the target
	var out := t
	out.x = size.x * 0.5 if side * 2.0 >= size.x else clampf(t.x, side, size.x - side)
	var slack := size.y * 0.07                        # a strip of faded paper at the edge is fine
	out.y = size.y * 0.5 if north + south >= size.y else clampf(t.y, north - slack, size.y - south + slack)
	return Vector3(out.x, 0.0, out.y)


func get_focus() -> Array:
	return [_focus, _zoom]


## 이야기와 상관없는 곳은 이야기 동안 숨긴다.
func refresh_story() -> void:
	for id in _place_nodes:
		(_place_nodes[id] as Node3D).visible = w.story_places.is_empty() or w.story_places.has(id)


# ------------------------------------------------------------------ places, routes, territory

func _build_places() -> void:
	for id in w.places:
		var p: Dictionary = w.places[id]
		var kind := String(p.get("kind", "town"))
		var mp: Vector2 = w.place_pos(id)
		var n := Node3D.new()
		n.position = at3(mp)
		add_child(n)
		var s := {"capital": 1.3, "city": 1.0, "pass": 0.8, "port": 0.7, "town": 0.55}.get(kind, 0.5) as float
		if kind == "battlefield":
			var x := _box(Vector3(0.6, 0.06, 0.12), Color(0.6, 0.1, 0.05))
			x.rotation_degrees.y = 45
			n.add_child(x)
			var x2 := _box(Vector3(0.6, 0.06, 0.12), Color(0.6, 0.1, 0.05))
			x2.rotation_degrees.y = -45
			n.add_child(x2)
		elif kind == "ford":
			var d := _box(Vector3(0.35, 0.05, 0.35), Color(0.25, 0.3, 0.32))
			n.add_child(d)
		else:
			# walled town: wall ring (box), keep, roof coloured by owner
			if kind in ["capital", "city", "town"]:
				n.add_child(_box(Vector3(s, s * 0.25, s), Color(0.55, 0.5, 0.42), Vector3(0, s * 0.125, 0)))
			else:   # pass: a wall across
				n.add_child(_box(Vector3(s * 1.6, s * 0.4, s * 0.25), Color(0.5, 0.46, 0.4), Vector3(0, s * 0.2, 0)))
			var roof := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = s * 0.45
			cm.height = s * 0.35
			cm.radial_segments = 4
			roof.mesh = cm
			roof.position = Vector3(0, s * 0.25 + (s * 0.4 if kind == "pass" else s * 0.2), 0)
			roof.rotation_degrees.y = 45
			var rm := StandardMaterial3D.new()
			rm.albedo_color = INK
			roof.material_override = rm
			roof.name = "roof"
			n.add_child(roof)
		var lb := Label3D.new()
		lb.text = String(p.get("name", id))
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = true
		lb.pixel_size = 0.0006 if kind in ["capital", "city"] else 0.00048
		lb.font_size = 32
		lb.set_meta("minor", not kind in ["capital", "city", "pass"])
		lb.outline_size = 10
		lb.modulate = INK
		lb.outline_modulate = Color(PAPER, 0.9)
		lb.position = Vector3(0, s * 0.9 + 0.3, 0)
		n.add_child(lb)
		_place_nodes[id] = n


func _box(sz: Vector3, col: Color, at := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	m.mesh = bm
	m.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 1.0
	m.material_override = mat
	return m


## Roads as ribbons draped over the ground (dashed look comes from alternating segments).
func _build_routes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in w.routes:
		var kind := String(r.get("kind", "road"))
		var col := Color(0.32, 0.2, 0.1, 0.8) if kind in ["road", "mountain"] else Color(0.15, 0.3, 0.42, 0.7)
		var wid := 0.12 if kind == "road" else 0.08
		var pts: PackedVector2Array = w.route_pts(String(r["a"]), String(r["b"]))
		var dense := PackedVector2Array()
		for i in pts.size() - 1:
			var seg := pts[i].distance_to(pts[i + 1])
			var n := maxi(1, int(seg / 4.0))
			for k in n:
				dense.append(pts[i].lerp(pts[i + 1], float(k) / n))
		dense.append(pts[pts.size() - 1])
		for i in dense.size() - 1:
			if kind == "mountain" and i % 2 == 1:
				continue
			var a := at3(dense[i], 0.05)
			var b := at3(dense[i + 1], 0.05)
			var side := (b - a).cross(Vector3.UP).normalized() * wid * 0.5
			st.set_color(col)
			for v in [a - side, a + side, b + side, a - side, b + side, b - side]:
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	add_child(mi)


func refresh_control() -> void:
	_terr_img.fill(Color(0, 0, 0, 0))
	var sx: float = float(_terr_img.get_width()) / w.map_size().x
	for id in Campaign.control:
		if not w.places.has(id):
			continue
		var f := String(Campaign.control[id])
		var c: Color = w.faction_color(f)
		var mp: Vector2 = w.place_pos(id) * sx
		var kind := String(w.places[id].get("kind", "town"))
		var r := (38.0 if kind in ["capital", "city"] else 24.0) * sx
		for y in range(int(mp.y - r), int(mp.y + r) + 1):
			for x in range(int(mp.x - r), int(mp.x + r) + 1):
				if x < 0 or y < 0 or x >= _terr_img.get_width() or y >= _terr_img.get_height():
					continue
				var d := Vector2(x, y).distance_to(mp) / r
				if d >= 1.0:
					continue
				var a := (1.0 - d * d)
				var old := _terr_img.get_pixel(x, y)
				if a > old.a:
					_terr_img.set_pixel(x, y, Color(c, a))
	_terr_tex.update(_terr_img)
	for id in _place_nodes:
		var roof := (_place_nodes[id] as Node3D).get_node_or_null("roof") as MeshInstance3D
		if roof:
			var f := String(Campaign.control.get(id, ""))
			(roof.material_override as StandardMaterial3D).albedo_color = w.faction_color(f) if f != "" else INK


# ------------------------------------------------------------------ armies and marks

var _army_n := 0                    # alternate army label sides so two armies side by side don't overlap
var _chips: Array = []              # [army Node3D, PanelContainer, side] — army names drawn as 2D paper tags
var _chip_layer: CanvasLayer


## Army name as a small paper tag on screen (Label3D outlines can't mask the place names below:
## the MSDF font caps the outline width). First army to the right of its flag, the next to the left.
func _add_chip(a: Node3D, label: String) -> void:
	if _chip_layer == null:
		_chip_layer = CanvasLayer.new()
		_chip_layer.layer = 1
		add_child(_chip_layer)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER, 0.92)
	sb.border_color = Color(INK, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	pc.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", INK)
	pc.add_child(l)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip_layer.add_child(pc)
	_chips.append([a, pc, _army_n % 2])
	_army_n += 1


func _process(_dt: float) -> void:
	if _chips.is_empty() or cam == null:
		return
	var keep: Array = []
	for c in _chips:
		var a: Node3D = c[0]
		var pc: PanelContainer = c[1]
		if not is_instance_valid(a):
			pc.queue_free()
			continue
		keep.append(c)
		var top := a.global_position + Vector3(0, 1.4, 0)
		var on := is_visible_in_tree() and a.is_visible_in_tree() and not cam.is_position_behind(top)
		pc.visible = on
		if on:
			var sp := cam.unproject_position(top)
			var sz := pc.get_combined_minimum_size()
			pc.position = (sp + Vector2(14, -sz.y * 0.5)) if int(c[2]) == 0 else (sp + Vector2(-sz.x - 10, sz.y * 0.4))
	_chips = keep


func _banner(faction: String, label: String) -> Node3D:
	var a := Node3D.new()
	var col: Color = w.faction_color(faction)
	a.add_child(_box(Vector3(0.05, 1.4, 0.05), INK, Vector3(0, 0.7, 0)))
	var flag := _box(Vector3(0.75, 0.55, 0.03), col, Vector3(0.4, 1.1, 0))
	a.add_child(flag)
	var hz := Label3D.new()
	hz.text = String(w.factions.get(faction, {}).get("hanja", "軍"))
	hz.font_size = 96
	hz.pixel_size = 0.004
	hz.modulate = Color(0.97, 0.94, 0.86)
	hz.outline_size = 0
	hz.position = Vector3(0.4, 1.1, 0.03)
	a.add_child(hz)
	var hz2 := hz.duplicate() as Label3D
	hz2.position.z = -0.03
	hz2.rotation_degrees.y = 180
	a.add_child(hz2)
	# a few troop blocks at the foot
	for k in 3:
		a.add_child(_box(Vector3(0.22, 0.12, 0.22), col.darkened(0.3), Vector3(-0.3 + k * 0.3, 0.06, 0.35)))
	if label != "":
		_add_chip(a, label)
	return a


func march(faction: String, label: String, pts: PackedVector2Array, dur: float, stay: bool, _shown: bool, m := {}, wet := PackedByteArray()) -> void:
	if pts.is_empty():
		return
	var a := _banner(faction, label)
	a.scale = Vector3.ONE * 2.2
	_armies.add_child(a)
	a.position = at3(pts[0])
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var tw := create_tween()
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		var n := maxi(1, int(seg / 6.0))       # sub-steps so it follows the ground
		for k in range(1, n + 1):
			tw.tween_property(a, "position", at3(pts[i - 1].lerp(pts[i], float(k) / n)), dur * seg / maxf(total, 0.001) / n)
	await tw.finished
	if not stay:
		a.queue_free()


func mark(place: String, icon: String) -> void:
	if _marks.has(place):
		(_marks[place] as Node3D).queue_free()
	var col := {"battle": Color(0.7, 0.1, 0.05), "fire": Color(0.9, 0.35, 0.05), "flag": Color(0.2, 0.2, 0.2)}.get(icon, Color(0.7, 0.1, 0.05)) as Color
	var lb := Label3D.new()
	lb.text = {"battle": "戰", "fire": "火", "flag": "旗"}.get(icon, "戰") as String
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.fixed_size = true
	lb.no_depth_test = true
	lb.pixel_size = 0.0008
	lb.font_size = 48
	lb.modulate = Color(0.98, 0.95, 0.88)
	lb.outline_size = 22
	lb.outline_modulate = col
	lb.position = at3(w.place_pos(place), 0.6)
	# 지명 바로 왼쪽에 붙인다 (지명이 길면 그만큼 더 왼쪽) — 군기는 오른쪽에 선다
	var pname := String(w.places.get(place, {}).get("name", ""))
	lb.offset = Vector2(-(29.0 + 8.5 * pname.length()), 14)
	lb.render_priority = 2
	_armies.add_child(lb)
	_marks[place] = lb
