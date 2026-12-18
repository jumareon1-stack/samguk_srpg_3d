extends SceneTree
func _init():
	var n = (load("res://assets/battle/yingchuan/map.glb") as PackedScene).instantiate()
	_d(n, 0)
	quit()
func _d(n, depth):
	if depth < 3:
		var extra = ""
		if n is MeshInstance3D:
			extra = " mesh surf=%d mats=%s" % [n.mesh.get_surface_count(), str(n.mesh.surface_get_material(0).resource_name if n.mesh.surface_get_material(0) else "")]
		print("  ".repeat(depth), n.name, " ", n.get_class(), extra, " ch=", n.get_child_count())
	for c in n.get_children():
		_d(c, depth + 1)
