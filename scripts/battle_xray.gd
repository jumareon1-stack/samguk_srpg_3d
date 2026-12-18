class_name BattleXray extends RefCounted
## 투시: 부대나 커서를 가리는 성벽·건물을 반투명하게 한다 (T 키).

const ALPHA := 0.72

var mode := 0                      # 0 자동 · 1 전체 · 2 끔
var items: Array = []              # [{meshes, aabb, inner, cur}]
var tick := 0.0

var battle: Battle


func _init(b: Battle) -> void:
	battle = b


func build() -> void:
	if battle._structs == null:
		return
	for n in battle._structs.get_children():
		if String(n.name).begins_with("walkway") or n is Light3D:      # flat walkways and fire lights never hide a unit
			continue
		var meshes: Array = n.find_children("*", "MeshInstance3D", true, false)
		if n is MeshInstance3D:
			meshes.append(n)
		var box := AABB()
		var first := true
		for mi in meshes:
			var b: AABB = ((mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()).abs()
			box = b if first else box.merge(b)
			first = false
		# only things tall enough to hide a unit
		if not first and box.size.y > 0.55:
			var inner := box.grow(-0.05) if box.size.x > 0.12 and box.size.z > 0.12 else box
			items.append({"meshes": meshes, "aabb": box, "inner": inner, "cur": 0.0})


func update(delta: float) -> void:
	tick -= delta
	if tick <= 0.0:
		tick = 0.12
		var eye := battle._cam.global_position
		var targets: Array[Vector3] = []
		for u in battle.units:
			if u.hp > 0:
				targets.append(u.global_position + Vector3(0, 0.35, 0))
		if battle.grid.in_bounds(battle._hover_cell):
			targets.append(battle.grid.world_pos(battle._hover_cell) + Vector3(0, 0.3, 0))
		for x in items:
			var want := 0.0
			if mode == 1:
				want = ALPHA
			elif mode == 0:
				var box: AABB = x["aabb"]
				var inner: AABB = x["inner"]
				for t in targets:
					# the target itself standing inside the box (a wall walk) does not count
					if not inner.has_point(t) and box.intersects_segment(eye, t):
						want = ALPHA
						break
			x["want"] = want
	for x in items:
		if not x.has("dead"):                  # a battered gate / burnt building is freed: drop its meshes
			var live: Array = (x["meshes"] as Array).filter(func(mi): return is_instance_valid(mi))
			if live.size() != (x["meshes"] as Array).size():
				x["meshes"] = live
				x.erase("hulls")
				if live.is_empty():
					x["dead"] = true
		if x.has("dead"):
			continue
		var w: float = x.get("want", 0.0)
		if x["cur"] != w:
			x["cur"] = lerpf(x["cur"], w, 1.0 - exp(-10.0 * delta))
			if absf(x["cur"] - w) < 0.01:
				x["cur"] = w        # snap: a leftover 0.009 kept the mesh in the alpha pass, its black hull showing
			for mi in x["meshes"]:
				(mi as GeometryInstance3D).transparency = x["cur"]
			_hull(x, x["cur"] <= 0.0)


## A see-through structure drops its ink outline pass: through the faded faces its black inverted
## hull showed as solid black walls and roofs, blinking as units walked behind them.
func _hull(x: Dictionary, on: bool) -> void:
	if bool(x.get("hull", true)) == on:
		return
	x["hull"] = on
	if not x.has("hulls"):                              # 재질은 다른 건물과 함께 쓰므로, 이 건물에만 외곽선 없는 짝을 끼운다
		var keep: Array = []
		for mi in x["meshes"]:
			var m3 := mi as MeshInstance3D
			if m3.mesh == null:
				continue
			for si in m3.mesh.get_surface_count():
				var m := m3.get_surface_override_material(si)
				if m and m.next_pass:
					keep.append([m3, si, m])
		x["hulls"] = keep
	for h in x["hulls"]:
		(h[0] as MeshInstance3D).set_surface_override_material(h[1], h[2] if on else Toon.bare(h[2]))
