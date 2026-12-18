extends SceneTree
## 빌드한 게임으로 모드를 처음부터 끝까지 시험한다 (소스에서는 ModStore 가 묶음을 얹지 않는다).
## 배포용 exe 는 --script 를 받지 않으므로 Godot 실행 파일로 빌드의 .pck 를 연다. SAMGUK_ROOT = 빌드 폴더 (그 아래 mods/ 를 쓴다).
##   godot --headless --main-pack <빌드>/samguk_srpg_3d.pck --script <이 파일> -- --edit --stage=edit --src=<소스 폴더>   모드를 만들어 내보낸다
##   godot --headless --main-pack <빌드>/samguk_srpg_3d.pck --script <이 파일> -- --stage=play --mods=끝까지_나눔.zip  그 zip 을 얹고 확인한다
var fails := 0
var src := ""


func ok(c: bool, what: String, more: Variant = "") -> void:
	print(("OK   " if c else "FAIL ") + what + ("" if c else "  " + str(more)))
	if not c:
		fails += 1


func at(path: String) -> Node:
	change_scene_to_file(path)
	for i in 400:
		await process_frame
		if current_scene and current_scene.scene_file_path == path and current_scene.is_node_ready():
			await process_frame
			return current_scene
	return null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			stage = a.get_slice("=", 1)
		if a.begins_with("--src="):
			src = a.trim_prefix("--src=")
	if stage == "edit":
		await _edit()
	else:
		await _play()
	print("fails=%d" % fails)
	quit(1 if fails else 0)


