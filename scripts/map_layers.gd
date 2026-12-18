class_name MapLayers
extends RefCounted
## Assembles a battle map from data in three layers (전기판-style split):
##   1. Field      – the walkable grid ground + dressing scattered by terrain type (trees, small rocks)
##   2. Structures – single pieces placed on cells by the map data (houses, tents, palisade, bridge ...)
##   3. Backdrop   – everything outside the grid; no game rules (ground fading to paper, scatter, mountains)

const FIELD_DIR := "res://assets/field/"
const STRUCT_DIR := "res://assets/structures/"
const BACKDROP_DIR := "res://data/backdrops/"

## default camera (set by the battle before building) — painted backdrop layers are placed to fill
## the top of this view: {dist, pitch, fov} in tiles / degrees
static var view := {"dist": 20.0, "pitch": 34.0, "fov": 32.0}
## painted ink trees (NovelAI) used as camera-facing cards instead of the low-poly trees, when present
const TREE_SPRITES := {"round": ["tree_round", "tree_bamboo"], "pine": ["tree_pine"]}
const TREE_SPRITE_DIR := "res://assets/field/sprites/"


## Regional look: "painted/x.glb" becomes "painted/<style>/x.glb" when that variant exists
## (style = the structure's "style", else the map's "region"; 서량 xiliang, 서촉 shu, 형주 jingzhou,
## 강동 jiangdong; none = 강북 default kit).
static func styled(glb: String, style: String) -> String:
	if style != "" and glb.begins_with("painted/"):
		var v := "painted/%s/%s" % [style, glb.trim_prefix("painted/")]
		if ResourceLoader.exists(STRUCT_DIR + v):
			return v
	return glb


## A model as one merged mesh, so copies of it are drawn together (scripts/mesh_merge.gd).
static func _piece(path: String) -> Node3D:
	return MeshMerge.instance(path)


static func _rng_for(c: Vector2i, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3i(c.x, c.y, salt))
	return r


static func _tree(r: RandomNumberGenerator, kind := "") -> Node3D:
	if ResourceLoader.exists(TREE_SPRITE_DIR + "tree_pine.png"):
		var pool: Array = TREE_SPRITES["pine"] if kind == "tree_pine" else (TREE_SPRITES["round"] + TREE_SPRITES["pine"])
		return _tree_card(r, String(pool[r.randi_range(0, pool.size() - 1)]))
	if kind == "":
		kind = ["tree_round_a", "tree_round_b", "tree_pine"][r.randi_range(0, 2)]
	var t := _piece(FIELD_DIR + kind + ".glb")
	var s := r.randf_range(0.85, 1.15)
	t.scale = Vector3(s, s, s)
	t.rotation.y = r.randf() * TAU
	return t


static func _tree_card(r: RandomNumberGenerator, name: String) -> Node3D:
	var s := Sprite3D.new()
	s.texture = load(TREE_SPRITE_DIR + name + ".png")
	var h := r.randf_range(1.0, 1.35)
	s.pixel_size = h / s.texture.get_height()
	s.offset = Vector2(0, s.texture.get_height() * 0.5)   # base of the trunk on the ground
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.alpha_scissor_threshold = 0.3
	s.shaded = false
	s.flip_h = r.randf() < 0.5
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 담채: a light wash over the ink foliage — mostly mineral green, some indigo, the odd ochre tree
	var w := r.randf()
	s.modulate = Color(0.78, 0.95, 0.84) if w < 0.6 else (Color(0.80, 0.90, 1.0) if w < 0.88 else Color(1.0, 0.88, 0.70))
	return s


static func _place(parent: Node3D, n: Node3D, grid: BattleGrid, x: float, z: float) -> void:
	n.position = Vector3(x, InkTerrain.height_at(grid, x, z), z)
	parent.add_child(n)
	n.add_to_group("dressing")      # 화계 chars them, 낙석 can knock them over


# ------------------------------------------------------------------ 1. field

## Reads the backdrop preset once; its ring of peaks shapes the ground height outside the grid.
static func prepare(grid: BattleGrid) -> Dictionary:
	var p: Dictionary = BattleGrid.read_json(BACKDROP_DIR + grid.backdrop + ".json")
	InkTerrain.ring = p.get("peaks", {})
	return p


