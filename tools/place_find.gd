extends SceneTree
## Free tile finder for adding units to a map: for each "label:c:r" anchor, BFS (walkable steps only)
## to the nearest passable cell not used by a unit or by an earlier pick. Prints "label c r".
## godot --headless --path . --script tools/place_find.gd -- res://data/maps/x.json a:10:5 b:10:5 ...
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var g := BattleGrid.load_map(args[0])
	var data: Dictionary = BattleGrid.read_json(args[0])
	var used := {}
	for u in data["units"]:
		used[Vector2i(int(u["tile"][0]), int(u["tile"][1]))] = true
	for i in range(1, args.size()):
		var f := String(args[i]).split(":")
		var start := Vector2i(int(f[1]), int(f[2]))
		var seen := {start: true}
		var q: Array[Vector2i] = [start]
		var found := Vector2i(-1, -1)
		while not q.is_empty():
			var c: Vector2i = q.pop_front()
			if g.passable(c) and not used.has(c) and String(g.tile(c)["type"]) not in ["water", "river", "sea", "deep_water"]:
				found = c
				break
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if seen.has(n) or not g.in_bounds(n):
					continue
				seen[n] = true
				if g.passable(c) and g.passable(n) and not g.can_step(c, n):
					continue
				q.append(n)
		used[found] = true
		print("PICK %s %d %d" % [f[0], found.x, found.y])
	quit()
