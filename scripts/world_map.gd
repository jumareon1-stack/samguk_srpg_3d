extends Node
## 월드맵: 시나리오 진행형 캠페인의 무대. 장(chapter)마다 intro 단계(해설·대사·카메라·행군·판도)를 돌리고,
## 전투가 있으면 "출진" → 전투 → 돌아와 win/lose 단계 → 다음 장. 보기는 2D 고지도 / 3D 수묵 지형 두 가지(Tab).
## 데이터·단계 형식: docs/월드맵_구조.md.  미리보기: --campaign=id --chapter=N --view=2d|3d --auto --shot=png [--steps=K]

const ERAS := [[184, "중평(中平)"], [190, "초평(初平)"], [194, "흥평(興平)"], [196, "건안(建安)"], [220, "황초(黃初)"],
	[227, "태화(太和)"], [233, "청룡(靑龍)"]]
const LEVEL_ZOOM := [1.0, 2.8, 8.0]
const MARCH_ZOOM := [9.0, 6.0]     # 행군을 따라가는 배율: 짧은 길 · 먼 길
const SEASON := {"spring": "봄", "summer": "여름", "autumn": "가을", "winter": "겨울"}

var geo: Dictionary
var places: Dictionary = {}        # id -> place dict
var routes: Array = []
var factions: Dictionary = {}
var adj: Dictionary = {}           # id -> [[other id, route index]]
var view2d: Node
var view3d: Node
var view: Node                     # the active one
var _args := {}
var _auto := false                 # preview: steps advance by themselves

# UI
var _ui: CanvasLayer
var _talk: PanelContainer
var _talk_face: TextureRect
var _talk_name: Label
var _talk_text: RichTextLabel
var _caption: Label
var _year: Label
var _title: Label
var _plaque: PanelContainer
var _chap: Label
var _pending: Label
var _talk_next: Label
var _menu_btn: Button
var _go: Button
var _form_btn: Button
var _formation: FormationPanel
var _notice_n := 0
var _levels: HBoxContainer
var _plan_btn: Button
var planning := false                # 계책을 고르는 중
var theater: TheaterView             # 열려 있는 전역도
var _view_btn: Button
var _advance := false
var _busy := false
var story_places := {}             # 이야기 중에 지도에 남길 곳 (비면 모두 보인다)
var _skip_story := false           # 건너뛰기를 눌렀다: 남은 단계는 판도·표시만 바로 적용


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_auto = _args.has("auto") or _args.has("shot") or _args.has("wshot") or _args.has("go")
	_load_data()
	# command-line campaign/chapter only on the first visit (the args stay set after a battle)
	if not Campaign.active or (_args.has("campaign") and not Campaign.has_meta("booted")):
		Campaign.start(String(_args.get("campaign", "yeonui")))
	if _args.has("chapter") and not Campaign.has_meta("booted"):
		Campaign.chapter = int(_args["chapter"])
		_replay_control_until(Campaign.chapter)
		for i in mini(Campaign.chapter, (Campaign.data.get("chapters", []) as Array).size()):   # 앞 장 보상(합류·보물)
			Campaign.chapter = i
			Campaign.apply_rewards(Campaign.data["chapters"][i])
		Campaign.chapter = int(_args["chapter"])
		Campaign.take_fresh()
		if _args.has("fakegrowth"):                   # preview: 그럴듯한 레벨·단계
			FormationPanel.debug_growth(Campaign.roster, int(_args["fakegrowth"]))
	Campaign.set_meta("booted", true)
	print("[CAMPAIGN] world: chapter %d result '%s'" % [Campaign.chapter + 1, Campaign.result])
	_build_ui()
	view2d = load("res://scripts/world_view_2d.gd").new()
	add_child(view2d)
	view2d.setup(self)
	if ResourceLoader.exists("res://scripts/world_view_3d.gd"):
		view3d = load("res://scripts/world_view_3d.gd").new()
		add_child(view3d)
		view3d.setup(self)
	_set_view(String(_args.get("view", Campaign.view)))
	Sfx.music("world")
	_run()


func _load_data() -> void:
	geo = BattleGrid.read_json("res://data/world/geo.json")
	for p in BattleGrid.read_json("res://data/world/places.json"):
		places[String(p["id"])] = p
	routes = BattleGrid.read_json("res://data/world/routes.json")
	factions = BattleGrid.read_json("res://data/world/factions.json")
	for i in routes.size():
		var r: Dictionary = routes[i]
		for pair in [[r["a"], r["b"]], [r["b"], r["a"]]]:
			if not adj.has(pair[0]):
				adj[pair[0]] = []
			adj[pair[0]].append([String(pair[1]), i])


## Jumping straight to a chapter (preview / continue): apply every earlier chapter's control changes.
func _replay_control_until(n: int) -> void:
	Campaign.control = (Campaign.data.get("start_control", {}) as Dictionary).duplicate()
	var ch: Array = Campaign.data.get("chapters", [])
	for i in mini(n, ch.size()):
		for part in ["intro", "win"]:
			for st in ch[i].get(part, []):
				if st.has("control"):
					Campaign.control.merge(st["control"], true)


# ------------------------------------------------------------------ geometry shared by both views

func proj(lon: float, lat: float) -> Vector2:
	return MapProj.proj(geo, lon, lat)


