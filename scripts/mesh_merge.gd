class_name MeshMerge
extends RefCounted
## 여러 조각으로 된 모델(.glb)을 재질마다 표면 하나인 메시 하나로 합친다. 조각 수십 개짜리 건물이 한 번에 그려지고,
## 같은 건물끼리는 메시와 재질이 같아서 엔진이 묶어 그린다(인스턴싱). 움직이는 장수 모델은 figure() 가 관절은 살리고
## 관절마다 조각을 합친다.

static var _cache := {}          # path -> ArrayMesh, 또는 합칠 수 없는 모델이면 PackedScene

static var _figures := {}        # path -> 조각을 합친 PackedScene
static var flat := _flat()       # 장수 모델이 함께 쓰는 재질: 색은 정점에 들어 있다


static func _flat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## 장수 모델(단색 재질 여러 개 + 애니메이션): 재질 색을 정점에 구워 조각마다 표면 하나로 만들고,
## 같은 부모에 붙어 따로 움직이지 않는 조각은 하나로 합친다.
static func figure(path: String) -> Node3D:
	if not _figures.has(path):
		_figures[path] = _merge_figure(load(path))
	return (_figures[path] as PackedScene).instantiate()


static func _merge_figure(scene: PackedScene) -> PackedScene:
	var root := scene.instantiate() as Node3D
	var moving := {}
	for p in root.find_children("*", "AnimationPlayer", true, false):
		var ap := p as AnimationPlayer
		var base := ap.get_node(ap.root_node)
		for a in ap.get_animation_list():
			var an := ap.get_animation(a)
			for t in an.get_track_count():
				moving[base.get_node_or_null(NodePath(an.track_get_path(t).get_concatenated_names()))] = true
	var groups := {}                                       # 부모(안 움직이는 조각) 또는 조각 자신 -> [조각]
	for n in Toon._meshes(root):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not _flat_coloured(mi):
			continue
		var own := moving.has(mi) or mi == root or mi.get_child_count() > 0 or not mi.visible
		var key: Node = mi if own else mi.get_parent()
		if not groups.has([key, own]):
			groups[[key, own]] = []
		groups[[key, own]].append(mi)
	for key in groups:
		var parts: Array = groups[key]
		var own: bool = key[1]
		var g := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array(), PackedColorArray()]
		for mi in parts:
			for s in (mi as MeshInstance3D).mesh.get_surface_count():
				_append(g, mi.mesh.surface_get_arrays(s), Transform3D() if own else mi.transform, (mi.get_active_material(s) as BaseMaterial3D).albedo_color)
		var mesh := ArrayMesh.new()
		_surface(mesh, g, flat)
		var first := parts[0] as MeshInstance3D
		for s in first.get_surface_override_material_count():
			first.set_surface_override_material(s, null)
		first.mesh = mesh
		if not own:
			first.transform = Transform3D()
			for i in range(1, parts.size()):
				parts[i].free()
	var out := PackedScene.new()
	var ok := out.pack(root) == OK
	root.free()
	return out if ok else scene


## 뼈대로 휘지 않고, 텍스처·발광·투명 없이 색만 있는 조각인가.
static func _flat_coloured(mi: MeshInstance3D) -> bool:
	if mi.skin or mi.get_blend_shape_count() > 0:
		return false
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as BaseMaterial3D
		if m == null or m.albedo_texture or m.emission_enabled or m.metallic > 0.0 or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.cull_mode != BaseMaterial3D.CULL_DISABLED:
			return false
		var a := mi.mesh.surface_get_arrays(s)
		if a.is_empty() or a[Mesh.ARRAY_NORMAL] == null or mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return false
	return true


## 합친 모델 하나를 새 노드로.
static func instance(path: String) -> Node3D:
	if not _cache.has(path):
		_cache[path] = _merge(load(path))
	if _cache[path] is PackedScene:
		return (_cache[path] as PackedScene).instantiate()
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _cache[path]
	root.add_child(mi)
	return root


static func _merge(scene: PackedScene) -> Resource:
	var root := scene.instantiate() as Node3D
	var by_mat := {}                                       # 재질 -> [정점, 법선, UV, 색인]
	var ok := root.find_children("*", "AnimationPlayer", true, false).is_empty()
	for n in Toon._meshes(root):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.skin or mi.get_blend_shape_count() > 0 or not mi.visible:
			ok = false
		if not ok:
			break
		var xf := _to_root(mi, root)
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			if a.is_empty() or a[Mesh.ARRAY_NORMAL] == null or a[Mesh.ARRAY_COLOR] != null or mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				ok = false
				break
			var mat := mi.get_active_material(s)
			if not by_mat.has(mat):
				by_mat[mat] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array(), PackedColorArray()]
			_append(by_mat[mat], a, xf)
	root.free()
	if not ok or by_mat.is_empty():
		return scene
	var mesh := ArrayMesh.new()
	for mat in by_mat:
		_surface(mesh, by_mat[mat], mat)
	return mesh


## 표면 하나(a)를 xf 로 옮겨 묶음 g = [정점, 법선, UV, 색인, 정점 색] 뒤에 붙인다.
static func _append(g: Array, a: Array, xf: Transform3D, colour = null) -> void:
	var v: PackedVector3Array = xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var norm: PackedVector3Array = Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	for i in norm.size():
		norm[i] = norm[i].normalized()
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	uv.resize(v.size())
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var base: int = g[0].size()
	for i in idx.size():
		idx[i] += base
	if xf.basis.determinant() < 0.0:                       # 뒤집힌 조각: 면의 앞뒤를 되돌린다
		for i in range(0, idx.size(), 3):
			var t := idx[i]
			idx[i] = idx[i + 1]
			idx[i + 1] = t
	g[0].append_array(v)
	g[1].append_array(norm)
	g[2].append_array(uv)
	g[3].append_array(idx)
	if colour != null:
		var c := PackedColorArray()
		c.resize(v.size())
		c.fill(colour)
		g[4].append_array(c)


static func _surface(mesh: ArrayMesh, g: Array, mat: Material) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = g[0]
	arr[Mesh.ARRAY_NORMAL] = g[1]
	arr[Mesh.ARRAY_INDEX] = g[3]
	if g[4].is_empty():
		arr[Mesh.ARRAY_TEX_UV] = g[2]
	else:
		arr[Mesh.ARRAY_COLOR] = g[4]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


static func _to_root(n: Node3D, root: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while n != root and p != null:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		if p == root:
			break
		p = p.get_parent()
	return xf
