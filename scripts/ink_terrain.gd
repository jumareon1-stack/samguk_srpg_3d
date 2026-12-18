class_name InkTerrain
extends RefCounted
## Shared pieces of the ink-wash look: noise, the blended ground mesh (one function for the
## field and the backdrop so their edges meet exactly), the mountain ring and the full-screen pass.

const VERTS_PER_TILE := 6
const SPLAT_PER_TILE := 4
## ground layer -> [splat (0 = a, 1 = b, 2 = c), channel]; must match ink_terrain.gdshader
const LAYER := {
	"grass": [0, 0], "earth": [0, 1], "field": [0, 2], "stone": [0, 3],
	"hill": [1, 0], "river": [1, 1], "forest": [1, 2], "rock": [1, 3],
	"sand": [2, 0], "snow": [2, 1], "plaza": [2, 2], "marsh": [2, 3],
	"sea": [3, 0], "mud": [3, 1], "paddy": [3, 2], "shingle": [3, 3],
}
const SPLATS := 4
const PAPER := Color(0.88, 0.85, 0.77)
## impassable terrain that rises into real peaks (extra height from noise, by how much of it is near)
const PEAK_TYPES := {"mountain": 2.2}
static var _peak_noise: FastNoiseLite
## backdrop ring of real 3D peaks outside the grid, set from the backdrop preset ("peaks"):
## {from, to (tiles beyond the grid), height, sides: {N, E, S, W} weights}
static var ring := {}


static func make_noise() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 5
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	return t


## Outside the grid the edge tiles continue, but bent: rivers and shores leaving the map keep
## meandering instead of running off in straight lines.
static func _cell_clamped(grid: BattleGrid, x: float, z: float) -> Vector2i:
	var ox := maxf(maxf(-x, x - grid.cols), 0.0)
	var oz := maxf(maxf(-z, z - grid.rows), 0.0)
	if ox > 0.0:
		z += (2.2 * sin(ox * 0.32 + (1.3 if x < 0.0 else 4.1)) + 0.8 * sin(ox * 0.9 + 0.5)) * smoothstep(0.0, 5.0, ox)
	if oz > 0.0:
		x += (2.2 * sin(oz * 0.32 + (2.1 if z < 0.0 else 5.3)) + 0.8 * sin(oz * 0.9 + 1.7)) * smoothstep(0.0, 5.0, oz)
	return Vector2i(clampi(int(floor(x)), 0, grid.cols - 1), clampi(int(floor(z)), 0, grid.rows - 1))


static func ground_layer(grid: BattleGrid, c: Vector2i) -> String:
	return String(grid.terrain_types[grid.tile(c)["type"]].get("ground", "grass"))


static func _outside(grid: BattleGrid, x: float, z: float) -> float:
	return Vector2(maxf(maxf(-x, x - grid.cols), 0.0), maxf(maxf(-z, z - grid.rows), 0.0)).length()