static func build_field(grid: BattleGrid, noise: Texture2D, outline: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Field"
	root.add_child(InkTerrain.build_ground(grid, noise, "field", 0))
	var dressing := Node3D.new()
	dressing.name = "Dressing"
	root.add_child(dressing)
	dress(grid, dressing, Rect2i(0, 0, grid.cols, grid.rows))
	Toon.apply(dressing, outline)
	return root


## Trees and small rocks for the tiles in `rect` (by terrain type), added under `dressing`.
static func dress(grid: BattleGrid, dressing: Node3D, rect: Rect2i) -> void:
	for r in range(rect.position.y, rect.end.y):
		for c in range(rect.position.x, rect.end.x):
			var cell := Vector2i(c, r)
			var tl := grid.tile(cell)
			if not (tl["structures"] as Array).is_empty():
				continue
			var d: Dictionary = grid.terrain_types[tl["type"]].get("dressing", {})
			var rng := _rng_for(cell, 1)
			var cx := c + 0.5
			var cz := r + 0.5
			if d.has("trees"):
				for i in rng.randi_range(int(d["trees"][0]), int(d["trees"][1])):
					_place(dressing, _tree(rng), grid, cx + rng.randf_range(-0.25, 0.25), cz + rng.randf_range(-0.25, 0.25))
			var edge := c == 0 or c == grid.cols - 1
			if rng.randf() < float(d.get("edge_tree", 0.0) if edge else d.get("tree", 0.0)):
				_place(dressing, _tree(rng), grid, cx + rng.randf_range(-0.2, 0.2), cz + rng.randf_range(-0.2, 0.2))
			if rng.randf() < float(d.get("pine", 0.0)):
				_place(dressing, _tree(rng, "tree_pine"), grid, cx, cz)
			if rng.randf() < float(d.get("rock_small", 0.0)):
				_place(dressing, _piece(FIELD_DIR + "rock_small.glb"), grid, cx + rng.randf_range(-0.3, 0.3), cz + rng.randf_range(-0.3, 0.3))


# ------------------------------------------------------------------ 2. structures

static func build_structures(grid: BattleGrid, outline: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Structures"
	for s in grid.structures:
		var k: Dictionary = grid.structure_kinds[s["kind"]]
		var cell := Vector2i(int(s["cell"][0]), int(s["cell"][1]))
		var n: Node3D
		if k.has("card"):
			n = _structure_card(k, s)
		elif k.has("glyph"):
			n = _faction_banner(String(s.get("glyph", k["glyph"])), k.get("cloth", [0.85, 0.8, 0.68]), k.get("ink", [0.12, 0.1, 0.08]))
		else:
			n = _piece(STRUCT_DIR + styled(String(k["glb"]), String(s.get("style", grid.region))))
		n.name = "%s_%d_%d" % [s["kind"], cell.x, cell.y]
		var off: Array = s.get("offset", [0, 0])
		var fp := BattleGrid.footprint(k, s)
		var x := cell.x + fp.x * 0.5 + float(off[0])
		var z := cell.y + fp.y * 0.5 + float(off[1])
		var y := float(k["y_abs"]) if k.has("y_abs") else float(grid.tile(cell)["ground_h"])
		n.position = grid.origin + Vector3(x, y, z) * grid.tile_size
		if not k.has("card"):
			n.rotation.y = deg_to_rad(float(s.get("rot", 0.0)))
		n.scale = Vector3.ONE * float(k.get("scale", 1.0))
		if k.get("edge", false):
			n.rotation.y = BattleGrid.EDGE_YAW[String(s["edge"])]
		root.add_child(n)
		if k.has("light"):
			root.add_child(_glow_light(grid, k["light"], n.position))
	for pth in grid.paths:
		root.add_child(_walkway(grid, pth))
	Toon.apply(root, outline)
	return root


## A war banner drawn in code: pole, tall cloth with a border, the faction's character in ink on both
## sides. For factions without a painted banner glb (董·袁·孫·劉·馬 …); "glyph" may be set per placement.
static func _faction_banner(glyph: String, cloth: Array, ink_c: Array) -> Node3D:
	var n := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.2, 0.12)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.025
	pm.bottom_radius = 0.03
	pm.height = 2.2
	pole.mesh = pm
	pole.position = Vector3(0, 1.1, 0)
	pole.material_override = wood
	n.add_child(pole)
	var col := Color(float(cloth[0]), float(cloth[1]), float(cloth[2]))
	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.62, 1.05, 0.02)
	flag.mesh = fm
	flag.position = Vector3(0.34, 1.55, 0)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = col
	cm.roughness = 1.0
	flag.material_override = cm
	n.add_child(flag)
	var trim := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.68, 1.11, 0.012)
	trim.mesh = tm
	trim.position = flag.position
	var trm := StandardMaterial3D.new()
	trm.albedo_color = col.darkened(0.55)
	trim.material_override = trm
	n.add_child(trim)
	for side in [1.0, -1.0]:
		var lb := Label3D.new()
		lb.text = glyph
		lb.font_size = 160
		lb.pixel_size = 0.0034
		lb.outline_size = 0
		lb.modulate = Color(float(ink_c[0]), float(ink_c[1]), float(ink_c[2]))
		lb.position = flag.position + Vector3(0, 0, 0.012 * side)
		lb.rotation.y = 0.0 if side > 0 else PI
		n.add_child(lb)
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	cap.mesh = sm
	cap.position = Vector3(0, 2.22, 0)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.75, 0.6, 0.25)
	cap.material_override = gm
	n.add_child(cap)
	return n


