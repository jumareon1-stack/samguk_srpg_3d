class_name LoadJobs
extends RefCounted
## 로딩 화면(InkWipe)이 떠 있는 동안 뒤에서 미리 해 두는 일: 새 장면과 그 장면이 쓸 그림·모형 읽기, 전투 땅 셈하기.
## 장면의 _ready 는 그대로다. 미리 해 둔 것이 있으면 빨리 끝날 뿐이고, 없으면 스스로 한다.

const BATTLE := "battle.tscn"
const WORLD := "world.tscn"

var label := "장면을 여는 중"
var _paths: Array[String] = []
var _threads: Array[Thread] = []
var _regions: Array[String] = []
var _kept: Array = []             # 새 장면이 가져갈 때까지 쥐고 있는다


static func start(scene: String) -> LoadJobs:
	var j := LoadJobs.new()
	j._want(scene)
	if scene.ends_with(BATTLE):
		j.label = "전장을 그리는 중"
		j._battle(battle_map())
	elif scene.ends_with(WORLD):
		j.label = "지도를 펼치는 중"
		j._world()
	return j


## 다음 전투의 맵 ("" = 모른다).
static func battle_map() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var c: Node = tree.root.get_node_or_null("Campaign")
	if c and c.active and String(c.battle_map) != "":
		return String(c.battle_map)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			return a.trim_prefix("--map=")
	return ""


func _want(path: String) -> void:
	if path in _paths or ResourceLoader.has_cached(path) or not ResourceLoader.exists(path):
		return
	if ResourceLoader.load_threaded_request(path) == OK:
		_paths.append(path)


func _world() -> void:
	for dir in ["res://assets/world/2d/", "res://assets/world/2d/icons/"]:
		for f in ResourceLoader.list_directory(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
			if f.get_extension() == "png":
				_want(dir + f)
	_want("res://assets/world/height.png")


func _battle(map_id: String) -> void:
	InkTerrain.prebuilt.clear()
	var path := "res://data/maps/%s.json" % map_id
	if map_id == "" or not FileAccess.file_exists(path):
		return
	var g := BattleGrid.load_map(path)
	for s in g.structures:
		var k: Dictionary = g.structure_kinds.get(s["kind"], {})
		if k.has("glb"):
			_want(MapLayers.STRUCT_DIR + MapLayers.styled(String(k["glb"]), String(s.get("style", g.region))))
	for d in g.units:
		var glb := HeroModels.glb_for(d)
		if glb == "":
			glb = String(d.get("glb", ""))
		if glb != "":
			_want("res://assets/units/" + glb)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--region=") or a.begins_with("--style="):
			return                                     # 맵 파일과 다른 모습으로 여는 시험 실행
	if not g.streaming.is_empty():
		return                                         # 큰 맵은 FieldStreamer 가 나눠 그린다
	var margin := int(MapLayers.prepare(g).get("margin", 4))
	for r in [["field", 0], ["backdrop", margin]]:
		var t := Thread.new()
		t.start(InkTerrain.ground_data.bind(g, r[0], r[1]))
		_threads.append(t)
		_regions.append(r[0])


## 0 … 1. 땅 셈은 걸린 시간으로 어림한다 (끝나면 1).
func progress() -> float:
	var s := 0.0
	var n := 0.0
	for p in _paths:
		var a := []
		ResourceLoader.load_threaded_get_status(p, a)
		s += float(a[0]) if not a.is_empty() else 1.0
		n += 1.0
	var w := maxf(n, 1.0)                              # 땅은 그림 모두를 합친 만큼의 일로 친다
	for t in _threads:
		s += 0.0 if t.is_alive() else w * 0.5
		n += w * 0.5
	return s / n if n > 0.0 else 1.0


func done() -> bool:
	for p in _paths:
		if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return not _threads.any(func(t): return t.is_alive())


## 다 된 것을 거둔다 (done 뒤에 부른다). 장면을 바꾸고 나면 release.
func collect() -> void:
	for p in _paths:
		if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED:
			_kept.append(ResourceLoader.load_threaded_get(p))
	for i in _threads.size():
		InkTerrain.prebuilt[_regions[i]] = _threads[i].wait_to_finish()
	_threads.clear()


func release() -> void:
	_kept.clear()
	InkTerrain.prebuilt.clear()