## Ground height at a world point. Tile centres keep their exact height; borders are smoothed.
## Outside the grid the nearest tile continues and the ground slowly sinks.
static func height_at(grid: BattleGrid, x: float, z: float) -> float:
	var s := 0.0
	var peak := 0.0
	var h0 := float(grid.tile(_cell_clamped(grid, x, z))["ground_h"])
	var cliff := false
	for ox in [-0.3, 0.0, 0.3]:
		for oz in [-0.3, 0.0, 0.3]:
			var t := grid.tile(_cell_clamped(grid, x + ox, z + oz))
			s += float(t["ground_h"])
			peak += float(PEAK_TYPES.get(t["type"], 0.0))
			if absf(float(t["ground_h"]) - h0) > 0.75:
				cliff = true
	if cliff:
		# a sheer step (절벽): sample tightly so the face drops within one vertex row
		s = 0.0
		for ox in [-0.07, 0.0, 0.07]:
			for oz in [-0.07, 0.0, 0.07]:
				s += float(grid.tile(_cell_clamped(grid, x + ox, z + oz))["ground_h"])
	var base := s / 9.0
	if bool(grid.rules.get("smooth_ground", false)):
		base = _smooth_ground(grid, x, z)
	var y := base - 0.25 * smoothstep(0.0, 3.0, _outside(grid, x, z))
	if peak > 0.0:
		var k := peak / 9.0
		y += k * k * (0.35 + 0.65 * _ridged(x, z))
	if not ring.is_empty():
		var d := _outside(grid, x, z)
		var a := float(ring["from"])
		var b := float(ring["to"])
		var env := smoothstep(a, a + 1.5, d) * (1.0 - smoothstep(b - 1.2, b, d))
		if env > 0.0:
			var v := Vector2(x - grid.cols * 0.5, z - grid.rows * 0.5).normalized()
			var sd: Dictionary = ring.get("sides", {})
			var wn := maxf(-v.y, 0.0)
			var ws := maxf(v.y, 0.0)
			var we := maxf(v.x, 0.0)
			var ww := maxf(-v.x, 0.0)
			var side := (wn * float(sd.get("N", 1)) + ws * float(sd.get("S", 1)) + we * float(sd.get("E", 1))
				+ ww * float(sd.get("W", 1))) / maxf(wn + ws + we + ww, 0.001)
			y += env * side * float(ring["height"]) * (0.25 + 0.75 * _ridged(x * 0.6, z * 0.6))
	return y


## Maps with "smooth_ground": a continuous slope between tile centres (bilinear, smoothstepped), so
## heights built up in small steps read as a natural hillside rather than terraces. A neighbour more than
## CLIFF above or below the tile the point is in is ignored, so cliffs still drop sharply at tile borders.
const CLIFF := 0.75
static func _smooth_ground(grid: BattleGrid, x: float, z: float) -> float:
	var own := float(grid.tile(_cell_clamped(grid, x, z))["ground_h"])
	var fx := x - 0.5
	var fz := z - 0.5
	var i0 := floorf(fx)
	var j0 := floorf(fz)
	var tx := fx - i0
	var tz := fz - j0
	tx = tx * tx * (3.0 - 2.0 * tx) * 0.5 + tx * 0.5
	tz = tz * tz * (3.0 - 2.0 * tz) * 0.5 + tz * 0.5
	var hs := []
	for k in 4:
		var h := float(grid.tile(_cell_clamped(grid, i0 + 0.5 + float(k % 2), j0 + 0.5 + float(k / 2)))["ground_h"])
		hs.append(own if absf(h - own) > CLIFF else h)
	return lerpf(lerpf(hs[0], hs[1], tx), lerpf(hs[2], hs[3], tx), tz)


static func _ridged(x: float, z: float) -> float:
	if _peak_noise == null:
		_peak_noise = FastNoiseLite.new()
		_peak_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_peak_noise.frequency = 0.45
		_peak_noise.fractal_octaves = 3
		_peak_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	return _peak_noise.get_noise_2d(x, z) * 0.5 + 0.5


## region "field" = quads inside the grid, "backdrop" = the ring of `margin` tiles around it.
static func build_ground(grid: BattleGrid, noise: Texture2D, region: String, margin: int,
		fade := Vector2(0.3, 2.8)) -> MeshInstance3D:
	var d: Dictionary = prebuilt[region] if prebuilt.has(region) else ground_data(grid, region, margin)
	prebuilt.erase(region)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d["arrays"])
	mi.mesh = mesh
	mi.material_override = chunk_material(grid, noise, d, fade)
	return mi


## 로딩 화면이 뒤에서 미리 셈해 둔 땅 {region: ground_data} (BattleLoading). build_ground 가 쓰고 지운다.
static var prebuilt := {}