## Point light for fires and lanterns ("light": [r, g, b, energy, range, height]); flickers if it is fire.
## Nature scales it up when it is dark (meta "mult").
static func _glow_light(grid: BattleGrid, L: Array, at: Vector3) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.light_color = Color(float(L[0]), float(L[1]), float(L[2]))
	o.light_energy = float(L[3])
	o.omni_range = float(L[4])
	o.omni_attenuation = 1.4
	o.position = at + Vector3(0, float(L[5]), 0)
	o.shadow_enabled = false
	o.set_meta("base_e", float(L[3]))
	o.set_meta("base_range", float(L[4]))
	o.set_meta("fire", float(L[1]) < 0.7)
	o.set_meta("mult", 1.0)              # Nature sets this from the time of day / weather
	o.add_to_group("glow")
	o.set_script(load("res://scripts/flicker_light.gd"))
	return o


## 잔도: plank walkway following the ground along `cells` (in order), with posts and a rail on every side
## that drops away (a neighbour off the path, much lower or impassable). Built as one mesh.
static func _walkway(grid: BattleGrid, pth: Dictionary) -> MeshInstance3D:
	var pts: Array[Vector2] = []
	for c in pth["cells"]:
		pts.append(Vector2(float(c[0]) + 0.5, float(c[1]) + 0.5))
	var on_path := {}
	for c in pth["cells"]:
		on_path[Vector2i(int(c[0]), int(c[1]))] = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 219
	var plank_col := Color(0.38, 0.28, 0.19)
	var rail_col := Color(0.28, 0.2, 0.13)
	var walked := 0.0
	var last_post := {-1: -9.0, 1: -9.0}
	var prev_top := {-1: Vector3.ZERO, 1: Vector3.ZERO}
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		var dir := (b - a) / seg
		var side := Vector2(-dir.y, dir.x)
		var t := 0.0
		while t < seg:
			var p := a + dir * t
			var y := InkTerrain.height_at(grid, p.x, p.y)
			var y2 := InkTerrain.height_at(grid, p.x + dir.x * 0.1, p.y + dir.y * 0.1)
			var fwd := Vector3(dir.x, (y2 - y) / 0.1, dir.y).normalized()
			var right := Vector3(side.x, 0, side.y)
			var up := right.cross(fwd).normalized()
			if up.y < 0.0:
				up = -up
			var basis := Basis(right, up, fwd)
			var w := 0.74 + rng.randf_range(-0.05, 0.05)
			_box(st, Transform3D(basis, Vector3(p.x, y + 0.035, p.y)), Vector3(w, 0.04, 0.13), plank_col.darkened(rng.randf_range(0.0, 0.25)))
			# railings on the drop sides
			for sgn in [-1, 1]:
				var q: Vector2 = p + side * (0.62 * sgn)
				var cell := Vector2i(int(floor(q.x)), int(floor(q.y)))
				var here := Vector2i(int(floor(p.x)), int(floor(p.y)))
				var drop := not on_path.has(cell) and (not grid.in_bounds(cell) or not grid.passable(cell)
					or grid.height(cell) < grid.height(here) - 0.5)
				var pos: Vector3 = Vector3(p.x, y, p.y) + right * (0.36 * sgn)
				if drop and walked - float(last_post[sgn]) >= 0.42:
					_box(st, Transform3D(Basis(), pos + Vector3(0, 0.16, 0)), Vector3(0.05, 0.32, 0.05), rail_col)
					var top: Vector3 = pos + Vector3(0, 0.3, 0)
					if walked - float(last_post[sgn]) < 0.6:
						var mid: Vector3 = (top + prev_top[sgn]) * 0.5
						var span: Vector3 = top - prev_top[sgn]
						_box(st, Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), mid), Vector3(0.035, 0.035, span.length()), rail_col)
						_box(st, Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), mid - Vector3(0, 0.14, 0)), Vector3(0.03, 0.03, span.length()), rail_col)
					last_post[sgn] = walked
					prev_top[sgn] = top
			t += 0.16
			walked += 0.16
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "walkway"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.mesh.surface_set_material(0, m)
	return mi


