class_name FieldStreamer
extends Node3D
## Streams the field of a huge map in chunks: only the ground, trees and structures near the
## camera focus (and around the area in play) exist; chunks ahead of the camera are built on worker
## threads as it moves, chunks left behind are freed. The ground fades into paper at the edge of
## what is loaded and around the active area, so the world seems to go on.

var grid: BattleGrid
var noise: Texture2D
var outline: Material
var focus: Node3D                 # the camera pivot
var chunk := 16
var radius := 44.0                # tiles around the focus that must exist
var margin := 8                   # tiles beyond the active area still drawn (fading)
var active_vis := Rect2()         # animated active rect (x0, z0, x1, z1 as position/end)
var _chunks := {}                 # Vector2i -> {ground, dressing, mat}
var _pending := {}                # Vector2i -> task id
var _done: Array = []             # finished worker results
var _mutex := Mutex.new()
var _structs_by_chunk := {}       # Vector2i -> [Node3D]
var _last_focus := Vector3.ZERO
var _vel := Vector3.ZERO
const MAX_TASKS := 3
var use_threads := true


func setup(g: BattleGrid, n: Texture2D, o: Material, f: Node3D, structs: Node3D) -> void:
	grid = g
	noise = n
	outline = o
	focus = f
	chunk = int(g.streaming.get("chunk", 16))
	radius = float(g.streaming.get("radius", 44))
	active_vis = Rect2(g.active.position, g.active.size)
	InkTerrain.height_at(g, 0.0, 0.0)            # create the shared noise before threads use it
	for s in structs.get_children():
		var key := Vector2i(int(floor(s.position.x / chunk)), int(floor(s.position.z / chunk)))
		if not _structs_by_chunk.has(key):
			_structs_by_chunk[key] = []
		_structs_by_chunk[key].append(s)
		s.visible = false
	_last_focus = focus.global_position


## Build everything needed right now before the first frame (no pop-in at start).
func prime() -> void:
	for key in _wanted():
		_attach(key, _build_data(key))


func _key_rect(key: Vector2i) -> Rect2i:
	var r := Rect2i(key * chunk, Vector2i(chunk, chunk))
	return r.intersection(Rect2i(0, 0, grid.cols, grid.rows))


func _wanted() -> Array:
	# chunks within the radius of the (slightly predicted) focus, and near the active area
	var f := focus.global_position + _vel * 1.2
	var area := Rect2(active_vis.position - Vector2(margin, margin), active_vis.size + Vector2(margin, margin) * 2)
	var out := []
	var kc := Vector2i(int(ceil(float(grid.cols) / chunk)), int(ceil(float(grid.rows) / chunk)))
	for ky in kc.y:
		for kx in kc.x:
			var key := Vector2i(kx, ky)
			var r := _key_rect(key)
			var rr := Rect2(r.position, r.size)
			if not rr.intersects(area):
				continue
			var cx := clampf(f.x, rr.position.x, rr.end.x)
			var cz := clampf(f.z, rr.position.y, rr.end.y)
			if Vector2(cx - f.x, cz - f.z).length() <= radius:
				out.append(key)
	out.sort_custom(func(a, b): return (Vector2(a) * chunk - Vector2(f.x, f.z)).length() < (Vector2(b) * chunk - Vector2(f.x, f.z)).length())
	return out


func _build_data(key: Vector2i) -> Dictionary:
	var r := _key_rect(key)
	return InkTerrain.chunk_data(grid, r.position.x, r.position.y, r.size.x, r.size.y)


func _task(key: Vector2i, snap: Dictionary, nz: FastNoiseLite) -> void:
	var d := InkTerrain.chunk_data_from(snap, nz)
	_mutex.lock()
	_done.append([key, d])
	_mutex.unlock()


func _attach(key: Vector2i, d: Dictionary) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d["arrays"])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := InkTerrain.chunk_material(grid, noise, d, Vector2(1.0, float(margin) - 1.0))
	mi.material_override = mat
	add_child(mi)
	var dressing := Node3D.new()
	add_child(dressing)
	var r := _key_rect(key)
	var area := Rect2i(grid.active.position - Vector2i(margin, margin), grid.active.size + Vector2i(margin, margin) * 2)
	MapLayers.dress(grid, dressing, r.intersection(area))
	Toon.apply(dressing, outline)
	for s in _structs_by_chunk.get(key, []):
		s.visible = true
	_chunks[key] = {"ground": mi, "dressing": dressing, "mat": mat, "rect": r.intersection(area)}
	_update_mat(mat)


func _update_mat(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("active_rect", Vector4(active_vis.position.x, active_vis.position.y, active_vis.end.x, active_vis.end.y))
	var f := focus.global_position
	mat.set_shader_parameter("cam_fade", Vector4(f.x, f.z, radius - 10.0, radius - 2.0))


## Widen the area in play: the paper edge recedes over a moment and new chunks grow in.
func reveal(to: Rect2i) -> void:
	var tw := create_tween()
	tw.tween_property(self, "active_vis", Rect2(to.position, to.size), 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	var f := focus.global_position
	_vel = _vel.lerp((f - _last_focus) / maxf(delta, 0.001), 0.1)
	_last_focus = f
	_mutex.lock()
	var done := _done
	_done = []
	_mutex.unlock()
	for item in done:
		_pending.erase(item[0])
		if not _chunks.has(item[0]):
			_attach(item[0], item[1])
	var want := _wanted()
	var keep := {}
	var built_this_frame := false
	for key in want:
		keep[key] = true
		if not _chunks.has(key) and not _pending.has(key) and _pending.size() < MAX_TASKS:
			if use_threads:
				var r := _key_rect(key)
				var snap := InkTerrain.chunk_snapshot(grid, r.position.x, r.position.y, r.size.x, r.size.y)
				_pending[key] = WorkerThreadPool.add_task(_task.bind(key, snap, InkTerrain.ridged_noise_copy()))
			elif not built_this_frame:
				built_this_frame = true
				_attach(key, _build_data(key))
	# free chunks well behind the focus
	for key in _chunks.keys():
		if keep.has(key):
			continue
		var r: Rect2i = _key_rect(key)
		var d := Vector2(clampf(f.x, r.position.x, r.end.x) - f.x, clampf(f.z, r.position.y, r.end.y) - f.z).length()
		if d > radius + chunk:
			var c: Dictionary = _chunks[key]
			(c["ground"] as Node).queue_free()
			(c["dressing"] as Node).queue_free()
			for s in _structs_by_chunk.get(key, []):
				s.visible = false
			_chunks.erase(key)
	# trees appear when the active area grows into an already loaded chunk
	var area := Rect2i(grid.active.position - Vector2i(margin, margin), grid.active.size + Vector2i(margin, margin) * 2)
	for key in _chunks:
		var c: Dictionary = _chunks[key]
		var want_r := _key_rect(key).intersection(area)
		if want_r != c["rect"]:
			(c["dressing"] as Node).queue_free()
			var dressing := Node3D.new()
			add_child(dressing)
			MapLayers.dress(grid, dressing, want_r)
			Toon.apply(dressing, outline)
			c["dressing"] = dressing
			c["rect"] = want_r
		_update_mat(c["mat"])


func _exit_tree() -> void:
	for key in _pending:
		WorkerThreadPool.wait_for_task_completion(_pending[key])