## build_ground 의 셈 부분. 장면을 건드리지 않아 스레드에서 돌려도 된다.
static func ground_data(grid: BattleGrid, region: String, margin: int) -> Dictionary:
	var x0 := -margin
	var z0 := -margin
	var w := grid.cols + 2 * margin
	var h := grid.rows + 2 * margin
	var nx := w * VERTS_PER_TILE
	var nz := h * VERTS_PER_TILE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ys := _heights(grid, x0, z0, nx, nz, region == "backdrop")
	for j in nz + 1:
		for i in nx + 1:
			st.set_uv(Vector2(float(i) / nx, float(j) / nz))
			st.add_vertex(Vector3(x0 + float(i) / VERTS_PER_TILE, ys[j][i], z0 + float(j) / VERTS_PER_TILE))
	for j in nz:
		for i in nx:
			var cx := x0 + (i + 0.5) / VERTS_PER_TILE
			var cz := z0 + (j + 0.5) / VERTS_PER_TILE
			var inside := cx > 0.0 and cz > 0.0 and cx < grid.cols and cz < grid.rows
			if inside != (region == "field"):
				continue
			var a := j * (nx + 1) + i
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	return {"arrays": st.commit_to_arrays(), "images": _splat_images(grid, x0, z0, w, h),
		"ext_origin": Vector2(x0, z0), "ext_size": Vector2(w, h)}


## Streaming, main thread: copy what a chunk needs (heights, peaks, layers of its tiles plus an apron)
## into packed arrays, so the worker thread never touches the shared grid.
static func chunk_snapshot(grid: BattleGrid, x0: int, z0: int, w: int, h: int) -> Dictionary:
	const P := 3
	var sw := w + 2 * P
	var sh := h + 2 * P
	var gh := PackedFloat32Array()
	var pk := PackedFloat32Array()
	var ly := PackedInt32Array()
	gh.resize(sw * sh)
	pk.resize(sw * sh)
	ly.resize(sw * sh)
	for j in sh:
		for i in sw:
			var c := Vector2i(clampi(x0 - P + i, 0, grid.cols - 1), clampi(z0 - P + j, 0, grid.rows - 1))
			var t := grid.tile(c)
			gh[j * sw + i] = float(t["ground_h"])
			pk[j * sw + i] = float(PEAK_TYPES.get(t["type"], 0.0))
			var l: Array = LAYER.get(ground_layer(grid, c), [0, 0])
			ly[j * sw + i] = int(l[0]) * 4 + int(l[1])
	return {"x0": x0, "z0": z0, "w": w, "h": h, "sx": x0 - P, "sz": z0 - P, "sw": sw, "sh": sh,
		"gh": gh, "pk": pk, "ly": ly}


static func _snap_idx(s: Dictionary, x: float, z: float) -> int:
	var i := clampi(int(floor(x)) - int(s["sx"]), 0, int(s["sw"]) - 1)
	var j := clampi(int(floor(z)) - int(s["sz"]), 0, int(s["sh"]) - 1)
	return j * int(s["sw"]) + i