func _edit() -> void:
	ok(not ModStore.from_source() and ModStore.active.is_empty(), "--edit 는 켜 둔 모드 없이 시작한다")
	ok(ModStore.create("끝까지", {"name": "끝까지 시험"}) == "", "새 모드")
	ok(ModStore.create("끝까지", {}) != "" and ModStore.create("../x", {}) != "" and ModStore.create("a,b", {}) != "", "나쁜·겹친 이름은 거절")
	ModStore.open("끝까지")
	var base: String = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/liubei.json"))["title"]
	# 만화
	var pg := src + "/assets/story/liubei/ch02_win/book/page_0%d.png"
	var dir := EdAssets.STORY + "e2e_comic"
	var r := EdAssets.add_pages(dir, PackedStringArray([pg % 1, pg % 2, pg % 3]))
	ok(r["error"] == "" and EdAssets.pages(dir).size() == 3 and dir in EdAssets.comics(), "새 만화 3쪽", r)
	var p := EdAssets.pages(dir)
	var one := EdAssets.image_of(p[0]).get_data()
	ok(EdAssets.swap_pages(p[0], p[1]) == "" and EdAssets.image_of(p[1]).get_data() == one, "쪽 순서를 바꾸면 바로 보인다")
	ok(EdAssets.delete_page(dir, 0) == "" and EdAssets.pages(dir).size() == 2 and EdAssets.image_of(p[0]).get_data() == one, "첫 쪽을 지우면 뒤가 당겨진다", EdAssets.pages(dir))
	var orig := EdAssets.STORY + "huaxiong_duel"
	var n0 := EdAssets.pages(orig).size()
	ok(EdAssets.delete_page(orig, 0) != "" and EdAssets.pages(orig).size() == n0, "게임의 만화는 쪽을 지우지 못한다")
	ok(EdAssets.replace_page(EdAssets.pages(orig)[1], pg % 1) == "" and EdAssets.image_of(EdAssets.pages(orig)[1]).get_data() == one, "게임의 만화 쪽을 바꾼다")
	ok(EdAssets.copy_comic(EdAssets.STORY + "liubei/ch01_win", EdAssets.STORY + "e2e_copy") == "" and EdAssets.pages(EdAssets.STORY + "e2e_copy").size() == 3, "만화 복제")
	ok(EdAssets.replace_page(EdAssets.STORY + "scenes/e2e.png", src + "/assets/story/liubei/ch01_intro/scene.png") == "" and EdAssets.scenes().has(EdAssets.STORY + "scenes/e2e.png"), "새 삽화")
	ok(EdAssets.read_image(src + "/project.godot") == null, "그림이 아닌 파일은 거절")
	# 초상·소리·모형
	var img := EdAssets.read_image(src + "/assets/portraits/guanyu.png")
	ok(EdAssets.save_portrait("caocao", img, Vector3(0.5, 0.25, 0.5)) == "", "초상")
	ok(Portraits.for_name("조조") != null and Portraits.for_name("조조").get_size() == Vector2(520, 760), "초상이 바로 보인다")
	ok(EdAssets.save_sound(EdAssets.MUSIC + "e2e_song.wav", src + "/assets/audio/music/victory.wav") == "" and load(EdAssets.MUSIC + "e2e_song.wav") is AudioStream, "새 음악 (wav)")
	var ogg := src + "/../e2e.ogg"
	if FileAccess.file_exists(ogg):
		ok(EdAssets.save_sound(EdAssets.MUSIC + "title.wav", ogg) == "" and load(EdAssets.MUSIC + "title.wav") is AudioStreamOggVorbis, "음악 바꾸기 (ogg)", load(EdAssets.MUSIC + "title.wav"))
	ok(EdAssets.save_structure("e2e_house", src + "/assets/structures/house.glb", {"name": "시험 집", "blocks": true, "size": [2, 1]}) == "", "새 건물 모형")
	ok(EdAssets.save_structure("house", src + "/assets/structures/house.glb", {}) != "", "게임에 있는 건물 이름은 거절")
	ok(EdAssets.save_hero("e2e_hero", src + "/assets/units/heroes/hero_foot_bow.glb") == "", "새 장수 모형")
	var um := UnitModel.new()
	um.load_all()
	ok("e2e_hero" in um.hero_glbs and "hero_foot_bow" in um.hero_glbs, "유닛 에디터의 모형 목록", um.hero_glbs)
	# 시나리오
	var se := await at("res://scenes/editor/scenario_editor.tscn")
	se._switch_campaign(se._camp_paths.find("res://data/campaign/liubei.json"))
	se.model.data["title"] = base + " (고침)"
	se.model.steps(0, "intro").push_front({"comic": dir})
	se._select_chapter(0)
	se._select_step(0)
	se.set_step({"comic": EdAssets.STORY + "e2e_copy"})
	se.set_step({"comic": dir})
	se._undo()
	ok(String(se._cur_step()["comic"]).ends_with("e2e_copy"), "만화 고르기를 되돌린다")
	se._redo()
	se._set_ch("rewards", {"join": ["zhaoyun"], "items": [], "gold": 777})
	for i in se._cur_steps().size():                     # 모든 종류의 입력 칸이 열린다
		se._select_step(i)
		await process_frame
	se._edit_rewards()
	await process_frame
	se._edit_info()
	await process_frame
	ok(se._save() and JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/liubei.json"))["title"] == base + " (고침)", "기존 시나리오를 고쳐 저장하면 res:// 에 보인다")
	ok(FileAccess.file_exists(ModStore.mod_dir().path_join("data/campaign/liubei.json")), "저장은 모드 폴더에")
	ok(se.make_campaign("e2e_new", "끝까지 새 이야기", false) == "" and se.model.path.ends_with("e2e_new.json"), "새 시나리오", se.model.path)
	ok(se.make_campaign("liubei", "x", false) != "", "있는 이름은 거절")
	se.model.chapters()[0]["battle"] = "e2e_map"
	# 맵: 새 건물을 놓고 새 이름으로 저장
	MapModel.load_catalogs(true)
	var m: Variant = EdCommon.read_json("res://data/maps/zhuo_yt.json")
	m["structures"].append({"kind": "e2e_house", "cell": [1, 1]})
	m["name"] = "끝까지 맵"
	m["rules"]["music"] = "e2e_song"
	ok(EdCommon.write_json("res://data/maps/e2e_map.json", m) == "", "새 맵")
	se.model.load_refs()
	ok(se._save(), "새 시나리오 저장", se._status.text)
	for e in ["map", "unit", "skill", "rules", "world", "asset"]:
		var sc := await at("res://scenes/editor/%s_editor.tscn" % e)
		ok(sc != null, e + " 에디터가 열린다")
		if e == "asset":
			for t in 6:
				sc._tabs.current_tab = t
				await process_frame
			sc.load_model(src + "/assets/structures/house.glb")
			ok(sc._model_root.get_child_count() == 1 and "삼각형" in sc._model_info.text, "모형 미리보기", sc._model_info.text)
			sc.show_who("liubei")
			sc.load_portrait(src + "/assets/portraits/guanyu.png")
			ok(sc._face_view.texture != null, "얼굴 자르기 미리보기")
	# 빼기
	ok(not ModStore.remove([EdAssets.STORY + "e2e_copy/book/page_01.png"]) and EdAssets.pages(EdAssets.STORY + "e2e_copy").size() == 2, "더한 파일은 바로 사라진다", EdAssets.pages(EdAssets.STORY + "e2e_copy"))
	ok(ModStore.remove(["res://assets/portraits/face/caocao.png"]), "게임 파일을 덮은 것은 다시 켜야 돌아온다")
	ok(ModStore.problems.is_empty(), "걸러진 파일 없음", ModStore.problems)
	ok(ModStore.export_zip("끝까지", ModStore.mods_dir().path_join("끝까지_나눔.zip")) == "", "zip 내보내기")


func _play() -> void:
	var C: Node = root.get_node("Campaign")
	ok(ModStore.active.size() == 1 and ModStore.problems.is_empty(), "모드 하나를 얹었다", [ModStore.active, ModStore.problems])
	ok(C.SAVE_DIR.begins_with("user://test_saves"), "headless 는 시험용 저장", C.SAVE_DIR)
	ok("mod_" in ModStore.save_dir() and ModStore.save_dir() != "user://saves/", "모드 저장은 따로", ModStore.save_dir())
	var T = load("res://scripts/title.gd")
	var names: Array = T.campaigns().map(func(c): return c[1])
	ok("끝까지 새 이야기" in names and names.any(func(n): return String(n).ends_with("(고침)")), "타이틀 목록", names)
	ok(ComicBookViewer.exists(EdAssets.STORY + "e2e_comic") and EdAssets.pages(EdAssets.STORY + "e2e_comic").size() == 2, "만화")
	ok(ResourceLoader.exists(EdAssets.PORTRAITS + "face/caocao.png"), "뺀 그림은 게임의 것")
	ok(load(EdAssets.MUSIC + "e2e_song.wav") is AudioStream, "새 음악")
	ok(C.start("liubei"), "고친 유비전 시작")
	C.apply_rewards(C.current())
	ok(C.gold == 777 and C.roster.has("zhaoyun"), "고친 보상", [C.gold, C.roster.keys()])
	if not "끝까지 새 이야기" in names:
		return
	ok(C.start("e2e_new") and String(C.current()["battle"]) == "e2e_map", "새 시나리오 시작")
	C.battle_map = "e2e_map"
	var b := await at("res://scenes/battle.tscn")
	for i in 60:
		await process_frame
	ok(b != null and b.grid != null and b.grid.structures.any(func(s): return s["kind"] == "e2e_house"), "새 건물이 놓인 새 맵에서 전투")
