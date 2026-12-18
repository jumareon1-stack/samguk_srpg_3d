extends SceneTree
## 모든 캠페인 장의 만화·배경·나레이션이 빠짐없이 있고, 쪽 범위가 실제 쪽수와 맞는지 검사.
##   godot --headless --path . --script tests/campaign_comic_test.gd
var fails := 0
var used := {}   # 폴더 -> 캠페인이 쓰는 마지막 쪽
var seen := 0


func _bad(label: String) -> void:
	print("FAIL " + label)
	fails += 1


func _walk(v: Variant, where: String) -> void:
	if v is Array:
		for i in (v as Array).size():
			_walk(v[i], "%s[%d]" % [where, i])
	elif v is Dictionary:
		if v.has("comic"):
			var dir := String(v["comic"])
			seen += 1
			var n: int = (StoryStyle.list_pages(dir, true)["names"] as Array).size()
			var r: Array = v.get("pages", [])
			if n == 0:
				_bad("%s 쪽 없음: %s" % [where, dir])
			elif r.size() == 2:
				if int(r[0]) < 1 or int(r[1]) > n or int(r[0]) > int(r[1]):
					_bad("%s 쪽 범위 %s 가 %d쪽을 벗어남: %s" % [where, r, n, dir])
				used[dir] = maxi(int(used.get(dir, 0)), int(r[1]))
			else:
				used[dir] = n
		for k in v:
			if v[k] is String and String(v[k]).begins_with("res://assets/story/") and String(v[k]).get_extension() != "":
				if not ResourceLoader.exists(v[k]) and not FileAccess.file_exists(v[k]):
					_bad("%s.%s 파일 없음: %s" % [where, k, v[k]])
			_walk(v[k], "%s.%s" % [where, k])


func _init() -> void:
	_walk(JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/liubei.json")), "liubei")
	for dir in used:
		var n: int = (StoryStyle.list_pages(dir, true)["names"] as Array).size()
		if n != int(used[dir]):
			_bad("%s: %d쪽 중 %d쪽까지만 쓰임" % [dir, n, used[dir]])
	for c in range(1, 14):
		var d := "res://assets/story/liubei/ch%02d_intro" % c
		if not ResourceLoader.exists(d + "/scene.png"):
			_bad(d + "/scene.png 없음")
		if not FileAccess.file_exists(d + "/narration.json"):
			_bad(d + "/narration.json 없음")
		elif not JSON.parse_string(FileAccess.get_file_as_string(d + "/narration.json")) is Array:
			_bad(d + "/narration.json 형식")
	if seen < 26:
		_bad("만화 참조가 %d개뿐" % seen)
	print("만화 참조 %d개, 폴더 %d개" % [seen, used.size()])
	print("fails=%d" % fails)
	quit(1 if fails else 0)