## An oriented box (centre + basis from `xf`, full size `s`) with flat vertex colour.
static func _box(st: SurfaceTool, xf: Transform3D, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var c := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	for f in [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]:
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(xf * (c[f[k]] as Vector3))


## A painted structure (NovelAI ink card) standing on its cell and turning to face the camera.
## `fx` keeps matching 3D effects from the piece's glb (e.g. smoke columns of a burning house).
static func _structure_card(k: Dictionary, s: Dictionary) -> Node3D:
	var root := Node3D.new()
	var sp := Sprite3D.new()
	sp.texture = load(String(k["card"]))
	sp.pixel_size = float(k.get("card_width", 1.0)) / sp.texture.get_width()
	sp.offset = Vector2(0, sp.texture.get_height() * 0.44)   # sink the base a little into the ground
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.alpha_scissor_threshold = 0.5
	sp.shaded = false
	sp.flip_h = int(s.get("rot", 0)) % 180 != 0
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sp)
	var fx: Array = k.get("fx", [])
	if not fx.is_empty():
		var g := _piece(STRUCT_DIR + String(k["glb"]))
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			var keep := false
			for pre in fx:
				keep = keep or String(mi.name).to_lower().begins_with(String(pre))
			mi.visible = keep
		root.add_child(g)
	return root


# ------------------------------------------------------------------ 3. backdrop