func proj_pts(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(proj(float(p[0]), float(p[1])))
	return out


func map_size() -> Vector2:
	return MapProj.size(geo)


func place_pos(id: String) -> Vector2:
	var p: Dictionary = places.get(id, {})
	return proj(float(p.get("lon", 110)), float(p.get("lat", 32))) if not p.is_empty() else map_size() * 0.5


## Points of a route from a to b (with its bends), in map units.
func route_pts(a: String, b: String) -> PackedVector2Array:
	for e in adj.get(a, []):
		if e[0] == b:
			var r: Dictionary = routes[e[1]]
			var mid := proj_pts(r.get("via", []))
			if String(r["a"]) != a:
				mid.reverse()
			var out := PackedVector2Array([place_pos(a)])
			out.append_array(mid)
			out.append(place_pos(b))
			return out
	return PackedVector2Array([place_pos(a), place_pos(b)])


## Shortest chain of places a → b over the route network (BFS by hops).
func path_ids(a: String, b: String) -> Array[String]:
	var prev := {a: ""}
	var q: Array[String] = [a]
	while not q.is_empty():
		var c: String = q.pop_front()
		if c == b:
			break
		for e in adj.get(c, []):
			if not prev.has(e[0]):
				prev[e[0]] = c
				q.append(e[0])
	var out: Array[String] = []
	if not prev.has(b):
		return [a, b]
	var c := b
	while c != "":
		out.push_front(c)
		c = prev[c]
	return out


func march_pts(path: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in path.size() - 1:
		var hop := path_ids(String(path[i]), String(path[i + 1]))
		for k in hop.size() - 1:
			var seg := route_pts(hop[k], hop[k + 1])
			if not out.is_empty():
				seg.remove_at(0)
			out.append_array(seg)
	return out


## march_pts 와 짝: 구간마다 물길(강·바다)인가
func march_wet(path: Array) -> PackedByteArray:
	var out := PackedByteArray()
	for i in path.size() - 1:
		var hop := path_ids(String(path[i]), String(path[i + 1]))
		for k in hop.size() - 1:
			var kind := "road"
			for e in adj.get(hop[k], []):
				if e[0] == hop[k + 1]:
					kind = String(routes[e[1]].get("kind", "road"))
					break
			for n in route_pts(hop[k], hop[k + 1]).size() - 1:
				out.append(1 if kind in ["river", "sea"] else 0)
	return out


func faction_color(f: String) -> Color:
	var c: Array = factions.get(f, {}).get("color", [0.4, 0.4, 0.4])
	return Color(float(c[0]), float(c[1]), float(c[2])) if float(c[0]) <= 1.0 and float(c[1]) <= 1.0 and float(c[2]) <= 1.0 \
		else Color8(int(c[0]), int(c[1]), int(c[2]))


# ------------------------------------------------------------------ campaign flow

func _run() -> void:
	await get_tree().process_frame
	if _args.has("notice") and not Campaign.has_meta("noticed"):    # preview: 결과 알림 (가짜 성장·보상)
		Campaign.set_meta("noticed", true)
		await _show_growth(FormationPanel.debug_growth_log(Campaign.roster))
		await _show_rewards(Campaign.apply_rewards(Campaign.current()), int(Campaign.current().get("rewards", {}).get("gold", 0)))
	if Campaign.result != "":
		var ch := Campaign.current()
		var won := Campaign.result == "win"
		await _show_growth(Campaign.last_growth)
		await run_steps(ch.get("win" if won else "lose", []))
		print("[CAMPAIGN] %s steps done for chapter %d" % [Campaign.result, Campaign.chapter + 1])
		if won:
			var gold0 := Campaign.gold
			Campaign.advance()
			await _show_rewards(Campaign.last_rewards, Campaign.gold - gold0)
		else:
			Campaign.result = ""
	if Campaign.finished():
		_title.text = String(Campaign.data.get("title", "")) + " — 완"
		print("[CAMPAIGN] finished")
		if _args.has("wshot"):
			await _say_caption("이야기는 여기서 끝난다.", 3.0)
			_shoot("_end")
			get_tree().quit()
		elif _auto or DisplayServer.get_name() == "headless":
			await _say_caption("이야기는 여기서 끝난다.", 3.0)
		else:
			_ending()
		return
	var ch := Campaign.current()
	_chap.text = "제 %d 장" % (Campaign.chapter + 1)
	_title.text = String(ch.get("title", ""))
	_pending.visible = not Campaign.story_ready()
	_plaque.visible = true
	_plaque.reset_size()
	var steps: Array = ch.get("intro", [])
	_focus_story(steps)
	var first := steps.filter(func(s): return s.has("year"))      # 이야기가 더 옛날부터 시작하면 그 해부터 보인다
	if ch.has("year") and (first.is_empty() or int(first[0]["year"]) > int(ch["year"])):
		await _show_year(int(ch["year"]), String(ch.get("season", "")))
	if _args.has("steps"):
		steps = steps.slice(0, int(_args["steps"]))
	await run_steps(steps)
	if String(ch.get("battle", "")) != "":
		var has_plan := not BattlePlan.steps(String(ch["battle"])).is_empty()
		if has_plan and (not _auto or _args.has("planview")):      # 전역도가 있는 싸움: 계책부터 고른다
			await choose_plan()
		_plan_btn.visible = has_plan
		_go.text = "출진 — %s" % String(ch.get("battle_title", ch.get("title", "")))
		_go.visible = true
		_form_btn.visible = true
		if not _auto or _args.has("formation"):       # 이야기가 끝나면 바로 정비 화면 (미리보기는 --formation)
			open_formation(true)
		print("[CAMPAIGN] chapter %d intro done, battle %s ready" % [Campaign.chapter + 1, ch["battle"]])
		var gone := int(Campaign.get_meta("gone", 0))
		if gone < int(_args.get("go", "0")):          # test: press 출진 by itself
			Campaign.set_meta("gone", gone + 1)
			await get_tree().create_timer(1.0).timeout
			_shoot("_ready_ch%d" % (Campaign.chapter + 1))
			Campaign.enter_battle(String(ch["battle"]))
			return
	else:
		print("[CAMPAIGN] chapter %d has no battle, next" % (Campaign.chapter + 1))
		Campaign.advance()
		await _run()
		return
	if _args.has("wshot"):
		await get_tree().create_timer(1.5).timeout
		_shoot("")
		get_tree().quit()
	if _args.has("shot"):
		await get_tree().create_timer(1.5).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png(String(_args["shot"]))
		get_tree().quit()


func _shoot(suffix: String) -> void:
	if not _args.has("wshot"):
		return
	var p := String(_args["wshot"])
	get_viewport().get_texture().get_image().save_png(p.get_basename() + suffix + ".png")


func run_steps(steps: Array) -> void:
	_busy = true
	_skip_story = false
	_focus_story(steps)
	var btn: StorySkip = null
	if not _auto and not steps.is_empty():
		btn = StorySkip.open(self, "이야기 건너뛰기 ≫ (S)", skip_story)
	for st in steps:
		if _skip_story:
			await _step_now(st)
		else:
			await _step(st)
	if btn:
		btn.queue_free()
	_skip_story = false
	_busy = false
	_focus_story([])
	_talk.visible = false
	_talk_face.visible = false


## 이야기에 나오는 곳만 지도에 남긴다: 카메라가 가는 곳, 행군길, 표시, 싸움터, 해설·대사에 나온 지명.
func _focus_story(steps: Array) -> void:
	story_places = places_in(steps)
	if not story_places.is_empty():
		var b := String(Campaign.current().get("battle", ""))
		for id in places:
			if b != "" and b in (places[id].get("battle_maps", []) as Array):
				story_places[id] = true
	for v in _views():
		v.refresh_story()


func places_in(steps: Array) -> Dictionary:
	var out := {}
	var text := ""
	for st in steps:
		text += String(st.get("narrate", "")) + " " + String(st.get("say", "")) + " "
		if st.get("focus") is String:
			out[st["focus"]] = true
		if st.has("mark"):
			out[String(st["mark"]["place"])] = true
		if st.has("march"):
			var path: Array = st["march"]["path"]
			for i in path.size():
				out[String(path[i])] = true
				if i > 0:
					for id in path_ids(String(path[i - 1]), String(path[i])):
						out[id] = true
	text = text.replace("사로잡", "")                    # 지명 '사로'와 헷갈리지 않게
	var names := {}
	for id in places:
		names[String(places[id].get("name", "")).get_slice("(", 0).strip_edges()] = id
	var order := names.keys()
	order.sort_custom(func(x, y): return String(x).length() > String(y).length())     # 양평관을 양평보다 먼저
	for nm in order:
		if String(nm).length() >= 2 and String(nm) in text:
			out[names[nm]] = true
			text = text.replace(nm, " ")
	return out


## 지금 나오는 이야기(해설·대사·삽화·만화·행군)를 모두 건너뛴다.
func skip_story() -> void:
	if not _busy or _skip_story:
		return
	_skip_story = true
	_talk.visible = false
	_talk_face.visible = false
	if StorySkip.active():
		StorySkip.current.visible = false
	for c in get_children():
		if c is StoryScene or c is ComicBookViewer or c is WebtoonViewer:
			c.skip()


## 건너뛴 단계: 남는 것(합류·판도·표시·행군 깃발·카메라)만 바로 적용한다.
func _step_now(st: Dictionary) -> void:
	var m := {}
	if st.has("join"):
		Campaign.grant(st)
		Campaign.take_fresh()                     # 건너뛴 이야기: 연출 없이 도감에만
	for k in ["control", "mark"]:
		if st.has(k):
			m[k] = st[k]
	if st.has("focus"):
		m.merge({"focus": st["focus"], "zoom": st.get("zoom", 2.5), "dur": 0.0})
	if st.has("march"):
		m["march"] = (st["march"] as Dictionary).duplicate()
		m["march"]["dur"] = 0.05
	if not m.is_empty():
		await _step(m)


func _step(st: Dictionary) -> void:
	if st.has("unless_comic") and ComicBookViewer.exists(String(st["unless_comic"])):      # 만화가 이미 들려준 해설·대사
		return
	if st.has("year"):
		await _show_year(int(st["year"]), String(st.get("season", "")))
	if st.has("focus"):
		var p := place_pos(String(st["focus"])) if typeof(st["focus"]) == TYPE_STRING else proj(float(st["focus"][0]), float(st["focus"][1]))
		await view.focus(p, float(st.get("zoom", 2.5)), float(st.get("dur", 1.6)))
	if st.has("control"):
		Campaign.control.merge(st["control"], true)
		_refresh_views()
		Sfx.play("brush")
		await _pause(0.6)
	if st.has("mark"):
		var m: Dictionary = st["mark"]
		Sfx.play("stamp")
		for v in _views():
			v.mark(String(m["place"]), String(m.get("icon", "battle")))
	if st.has("march"):
		var m: Dictionary = st["march"]
		var pts := march_pts(m["path"])
		if not _skip_story:
			Sfx.play("march")
		var far := 0.0
		for i in pts.size() - 1:
			far += pts[i].distance_to(pts[i + 1])
		var dur := maxf(float(m.get("dur", 0.0)), clampf(far / 24.0, 3.0, 9.0)) if not _skip_story else 0.05
		var near: bool = view == view2d and not _skip_story and not pts.is_empty() and bool(m.get("cam", true))
		var back: Array = view.get_focus()
		if near:                # 떠나는 군대에게 다가간다
			await view2d.focus(pts[0], lerpf(MARCH_ZOOM[0], MARCH_ZOOM[1], clampf((far - 40.0) / 260.0, 0.0, 1.0)), 1.0)
		var wet := march_wet(m["path"])
		for v in _views():      # both views march (fire and forget) so switching views mid-way stays in step
			v.march.call(String(m.get("faction", "")), String(m.get("label", "")), pts, dur, bool(m.get("stay", true)), v == view, m, wet)
		if near:
			view2d.follow(true)
		await _pause(dur + (0.0 if _skip_story else 0.7))
		if _skip_story:
			view2d.finish_marches()
		if near:                # 물러나며 다음 이야기로 (기다리지 않는다)
			view2d.focus(back[0], back[1], 1.2 if not _skip_story else 0.0)
	if st.has("theater") and TheaterView.exists(String(st["theater"])):       # 전역도: 싸움터 둘레에 군대가 모인다
		if not _skip_story:
			await open_theater(String(st["theater"])).play()
	elif theater and (st.has("focus") or st.has("march") or st.has("year")):      # 이야기가 다른 곳으로 가면 닫는다
		close_theater()
	if st.has("scene") and not _skip_story:                     # 삽화 나레이션 (scripts/story_scene.gd)
		var lines: Array = st.get("lines", [])
		if lines.is_empty() and st.has("lines_from"):
			var lj: Variant = BattleGrid.read_json(String(st["lines_from"])) if FileAccess.file_exists(String(st["lines_from"])) else null
			lines = lj if lj is Array else []
		var img := String(st["scene"])
		if not (ResourceLoader.exists(img) or FileAccess.file_exists(img)):
			img = ""
		if img != "" or not lines.is_empty():     # 그림도 글도 없으면 (아직 만들기 전) 건너뛴다
			await StoryScene.play(self, img, lines, _auto)
	if st.has("comic") and not _auto and not _skip_story:       # 만화책·웹툰 (폴더에 쪽이 없으면 건너뜀)
		if not ComicBookViewer.exists(String(st["comic"])):
			if String(st["comic"]).ends_with("_intro") and int(st.get("pages", [1])[0]) == 1:        # 아직 그리지 않은 장: 한 번만 알린다 (승리 만화는 조용히 넘어간다)
				await _say_caption("이 장의 만화는 준비중입니다", 2.0)
		elif String(st.get("mode", "book")) == "scroll":
			await WebtoonViewer.play(self, String(st["comic"]), "", st.get("pages", []))
		else:
			await ComicBookViewer.play(self, String(st["comic"]), "", st.get("pages", []))
	if st.has("narrate") and not _skip_story:
		await _say_caption(String(st["narrate"]), float(st.get("hold", 0.0)))
	if st.has("say") and not _skip_story:
		await _say(String(st.get("who", "")), String(st["say"]))
	if st.has("join"):
		await _show_rewards(Campaign.grant(st), 0)
	if st.has("wait"):
		await _pause(float(st["wait"]))


func _views() -> Array:
	return [view2d] if view3d == null else [view2d, view3d]


func _refresh_views() -> void:
	for v in _views():
		v.refresh_control()


func _set_view(which: String) -> void:
	if which == "3d" and view3d == null:
		which = "2d"
	if theater and not theater.playing:      # 이야기가 도는 동안에는 전역도가 위에 남는다
		close_theater()
	var cam_state: Variant = view.get_focus() if view else null
	view = view3d if which == "3d" else view2d
	for v in _views():
		v.set_active(v == view)
	if cam_state != null:
		view.focus(cam_state[0], cam_state[1], 0.0)
	Campaign.view = which
	if _view_btn:
		_view_btn.text = "지형 보기 (Tab)" if which == "2d" else "고지도 보기 (Tab)"
		_view_btn.visible = view3d != null


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_TAB and planning:
			pass
		elif e.keycode == KEY_TAB:
			_set_view("2d" if view == view3d else "3d")
		elif e.keycode == KEY_S:
			skip_story()
		elif e.keycode == KEY_ESCAPE:
			open_menu()
		elif e.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_advance = true
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _busy:
		_advance = true
	elif not _busy and view == view2d:          # 이야기가 멈춘 동안에는 지도를 끌고 확대한다
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			(theater if theater else view2d).zoom_at(e.position, 1.15 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
		elif e is InputEventMouseMotion and e.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
			(theater if theater else view2d).pan(e.relative)


func _process(_dt: float) -> void:
	if _levels == null:
		return
	_levels.visible = not _busy and not planning and view == view2d
	if _levels.visible:
		var l: int = 2 if theater else view2d.level()
		for i in 3:
			(_levels.get_child(i) as Button).set_pressed_no_signal(i == l)


## 전역도 (scripts/theater_view.gd)
func open_theater(battle: String, whole := false) -> TheaterView:
	if theater and theater.id != battle:
		close_theater()
	_talk.visible = false
	_talk_face.visible = false
	if theater == null:
		theater = TheaterView.open(self, battle)
	if whole:
		theater.show_all()
		if Campaign.plans.has(battle):          # 골라 둔 계책도 보인다
			var d := []
			for o in BattlePlan.options(battle, Campaign.plans[battle]):
				d.append_array(o.get("draw", []))
			theater.show_plan(d, [])
	for c in theater.get_children():          # 서서히 펼친다
		if c is CanvasItem:
			c.modulate.a = 0.0
			create_tween().tween_property(c, "modulate:a", 1.0, 0.5)
	return theater


## 계책 고르기 (scripts/plan_panel.gd). 고른 것은 Campaign.plans 에 남아 전투의 시작을 바꾼다.
func choose_plan() -> void:
	var id := _battle_id()
	if planning or BattlePlan.steps(id).is_empty():
		return
	planning = true
	var shown := [_go, _form_btn, _plan_btn, _view_btn].filter(func(b): return b.visible)
	for b in shown:
		b.visible = false
	if view != view2d:
		_set_view("2d")
	if theater == null:
		open_theater(id, true)
	else:
		theater.show_all()
	var p := PlanPanel.new()
	p.setup(theater, BattlePlan.steps(id), Campaign.plans.get(id, []))
	_ui.add_child(p)
	Sfx.play("ui_open")
	Campaign.plans[id] = await p.done
	if not _auto:
		Campaign.save()
	print("[PLAN] %s: %s" % [id, BattlePlan.summary(id, Campaign.plans[id])])
	for b in shown:
		b.visible = true
	planning = false


func close_theater() -> void:
	if theater:
		theater.close()
		theater = null


func _battle_id() -> String:
	var chs: Array = Campaign.data.get("chapters", [])
	return String(chs[Campaign.chapter].get("battle", "")) if Campaign.chapter >= 0 and Campaign.chapter < chs.size() else ""


## 지도 3단계: 전국도(0) · 지방도(1) · 군대(2, 마지막으로 행군한 군대나 싸움터)
func set_level(i: int) -> void:
	if i == 2 and TheaterView.exists(_battle_id()):      # 싸움터의 전역도가 있는 장
		if theater == null:
			open_theater(_battle_id(), true)
		return
	close_theater()
	var p: Vector2 = view2d.get_focus()[0]
	var spot: Variant = view2d.army_pos()
	if spot == null and view2d.target() != "":
		spot = place_pos(view2d.target())
	if i == 2 and spot != null:
		p = spot
	elif i == 1 and view2d.level() == 0 and spot != null:
		p = spot
	view2d.focus(p if i > 0 else map_size() * 0.5, LEVEL_ZOOM[i], 0.7)


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	_plaque = PanelContainer.new()                  # 장 제목판: "제 N 장" 인장 + 제목
	_plaque.add_theme_stylebox_override("panel", InkUI.paper(10, 0.93))
	_plaque.position = Vector2(20, 16)
	_plaque.visible = false
	_ui.add_child(_plaque)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 12)
	_plaque.add_child(ph)
	_chap = InkUI.label("", 19, Color(0.99, 0.95, 0.87))
	_chap.add_theme_stylebox_override("normal", InkUI.box(InkUI.RED, Color(0.36, 0.08, 0.05), 1, 3, 7))
	_chap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(_chap)
	_title = _label(27, InkUI.INK)
	_title.add_theme_font_override("font", InkUI.serif(700))
	ph.add_child(_title)
	_pending = InkUI.label("이야기 준비중", 15, InkUI.INK_SOFT)
	_pending.add_theme_stylebox_override("normal", InkUI.box(InkUI.PAPER_DARK, InkUI.INK_SOFT, 1, 3, 5))
	_pending.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(_pending)
	_year = _label(50, Color(0.97, 0.93, 0.84))
	_year.add_theme_font_override("font", InkUI.serif(700))
	_year.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_year.position = Vector2(-500, 330)
	_year.size = Vector2(1000, 70)
	_year.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_year.modulate.a = 0.0
	_ui.add_child(_year)
	InkBand.behind(_year, Vector2(240, 22)).ragged = 240.0
	_caption = _label(25, Color(0.97, 0.93, 0.84))
	_caption.add_theme_font_override("font", InkUI.serif(500))
	_caption.add_theme_constant_override("line_spacing", 8)
	_caption.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.position = Vector2(-520, -190)
	_caption.size = Vector2(1040, 100)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.modulate.a = 0.0
	_ui.add_child(_caption)
	InkBand.behind(_caption, Vector2(260, 20)).ragged = 260.0
	# dialogue box: portrait on the left, name and text
	_talk = PanelContainer.new()
	var sb := InkUI.paper(18)
	sb.content_margin_left = 220
	sb.content_margin_right = 28
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	_talk.add_theme_stylebox_override("panel", sb)
	_talk.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_talk.position = Vector2(-620, -210)
	_talk.size = Vector2(1240, 180)
	_talk.visible = false
	_ui.add_child(_talk)
	var box := VBoxContainer.new()
	_talk.add_child(box)
	_talk_name = _label(28, Color(0.5, 0.12, 0.06))
	_talk_name.add_theme_font_override("font", InkUI.serif(700))
	box.add_child(_talk_name)
	_talk_text = RichTextLabel.new()
	_talk_text.bbcode_enabled = true
	_talk_text.fit_content = true
	_talk_text.custom_minimum_size = Vector2(980, 100)
	_talk_text.add_theme_font_size_override("normal_font_size", 24)
	_talk_text.add_theme_color_override("default_color", Color(0.12, 0.08, 0.05))
	box.add_child(_talk_text)
	_talk_next = InkUI.label("▼", 18, InkUI.RED)                # 다음 줄 표시 (깜빡인다)
	_talk_next.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_talk_next.position = Vector2(574, -66)
	_talk_next.visible = false
	_talk.visibility_changed.connect(func(): _talk_next.visible = _talk.visible)
	var bl := create_tween().set_loops()
	bl.tween_property(_talk_next, "modulate:a", 0.15, 0.55)
	bl.tween_property(_talk_next, "modulate:a", 1.0, 0.55)
	_talk_face = TextureRect.new()        # bust standing over the left end of the box
	_talk_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_talk_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_talk_face.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_talk_face.position = Vector2(-640, -330)
	_talk_face.size = Vector2(230, 336)
	_talk_face.visible = false
	_ui.add_child(_talk_face)
	_ui.add_child(_talk_next)
	# buttons
	_go = Button.new()
	_go.add_theme_font_size_override("font_size", 28)
	_go.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_go.position = Vector2(-420, -96)
	_go.size = Vector2(380, 64)
	_go.visible = false
	_go.pressed.connect(func(): open_formation(true))       # 출진 → 편성 창 → 그 창의 "출진"
	_ui.add_child(_go)
	_form_btn = Button.new()
	_form_btn.text = "정비"
	_form_btn.add_theme_font_size_override("font_size", 24)
	_form_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_form_btn.position = Vector2(-580, -96)
	_form_btn.size = Vector2(140, 64)
	_form_btn.visible = false
	_form_btn.pressed.connect(func(): open_formation(false))
	_ui.add_child(_form_btn)
	_plan_btn = Button.new()
	_plan_btn.text = "계책"
	_plan_btn.add_theme_font_size_override("font_size", 24)
	_plan_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_plan_btn.position = Vector2(-740, -96)
	_plan_btn.size = Vector2(140, 64)
	_plan_btn.visible = false
	_plan_btn.pressed.connect(choose_plan)
	_ui.add_child(_plan_btn)
	_view_btn = Button.new()
	_view_btn.add_theme_font_size_override("font_size", 18)
	_view_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_view_btn.position = Vector2(-230, 16)
	_view_btn.size = Vector2(210, 40)
	_view_btn.pressed.connect(func(): _set_view("2d" if view == view3d else "3d"))
	_ui.add_child(_view_btn)
	_menu_btn = Button.new()
	_menu_btn.text = "메뉴 (Esc)"
	_menu_btn.add_theme_font_size_override("font_size", 18)
	_menu_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_menu_btn.position = Vector2(-360, 16)
	_menu_btn.size = Vector2(120, 40)
	_menu_btn.pressed.connect(open_menu)
	_ui.add_child(_menu_btn)
	_levels = HBoxContainer.new()                   # 전국 · 지방 · 군대
	_levels.add_theme_constant_override("separation", 4)
	_levels.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_levels.position = Vector2(-230, 64)
	for i in 3:
		var b := Button.new()
		b.text = ["전국", "지방", "군대"][i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(67, 34)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 17)
		b.tooltip_text = ["나라 전체를 본다", "한 지방을 가까이 본다", "행군한 군대를 가까이 본다"][i]
		b.pressed.connect(set_level.bind(i))
		_levels.add_child(b)
	_ui.add_child(_levels)
	_ink_buttons()


## 먹·종이 단추 (InkUI); 출진은 주홍 인주 단추
func _ink_buttons() -> void:
	var th := InkUI.theme()
	for b in [_go, _form_btn, _plan_btn, _view_btn, _menu_btn]:
		b.theme = th
		b.add_theme_stylebox_override("normal", InkUI.box(Color(0.93, 0.89, 0.8, 0.94), InkUI.INK, 2, 3, 8))
		b.add_theme_stylebox_override("hover", InkUI.box(Color(0.97, 0.93, 0.84, 0.98), InkUI.RED, 2, 3, 8))
		b.add_theme_stylebox_override("pressed", InkUI.box(Color(0.82, 0.76, 0.64), InkUI.INK, 2, 3, 8))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_view_btn.add_theme_stylebox_override("normal", InkUI.box(Color(0.93, 0.89, 0.8, 0.82), InkUI.INK_SOFT, 1, 3, 6))
	_view_btn.add_theme_color_override("font_color", InkUI.INK_SOFT)
	_menu_btn.add_theme_stylebox_override("normal", InkUI.box(Color(0.93, 0.89, 0.8, 0.82), InkUI.INK_SOFT, 1, 3, 6))
	_menu_btn.add_theme_color_override("font_color", InkUI.INK_SOFT)
	for b in _levels.get_children():
		b.theme = th
		b.add_theme_stylebox_override("normal", InkUI.box(Color(0.93, 0.89, 0.8, 0.82), InkUI.INK_SOFT, 1, 3, 4))
		b.add_theme_stylebox_override("hover", InkUI.box(Color(0.97, 0.93, 0.84, 0.98), InkUI.RED, 1, 3, 4))
		b.add_theme_stylebox_override("pressed", InkUI.box(InkUI.RED, Color(0.36, 0.08, 0.05), 1, 3, 4))
		b.add_theme_color_override("font_color", InkUI.INK_SOFT)
		b.add_theme_color_override("font_pressed_color", Color(0.99, 0.95, 0.87))
	InkUI.seal(_go)


func open_menu() -> void:
	GameMenu.open(self, "메뉴", [["계속하기", Callable(), false],
		["타이틀로", func():
			Campaign.leave()
			InkWipe.go(get_tree(), "res://scenes/title.tscn"), true]], [
		["클릭 · Space", "다음 대사"], ["S", "이야기 건너뛰기"], ["Esc", "메뉴 · 그림 닫기"],
		["Tab", "고지도 / 지형 보기"], ["끌기 · 휠", "지도 옮기기 · 확대"],
		["저장", "장을 마칠 때와 정비를 닫을 때 자동"]])


func _label(sz: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _pause(t: float) -> void:
	var left := 0.05 if _skip_story else t
	while left > 0.0:
		await get_tree().process_frame
		left = minf(left - get_process_delta_time(), 0.05) if _skip_story else left - get_process_delta_time()


func _wait_click(auto_t: float) -> void:
	_advance = false
	if _auto:
		await _pause(auto_t)
		return
	while not _advance and not _skip_story:
		await get_tree().process_frame
	if _advance:
		Sfx.play("ui_click", -5.0)
	_advance = false


func _say(who: String, text: String) -> void:
	_talk.visible = true
	_talk_name.text = who
	var tex := Portraits.for_name(who)
	_talk_face.texture = tex
	_talk_face.visible = tex != null
	_talk_text.text = text
	_talk_text.visible_ratio = 0.0
	var tw := create_tween()
	tw.tween_property(_talk_text, "visible_ratio", 1.0, clampf(text.length() * 0.03, 0.3, 2.0))
	await _wait_click(1.0 + text.length() * 0.04)
	tw.kill()
	_talk_text.visible_ratio = 1.0


func _say_caption(text: String, hold: float) -> void:
	_talk.visible = false
	_talk_face.visible = false
	_caption.text = text
	var tw := create_tween()
	tw.tween_property(_caption, "modulate:a", 1.0, 0.5)
	await tw.finished
	if hold > 0.0:
		await _pause(hold)
	else:
		await _wait_click(1.2 + text.length() * 0.04)
	var tw2 := create_tween()
	tw2.tween_property(_caption, "modulate:a", 0.0, 0.4)
	await tw2.finished


static func era(year: int) -> String:
	var name := ""
	var start := 0
	for e in ERAS:
		if year >= int(e[0]):
			name = String(e[1])
			start = int(e[0])
	return "%s %s년" % [name, "원" if year == start else str(year - start + 1)] if name != "" else ""


func _show_year(y: int, season: String) -> void:
	Sfx.play("year")
	_year.text = "서기 %d년 · %s%s" % [y, era(y), (" " + String(SEASON.get(season, ""))) if season != "" else ""]
	var tw := create_tween()
	tw.tween_property(_year, "modulate:a", 1.0, 0.6)
	tw.tween_interval(1.4 if not _auto else 0.8)
	tw.tween_property(_year, "modulate:a", 0.0, 0.8)
	await _pause(1.2)


# ------------------------------------------------------------------ 편성 창 · 결과 알림

## 편성·육성 창. go=true 면 창의 "출진" 단추로 전투에 들어간다.
func open_formation(go: bool) -> void:
	if is_instance_valid(_formation):
		return
	_formation = FormationPanel.new()
	Sfx.play("ui_open")
	Sfx.music("prep")
	_formation.setup(Campaign, go)
	_formation.closed.connect(func(go_now: bool):
		_formation = null
		if not _auto:
			Campaign.save()                           # 바꾼 장비·스킬을 남긴다
		if go_now:
			Campaign.enter_battle(String(Campaign.current()["battle"]))
		else:
			Sfx.music("world"))
	_ui.add_child(_formation)


## Growth log [[name, old_lv, new_lv, old_tier, new_tier, gained], …] → 장수마다 한 줄 카드.
func _show_growth(log: Array) -> void:
	if log.is_empty():
		return
	var rows: Array = []
	var quiet: Array = []                                 # 경험만 쌓인 장수는 아래에 얼굴로 모은다
	for e in log:
		var up := int(e[2]) > int(e[1])
		if not up and int(e[4]) <= int(e[3]) and not (e.size() > 6 and not (e[6] as Array).is_empty()) \
				and not (e.size() > 8 and not (e[8] as Array).is_empty()) and not (e.size() > 9 and String(e[9]) != ""):
			quiet.append(e)
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		h.add_child(InkUI.face(String(e[0]), 58))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 12)
		v.add_child(top)
		var n := InkUI.label(String(e[0]), 23)
		n.add_theme_font_override("font", InkUI.serif(700))
		n.custom_minimum_size = Vector2(110, 0)
		top.add_child(n)
		top.add_child(InkUI.label("Lv %d → %d" % [int(e[1]), int(e[2])] if up else "Lv %d" % int(e[2]), 21 if up else 18, InkUI.RED if up else InkUI.INK_SOFT))
		if int(e[4]) > int(e[3]):
			top.add_child(_chip("병종 %d단계로" % int(e[4]), InkUI.RED))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(sp)
		top.add_child(InkUI.label("경험 +%d" % (int(e[5]) if e.size() > 5 else 0), 16, InkUI.INK_SOFT))
		var more: Array[Array] = []
		if e.size() > 7 and e[7] is Dictionary and not (e[7] as Dictionary).is_empty():   # 능력치 상승
			more.append([Growth.gains_text(e[7]), InkUI.INK])
		if e.size() > 6 and not (e[6] as Array).is_empty():                          # 특성 등급·새 특성·고유 각성
			more.append(["특성  " + " · ".join(PackedStringArray(e[6])), Color(0.48, 0.29, 0.06)])
		if e.size() > 8 and not (e[8] as Array).is_empty():                          # 새로 배운 스킬
			var ns: Array = e[8]
			more.append(["새 스킬  %s%s" % [" · ".join(PackedStringArray(ns.slice(0, 5))), (" 외 %d" % (ns.size() - 5)) if ns.size() > 5 else ""], Color(0.11, 0.35, 0.48)])
		if e.size() > 9 and String(e[9]) != "":                                      # 병종 숙련 → 적성
			more.append([String(e[9]), InkUI.RED])
		for m in more:
			var l := InkUI.label(String(m[0]), 16, m[1])
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
		rows.append(h)
	if not quiet.is_empty():
		var f := HFlowContainer.new()
		f.add_theme_constant_override("h_separation", 18)
		f.add_theme_constant_override("v_separation", 10)
		for e in quiet:
			var c := HBoxContainer.new()
			c.add_theme_constant_override("separation", 7)
			c.custom_minimum_size = Vector2(176, 0)
			var nm := String(e[0]).trim_suffix("(대기)")
			c.add_child(InkUI.face(nm, 38))
			var t := VBoxContainer.new()
			t.add_theme_constant_override("separation", -2)
			t.add_child(InkUI.label("%s  Lv %d" % [nm, int(e[2])], 16))
			t.add_child(InkUI.label("경험 +%d%s" % [int(e[5]) if e.size() > 5 else 0, "  대기" if nm != String(e[0]) else ""], 13, InkUI.INK_SOFT))
			c.add_child(t)
			f.add_child(c)
		if not rows.is_empty():
			rows.append(InkUI.rule(Color(0.16, 0.13, 0.1, 0.2)))
		rows.append(f)
	await _notice("성장", rows)


func _chip(text: String, col: Color) -> Label:
	var l := InkUI.label(text, 15, Color(0.99, 0.95, 0.87))
	l.add_theme_stylebox_override("normal", InkUI.box(col, Color(0, 0, 0, 0), 0, 3, 5))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _show_rewards(lines: Array, gold_gain: int) -> void:
	var fresh := Campaign.take_fresh()
	if not fresh.is_empty():                              # 이름난 보물은 두루마리로 따로
		var was := _busy
		_busy = true
		if StorySkip.active():
			StorySkip.current.visible = false
		await TreasureReveal.play(_ui, fresh, Campaign.roster, _auto)
		if StorySkip.active():
			StorySkip.current.visible = not _skip_story
		_busy = was
		var shown := fresh.map(func(i): return InkUI.item_name(String(i)) + " → ")
		lines = lines.filter(func(l): return not shown.any(func(s): return String(l).begins_with(s)))
	var rows: Array = []
	var joined := HFlowContainer.new()                    # 새 장수는 초상으로 크게
	joined.alignment = FlowContainer.ALIGNMENT_CENTER
	joined.add_theme_constant_override("h_separation", 22)
	joined.add_theme_constant_override("v_separation", 10)
	for l in lines:
		if String(l).ends_with(" 합류"):
			joined.add_child(_join_card(String(l).trim_suffix(" 합류")))
		else:
			rows.append(_reward_row("得", String(l)))
	var title := "전리품"
	if joined.get_child_count() > 0:
		rows.push_front(joined)
		title = "새 장수"
	else:
		joined.free()
	if gold_gain > 0:
		rows.append(_reward_row("金", "금 +%d   (모두 %d)" % [gold_gain, Campaign.gold]))
	if not rows.is_empty():
		await _notice(title, rows)


func _join_card(nm: String) -> Control:
	var v := VBoxContainer.new()
	var t: Texture2D = Portraits.for_name(nm)
	if t:
		var r := TextureRect.new()
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.custom_minimum_size = Vector2(150, 214)
		v.add_child(r)
	else:
		var f := InkUI.face(nm, 110)
		f.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		f.size_flags_vertical = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND
		v.custom_minimum_size = Vector2(130, 0)
		v.add_child(f)
	var n := InkUI.label(nm, 24)
	n.add_theme_font_override("font", InkUI.serif(700))
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	return v


func _reward_row(mark: String, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var m := InkUI.label(mark, 22, Color(0.99, 0.95, 0.87))
	m.add_theme_stylebox_override("normal", InkUI.box(InkUI.RED if mark == "得" else Color(0.6, 0.44, 0.14), Color(0, 0, 0, 0), 0, 4, 8))
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(m)
	var l := InkUI.label(text, 21)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


## 종이 알림: 지도를 어둡게 하고 가운데에 줄들을 차례로 보인다. 누르거나 Space 로 닫는다 (자동 진행이면 잠시 뒤).
func _notice(title: String, rows: Array) -> void:
	Sfx.play("levelup" if title == "성장" else "reward")
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.theme = InkUI.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.055, 0.045, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", InkUI.paper(24))
	p.custom_minimum_size = Vector2(820, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var h := InkUI.label(title, 38)
	h.add_theme_font_override("font", InkUI.serif(800))
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	v.add_child(InkUI.rule())
	var sc := ScrollContainer.new()                # 장수가 많으면 굴린다
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	for r in rows:
		list.add_child(r)
	var tip := InkUI.label("클릭 · Space 계속", 15, InkUI.INK_SOFT)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(tip)
	o.modulate.a = 0.0
	_ui.add_child(o)
	await get_tree().process_frame
	await get_tree().process_frame
	sc.custom_minimum_size = Vector2(0, minf(list.get_combined_minimum_size().y, 600.0))
	create_tween().tween_property(o, "modulate:a", 1.0, 0.3)
	for i in rows.size():                          # 한 줄씩 나타난다
		rows[i].modulate.a = 0.0
		create_tween().tween_property(rows[i], "modulate:a", 1.0, 0.3).set_delay(0.2 + 0.1 * mini(i, 10))
	var was := _busy                              # 이야기 도중이면 끝난 뒤에도 이야기 중이다
	_busy = true
	_advance = false
	var t := 0.0
	while not _advance and not (_auto and t > 2.5):
		await get_tree().process_frame
		t += get_process_delta_time()
		if _args.has("wshot") and t >= 1.2 and not o.has_meta("shot"):
			o.set_meta("shot", true)
			_notice_n += 1
			_shoot("_notice%d" % _notice_n)
	_advance = false
	_busy = was
	var tw2 := create_tween()
	tw2.tween_property(o, "modulate:a", 0.0, 0.25)
	await tw2.finished
	o.queue_free()


## 마지막 장을 마쳤다: 이야기 제목과 함께한 장수들, 타이틀로 돌아가는 단추.
func _ending() -> void:
	Sfx.music("ending", 2.5)
	_plaque.visible = false
	_menu_btn.visible = false
	_view_btn.visible = false
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.theme = InkUI.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.055, 0.045, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(cc)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 26)
	cc.add_child(v)
	var light := Color(0.97, 0.93, 0.84)
	for e in [["完", 110, Color(0.86, 0.36, 0.25)], [String(Campaign.data.get("title", "")), 52, light], ["이야기는 여기서 끝난다", 24, Color(0.8, 0.74, 0.64)]]:
		var l := InkUI.label(String(e[0]), int(e[1]), e[2])
		l.add_theme_font_override("font", InkUI.serif(800))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var g := HFlowContainer.new()
	g.alignment = FlowContainer.ALIGNMENT_CENTER
	g.custom_minimum_size = Vector2(1100, 0)
	g.add_theme_constant_override("h_separation", 22)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	var ids: Array = Campaign.roster.keys()
	ids.sort_custom(func(a, b): return int(Campaign.roster[a].get("glv", 1)) > int(Campaign.roster[b].get("glv", 1)))
	for gid in ids.slice(0, 24):
		var c := VBoxContainer.new()
		var f := InkUI.face(InkUI.gen_name(String(gid)), 68)
		f.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(f)
		var n := InkUI.label("%s  Lv %d" % [InkUI.gen_name(String(gid)), int(Campaign.roster[gid].get("glv", 1))], 16, light)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(n)
		g.add_child(c)
	var b := BattleHud.button("타이틀로", func():
		Campaign.leave()
		InkWipe.go(get_tree(), "res://scenes/title.tscn"), 240)
	b.custom_minimum_size.y = 60
	b.add_theme_font_size_override("font_size", 24)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	InkUI.seal(b)
	v.add_child(b)
	o.modulate.a = 0.0
	_ui.add_child(o)
	create_tween().tween_property(o, "modulate:a", 1.0, 1.2)