## Worker thread: the same ground as height_at/_splats, computed only from a snapshot.
static func chunk_data_from(s: Dictionary, nz_: FastNoiseLite) -> Dictionary:
	var x0: int = s["x0"]
	var z0: int = s["z0"]
	var w: int = s["w"]
	var h: int = s["h"]
	var gh: PackedFloat32Array = s["gh"]
	var pk: PackedFloat32Array = s["pk"]
	var nx := w * VERTS_PER_TILE
	var nzv := h * VERTS_PER_TILE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nzv + 1:
		for i in nx + 1:
			var x := x0 + float(i) / VERTS_PER_TILE
			var z := z0 + float(j) / VERTS_PER_TILE
			var sm := 0.0
			var peak := 0.0
			var h0 := gh[_snap_idx(s, x, z)]
			var cliff := false
			for ox in [-0.3, 0.0, 0.3]:
				for oz in [-0.3, 0.0, 0.3]:
					var k := _snap_idx(s, x + ox, z + oz)
					sm += gh[k]
					peak += pk[k]
					if absf(gh[k] - h0) > 0.75:
						cliff = true
			if cliff:   # sheer step (same as height_at)
				sm = 0.0
				for ox in [-0.07, 0.0, 0.07]:
					for oz in [-0.07, 0.0, 0.07]:
						sm += gh[_snap_idx(s, x + ox, z + oz)]
			var y := sm / 9.0
			if peak > 0.0:
				var kk := peak / 9.0
				y += kk * kk * (0.35 + 0.65 * (nz_.get_noise_2d(x, z) * 0.5 + 0.5))
			st.add_vertex(Vector3(x, y, z))
	for j in nzv:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	# splats over the chunk plus a 2-tile apron (same blur as _splats, so seams match)
	var px0 := x0 - 2
	var pz0 := z0 - 2
	var pw := (w + 4) * SPLAT_PER_TILE
	var ph := (h + 4) * SPLAT_PER_TILE
	var ly: PackedInt32Array = s["ly"]
	var ch: Array = []
	for k in SPLATS * 4:
		var arr := PackedFloat32Array()
		arr.resize(pw * ph)
		ch.append(arr)
	for py in ph:
		for px in pw:
			var l := ly[_snap_idx(s, px0 + (px + 0.5) / SPLAT_PER_TILE, pz0 + (py + 0.5) / SPLAT_PER_TILE)]
			ch[l][py * pw + px] = 1.0
	for k in SPLATS * 4:
		for _pass in 2:
			ch[k] = _blur(ch[k], pw, ph)
	var imgs := []
	for sp in SPLATS:
		var img := Image.create(pw, ph, false, Image.FORMAT_RGBA8)
		for py in ph:
			for px in pw:
				var i := py * pw + px
				img.set_pixel(px, py, Color(ch[sp * 4][i], ch[sp * 4 + 1][i], ch[sp * 4 + 2][i], ch[sp * 4 + 3][i]))
		imgs.append(img)
	return {"arrays": st.commit_to_arrays(), "images": imgs, "ext_origin": Vector2(px0, pz0), "ext_size": Vector2(w + 4, h + 4)}


static func ridged_noise_copy() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = 0.45
	n.fractal_octaves = 3
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	return n


## Streaming: the ground of one chunk (tiles x0..x0+w, z0..z0+h) as mesh arrays plus splat images.
## Pure data, safe to run on a worker thread; chunk_material() turns it into a material.
static func chunk_data(grid: BattleGrid, x0: int, z0: int, w: int, h: int) -> Dictionary:
	var nx := w * VERTS_PER_TILE
	var nz := h * VERTS_PER_TILE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ys := _heights(grid, x0, z0, nx, nz)
	for j in nz + 1:
		for i in nx + 1:
			st.add_vertex(Vector3(x0 + float(i) / VERTS_PER_TILE, ys[j][i], z0 + float(j) / VERTS_PER_TILE))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	# splats with a 2-tile apron so neighbouring chunks blend identically at their seam
	var px := x0 - 2
	var pz := z0 - 2
	return {"arrays": st.commit_to_arrays(), "images": _splat_images(grid, px, pz, w + 4, h + 4),
		"ext_origin": Vector2(px, pz), "ext_size": Vector2(w + 4, h + 4)}


static func chunk_material(grid: BattleGrid, noise: Texture2D, d: Dictionary, fade: Vector2) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ink_terrain.gdshader")
	var names := ["splat_a", "splat_b", "splat_c", "splat_d"]
	for s in SPLATS:
		mat.set_shader_parameter(names[s], ImageTexture.create_from_image(d["images"][s]))
	mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("ext_origin", d["ext_origin"])
	mat.set_shader_parameter("ext_size", d["ext_size"])
	mat.set_shader_parameter("grid_size", Vector2(grid.cols, grid.rows))
	mat.set_shader_parameter("fade", fade)
	mat.set_shader_parameter("paper", PAPER)
	return mat


