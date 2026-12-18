extends SceneTree
## 불 지도의 alpha 는 0.5 = 진창, 1 = 낙석(ink_terrain.gdshader). 불타거나 재가 된 칸에 돌무더기 무늬가 나오면 안 된다.


func _init() -> void:
	_run()


func _run() -> void:
	var b = load("res://scenes/battle.tscn").instantiate()
	b.set("_args", {"map": "bowang_fire"})
	root.add_child(b)
	for i in 20:
		await process_frame
	var l = b.land
	for d in [l.fire, l.burnt, l.scorch, l.mud, l.rubble, l.flood]:
		d.clear()
	l.burnt[Vector2i(2, 2)] = true
	l.fire[Vector2i(4, 2)] = 1
	l.mud[Vector2i(6, 2)] = 1
	l.rubble[Vector2i(8, 2)] = true
	l.burnt[Vector2i(10, 2)] = true
	l.rubble[Vector2i(10, 2)] = true
	l.update_map()
	var a := func(x: int) -> Color: return l._burn_img.get_pixel(x, 2)
	var checks := [
		["재가 된 칸: 그을림만", a.call(2).r > 0.9 and a.call(2).a < 0.1],
		["타는 칸: 불빛만", a.call(4).g > 0.3 and a.call(4).a < 0.1],
		["진창", absf(a.call(6).a - 0.5) < 0.02],
		["낙석", a.call(8).a > 0.9],
		["탄 자리에 낙석: 둘 다", a.call(10).r > 0.9 and a.call(10).a > 0.9],
	]
	var fails := 0
	for k in checks:
		print(("OK   " if k[1] else "FAIL ") + k[0])
		if not k[1]: fails += 1
	print("fails=%d" % fails)
	quit()