## One painted ink layer on a ring. Its height grows with distance (same apparent size) and it is
## lifted so its peaks reach the top of the default view, like layered hanging scrolls.
static func _painted_layer(grid: BattleGrid, L: Dictionary, r0: float, order: int) -> MeshInstance3D:
	var tex: Texture2D = load(String(L["image"]))
	var R := r0 + float(L.get("radius_add", 0.0))
	var p := deg_to_rad(float(view["pitch"]))
	var half_fov := deg_to_rad(float(view["fov"])) * 0.5
	var cam_h := float(view["dist"]) * sin(p)
	var cam_back := float(view["dist"]) * cos(p)
	var y_top := cam_h - (cam_back + R) * tan(p - half_fov)
	var height := float(L.get("size", 0.2)) * (cam_back + R)
	var top := y_top + height * float(L.get("lift", 0.1))
	var aspect := float(tex.get_width()) / tex.get_height()
	var cyl := CylinderMesh.new()
	cyl.top_radius = R
	cyl.bottom_radius = R
	cyl.height = height + 2.0
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 128
	var mi := MeshInstance3D.new()
	mi.name = "Layer%d" % order
	mi.mesh = cyl
	mi.position = Vector3(grid.cols * 0.5, top - height * 0.5, grid.rows * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ink_layer.gdshader")
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("bottom", top - height)
	m.set_shader_parameter("top", top)
	var rep := maxf(1.0, round(TAU * R / (height * aspect)))
	if L.has("window"):
		var w: Array = L["window"]
		m.set_shader_parameter("window", Vector3(w[0], w[1], w[2]))
		m.set_shader_parameter("window_mode", 2 if L.get("only_window", false) else 1)
		if L.get("only_window", false):
			rep = maxf(2.0, round(rep / 2.0) * 2.0)   # even, so the image centre sits on both windows
	m.set_shader_parameter("repeat_u", rep)
	m.set_shader_parameter("offset_u", float(L.get("offset_u", 0.0)))
	m.set_shader_parameter("opacity", float(L.get("opacity", 1.0)))
	m.set_shader_parameter("haze", float(L.get("haze", 0.0)))
	m.set_shader_parameter("paper", InkTerrain.PAPER)
	m.render_priority = 1 + order          # far layers first
	mi.material_override = m
	return mi


static func build_backdrop(grid: BattleGrid, noise: Texture2D, outline: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Backdrop"
	var p := prepare(grid)
	var margin := int(p.get("margin", 4))
	var fa: Array = p.get("ground_fade", [0.3, 2.8])
	root.add_child(InkTerrain.build_ground(grid, noise, "backdrop", margin, Vector2(fa[0], fa[1])))
	var centre := grid.origin + Vector3(grid.cols * 0.5, 0, grid.rows * 0.5)
	var mp: Dictionary = p.get("mountains", {}).duplicate()
	if str(mp.get("radius", "")) == "auto":
		# just outside the faded ground, so the ring always sits behind the battlefield
		mp["radius"] = Vector2(grid.cols, grid.rows).length() * 0.5 + margin + 1.0
	centre.y += float(mp.get("center_y", 0.0))
	var layers: Array = p.get("layers", [])
	if layers.is_empty():
		root.add_child(InkTerrain.build_mountains(centre, noise, mp))
	else:
		var r0 := float(mp["radius"])
		for i in layers.size():
			root.add_child(_painted_layer(grid, layers[i], r0, i))
	var sc: Dictionary = p.get("scatter", {})
	var band: Array = sc.get("band", [0.3, 2.2])
	var scatter := Node3D.new()
	scatter.name = "Scatter"
	root.add_child(scatter)
	for r in range(-margin, grid.rows + margin):
		for c in range(-margin, grid.cols + margin):
			if c >= 0 and r >= 0 and c < grid.cols and r < grid.rows:
				continue
			var rng := _rng_for(Vector2i(c, r), 2)
			var x := c + 0.5 + rng.randf_range(-0.3, 0.3)
			var z := r + 0.5 + rng.randf_range(-0.3, 0.3)
			var d := InkTerrain._outside(grid, x, z)
			if d < float(band[0]) or d > float(band[1]):
				continue
			if InkTerrain.height_at(grid, x, z) > 1.2:
				continue   # no trees floating on the steep peaks
			var near := grid.tile(InkTerrain._cell_clamped(grid, x, z))
			if not bool(grid.terrain_types[near["type"]]["pass"]):
				continue   # keep rivers running off the map clear
			var roll := rng.randf()
			if roll < float(sc.get("tree", 0.0)):
				_place(scatter, _tree(rng), grid, x, z)
			elif roll < float(sc.get("tree", 0.0)) + float(sc.get("pine", 0.0)):
				_place(scatter, _tree(rng, "tree_pine"), grid, x, z)
			elif roll < float(sc.get("tree", 0.0)) + float(sc.get("pine", 0.0)) + float(sc.get("rock_small", 0.0)):
				_place(scatter, _piece(FIELD_DIR + "rock_small.glb"), grid, x, z)
	Toon.apply(scatter, outline)
	if p.has("spires"):
		root.add_child(build_spires(grid, noise, p["spires"]))
	return root


## 봉우리·석주: tall jagged peaks and pillar cliffs standing beyond the battlefield, clustered into
## ranges. preset "spires": {count, band [from, to] tiles past the edge, height [min, max],
## radius [min, max], sides {N,E,S,W weights}, cluster (peaks per range), seed}
static func build_spires(grid: BattleGrid, noise: Texture2D, sp: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Spires"
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sp.get("seed", 7))
	var band: Array = sp.get("band", [3.0, 9.0])
	var hr: Array = sp.get("height", [3.0, 7.0])
	var rr: Array = sp.get("radius", [0.7, 1.6])
	var sides: Dictionary = sp.get("sides", {"N": 1, "E": 1, "S": 0.3, "W": 1})
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ink_rock.gdshader")
	mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("paper", InkTerrain.PAPER)
	mat.set_shader_parameter("mist_top", float(sp.get("mist", 1.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ranges := int(sp.get("count", 10))
	var cl := int(sp.get("cluster", 4))
	var w := float(grid.cols)
	var h := float(grid.rows)
	var made := 0
	var tries := 0
	while made < ranges and tries < ranges * 20:
		tries += 1
		# pick a side by weight, then a point along it in the band
		var side: String = ["N", "E", "S", "W"][rng.randi_range(0, 3)]
		if rng.randf() > float(sides.get(side, 0.0)):
			continue
		var d := rng.randf_range(float(band[0]), float(band[1]))
		var t := rng.randf_range(-0.15, 1.15)
		var c := Vector2.ZERO
		match side:
			"N": c = Vector2(t * w, -d)
			"S": c = Vector2(t * w, h + d)
			"E": c = Vector2(w + d, t * h)
			"W": c = Vector2(-d, t * h)
		made += 1
		# a range: one tall master peak with lower companions leaning around it
		for k in cl:
			var off := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * (0.0 if k == 0 else rng.randf_range(0.8, 2.2))
			var ph := rng.randf_range(float(hr[0]), float(hr[1])) * (1.0 if k == 0 else rng.randf_range(0.45, 0.8))
			var pr := rng.randf_range(float(rr[0]), float(rr[1])) * (1.0 if k == 0 else 0.75)
			var pos := c + off
			var gy := InkTerrain.height_at(grid, pos.x, pos.y) - 0.4
			_spire(st, Vector3(pos.x, gy, pos.y), ph, pr, rng)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


## One peak: stacked noisy rings narrowing upward, with sheer sides and a rounded, leaning crown.
static func _spire(st: SurfaceTool, base: Vector3, height: float, radius: float, rng: RandomNumberGenerator) -> void:
	const SEG := 10
	const RINGS := 12
	var lean := Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25)) * radius
	var jag: Array[float] = []
	for a in SEG:
		jag.append(rng.randf_range(0.8, 1.15))
	var start := (st.get_meta("n", 0) as int)
	for k in RINGS + 1:
		var t := float(k) / RINGS
		# pillar profile: nearly sheer to ~70 %, then a rounded crown
		var prof := 1.0 - 0.3 * t if t < 0.82 else (1.0 - 0.3 * 0.82) * sqrt(maxf(1.0 - pow((t - 0.82) / 0.18, 2.0), 0.0))
		var y := base.y + t * height
		var ctr := Vector2(base.x, base.z) + lean * t * t
		for a in SEG:
			var ang := TAU * a / SEG + t * 0.4
			var r := radius * prof * (jag[a] * (0.93 + 0.14 * sin(t * 9.0 + a * 1.7)))
			if k == RINGS:
				r = 0.0
			st.set_uv(Vector2(float(a) / SEG, t))
			st.add_vertex(Vector3(ctr.x + cos(ang) * r, y, ctr.y + sin(ang) * r))
	for k in RINGS:
		for a in SEG:
			var i0 := start + k * SEG + a
			var i1 := start + k * SEG + (a + 1) % SEG
			var j0 := i0 + SEG
			var j1 := i1 + SEG
			st.add_index(i0); st.add_index(j0); st.add_index(i1)
			st.add_index(i1); st.add_index(j0); st.add_index(j1)
	st.set_meta("n", start + (RINGS + 1) * SEG)