static func _splat_images(grid: BattleGrid, x0: int, z0: int, w: int, h: int) -> Array:
	var pw := w * SPLAT_PER_TILE
	var ph := h * SPLAT_PER_TILE
	var ch: Array = []
	ch.resize(SPLATS * 4)                          # 이 땅에 없는 층은 null 로 두고 건너뛴다
	var lay: Array = []                            # [줄][칸] = 층 번호
	lay.resize(ph)
	_parallel(func(py: int):
		var row := PackedByteArray()
		row.resize(pw)
		for px in pw:
			var c := _cell_clamped(grid, x0 + (px + 0.5) / SPLAT_PER_TILE, z0 + (py + 0.5) / SPLAT_PER_TILE)
			var l: Array = LAYER.get(ground_layer(grid, c), [0, 0])
			row[px] = l[0] * 4 + l[1]
		lay[py] = row, ph)
	_parallel(func(k: int):
		var arr := PackedFloat32Array()
		for py in ph:
			var row: PackedByteArray = lay[py]
			var px := row.find(k)
			while px >= 0:
				if arr.is_empty():
					arr.resize(pw * ph)
				arr[py * pw + px] = 1.0
				px = row.find(k, px + 1)
		if not arr.is_empty():
			ch[k] = _blur(_blur(arr, pw, ph), pw, ph), SPLATS * 4)
	var out := []
	out.resize(SPLATS)
	_parallel(func(s: int):
		var px := PackedByteArray()
		px.resize(pw * ph * 4)
		for k in 4:
			if ch[s * 4 + k] == null:
				continue
			var src: PackedFloat32Array = ch[s * 4 + k]
			for i in pw * ph:
				px[i * 4 + k] = clampi(int(src[i] * 255.0), 0, 255)
		out[s] = Image.create_from_data(pw, ph, false, Image.FORMAT_RGBA8, px), SPLATS)
	return out


## 꼭짓점 높이 [줄][칸]. 줄마다 나눠 여러 코어로 셈한다. hole = 격자 안쪽(배경 땅에서는 쓰지 않는다)은 0 으로 둔다.
static func _heights(grid: BattleGrid, x0: int, z0: int, nx: int, nz: int, hole := false) -> Array:
	_ridged(0.0, 0.0)                              # 함께 쓰는 노이즈를 먼저 만든다
	var rows: Array = []
	rows.resize(nz + 1)
	var inner := Rect2(0.5, 0.5, grid.cols - 1.0, grid.rows - 1.0)
	_parallel(func(j: int):
		var row := PackedFloat32Array()
		row.resize(nx + 1)
		var z := z0 + float(j) / VERTS_PER_TILE
		for i in nx + 1:
			var x := x0 + float(i) / VERTS_PER_TILE
			if not (hole and inner.has_point(Vector2(x, z))):
				row[i] = height_at(grid, x, z)
		rows[j] = row, nz + 1)
	return rows


## job(0 … n-1) 을 작업 스레드에 나눠 맡기고 모두 끝날 때까지 기다린다. job 은 저마다 다른 자리에만 쓴다.
static func _parallel(job: Callable, n: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, n, -1, true))


static func _blur(src: PackedFloat32Array, pw: int, ph: int) -> PackedFloat32Array:
	var dst := PackedFloat32Array()
	dst.resize(pw * ph)
	for y in ph:
		for x in pw:
			var s := 0.0
			var n := 0
			for oy in range(-1, 2):
				var yy := y + oy
				if yy < 0 or yy >= ph:
					continue
				for ox in range(-1, 2):
					var xx := x + ox
					if xx < 0 or xx >= pw:
						continue
					s += src[yy * pw + xx]
					n += 1
			dst[y * pw + x] = s / n
	return dst


static func build_mountains(center: Vector3, noise: Texture2D, p: Dictionary) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = float(p.get("radius", 13.5))
	cyl.bottom_radius = cyl.top_radius
	cyl.height = float(p.get("height", 8.0))
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 96
	var mi := MeshInstance3D.new()
	mi.name = "Mountains"
	mi.mesh = cyl
	mi.position = center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ink_mountains.gdshader")
	mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("paper", PAPER)
	mat.set_shader_parameter("height", cyl.height)
	for key in ["bases", "amps", "tones"]:
		if p.has(key):
			var a: Array = p[key]
			mat.set_shader_parameter(key, Vector3(a[0], a[1], a[2]))
	mi.material_override = mat
	return mi


static func build_post(noise: Texture2D) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var mi := MeshInstance3D.new()
	mi.name = "InkPost"
	mi.mesh = q
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ink_post.gdshader")
	mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("paper", PAPER)
	mat.render_priority = -100
	mi.material_override = mat
	return mi
