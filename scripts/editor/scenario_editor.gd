extends Control
## 시나리오 에디터: 캠페인(data/campaign/*.json)의 장(章)과 도입·승리·패배 단계.
## 왼쪽 = 장 목록·장 정보, 가운데 = 단계 목록, 오른쪽 = 단계 편집 + 미리보기 지도(카메라·행군·표식·판도).
## Ctrl+Z / Ctrl+Shift+Z(Ctrl+Y) 되돌리기·다시, Ctrl+S 저장. 데이터·검사는 scenario_model.gd (tests/editor_scenario_test.gd).
## 실행 인자: --campaign=<id> --chapter=<0부터> --part=intro|win|lose --step=<0부터> --shot=<png>

const HUB := "res://scenes/editor/editor_hub.tscn"
## Game viewport (16:9) — the 2D world view fits the whole map at zoom 1, so zoom z shows map/z.
const GAME_VIEW := Vector2(1600, 900)
const MARK_COLORS := {"battle": Color(0.7, 0.1, 0.05), "fire": Color(0.9, 0.35, 0.05), "flag": Color(0.2, 0.2, 0.2)}
const MARK_CHARS := {"battle": "戰", "fire": "火", "flag": "旗"}

var model := ScenarioModel.new()
var hist := EdCommon.History.new()
var ci := -1
var part := "intro"
var si := -1
var _args: Dictionary = {}
var _confirm_cb: Callable
var _pick_cb: Callable            # armed "pick a place on the preview map" target

var _title: Label
var _status: Label
var _camp_opt: OptionButton
var _camp_paths: Array = []
var _ch_list: ItemList
var _ch_form: VBoxContainer
var _part_bar: TabBar
var _step_list: ItemList
var _type_opt: OptionButton
var _step_form: VBoxContainer
var _canvas: WorldCanvas
var _preview_info: Label
var _confirm: ConfirmationDialog
var _undo_btn: Button
var _redo_btn: Button
var _place_items: Array = []      # [id, label] sorted by label, for pickers


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	theme = EdStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().set_auto_accept_quit(false)
	var err := model.load_refs()
	for id in model.place_ids:
		_place_items.append([id, "%s (%s)" % [model.place_name(id), id]])
	_place_items.sort_custom(func(a, b): return String(a[1]) < String(b[1]))
	_build_ui()
	if err != "":
		EdCommon.flash(_status, err, true)
		return
	_camp_paths = ScenarioModel.list_campaigns()
	if _camp_paths.is_empty():
		EdCommon.flash(_status, "data/campaign 에 캠페인 파일이 없습니다", true)
		return
	for p in _camp_paths:
		_camp_opt.add_item(String(p).get_file().get_basename())
	var want := "res://data/campaign/%s.json" % String(_args.get("campaign", "yeonui"))
	var idx := maxi(_camp_paths.find(want), 0)
	_camp_opt.select(idx)
	_open_campaign(String(_camp_paths[idx]))
	_apply_args.call_deferred()


func _apply_args() -> void:
	await get_tree().process_frame
	if _args.has("chapter"):
		_select_chapter(clampi(int(_args["chapter"]), 0, model.chapters().size() - 1))
	if _args.has("part"):
		_part_bar.current_tab = maxi(ScenarioModel.PARTS.find(String(_args["part"])), 0)
	if _args.has("step"):
		_select_step(int(_args["step"]))
	if _args.has("shot"):
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(String(_args["shot"]))
		get_tree().quit()


func _open_campaign(p: String) -> void:
	var e := model.load_campaign(p)
	if e != "":
		EdCommon.flash(_status, e, true)
		return
	hist.clear()
	ci = -1
	si = -1
	_refresh_chapters()
	_select_chapter(0 if not model.chapters().is_empty() else -1)
	_update_title()
	EdCommon.flash(_status, "불러옴: %s — %d장 · 지명 %d · 세력 %d · 전투맵 %d · 장수 %d" % [p.get_file(), model.chapters().size(),
		model.places.size(), model.factions.size(), model.maps.size(), model.generals.size()])


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 8
	root.offset_top = 6
	root.offset_right = -8
	root.offset_bottom = -4
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	root.add_child(top)
	top.add_child(EdStyle.button("← 편집기 모음", _on_back))
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	_title.custom_minimum_size = Vector2(220, 0)
	top.add_child(_title)
	var cl := Label.new()
	cl.text = "캠페인"
	top.add_child(cl)
	_camp_opt = OptionButton.new()
	_camp_opt.item_selected.connect(_on_campaign_picked)
	top.add_child(_camp_opt)
	top.add_child(EdStyle.button("정보…", _edit_info, "시나리오 제목과 시작 장수"))
	top.add_child(EdStyle.button("+ 새 시나리오", _new_campaign, "타이틀에 새 이야기로 나온다"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_undo_btn = EdStyle.button("↶ 되돌리기", _undo, "Ctrl+Z")
	_redo_btn = EdStyle.button("↷ 다시", _redo, "Ctrl+Shift+Z")
	top.add_child(_undo_btn)
	top.add_child(_redo_btn)
	top.add_child(EdStyle.button("검사", _run_check))
	top.add_child(EdStyle.button("▶ 월드맵에서 재생", _on_play, "이 장부터 게임 월드맵을 따로 띄움 (저장된 파일을 읽음)"))
	var save := EdStyle.button("저장 (Ctrl+S)", _save)
	save.add_theme_color_override("font_color", EdStyle.RED)
	top.add_child(save)

	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 8)
	root.add_child(mid)

	# --- left: chapters
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(330, 0)
	mid.add_child(left)
	left.add_child(EdStyle.header("장"))
	_ch_list = ItemList.new()
	_ch_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ch_list.item_selected.connect(_select_chapter)
	left.add_child(_ch_list)
	var cb := HBoxContainer.new()
	left.add_child(cb)
	cb.add_child(EdStyle.button("추가", _add_chapter, "선택한 장 뒤에 새 장"))
	cb.add_child(EdStyle.button("복제", _dup_chapter))
	cb.add_child(EdStyle.button("삭제", _del_chapter))
	cb.add_child(EdStyle.button("▲", _move_chapter.bind(-1), "위로"))
	cb.add_child(EdStyle.button("▼", _move_chapter.bind(1), "아래로"))
	_ch_form = VBoxContainer.new()
	left.add_child(_ch_form)

	# --- middle: steps
	var center := VBoxContainer.new()
	center.custom_minimum_size = Vector2(440, 0)
	mid.add_child(center)
	center.add_child(EdStyle.header("단계"))
	_part_bar = TabBar.new()
	for p in ScenarioModel.PARTS:
		_part_bar.add_tab(ScenarioModel.PART_NAMES[p])
	_part_bar.tab_changed.connect(_on_part_changed)
	center.add_child(_part_bar)
	_step_list = ItemList.new()
	_step_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_list.item_selected.connect(_select_step)
	center.add_child(_step_list)
	var sb := HBoxContainer.new()
	center.add_child(sb)
	_type_opt = EdStyle.option(ScenarioModel.STEP_TYPES, ScenarioModel.STEP_TYPES.map(func(t): return ScenarioModel.STEP_NAMES[t]),
		"narrate", func(_t: String): pass)
	sb.add_child(_type_opt)
	sb.add_child(EdStyle.button("추가", _add_step, "선택한 단계 뒤에 넣음"))
	sb.add_child(EdStyle.button("복제", _dup_step))
	sb.add_child(EdStyle.button("삭제", _del_step))
	sb.add_child(EdStyle.button("▲", _move_step.bind(-1)))
	sb.add_child(EdStyle.button("▼", _move_step.bind(1)))

	# --- right: step form + preview
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(right)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 300)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	_step_form = VBoxContainer.new()
	_step_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_form.add_theme_constant_override("separation", 5)
	sc.add_child(_step_form)
	var ph := HBoxContainer.new()
	right.add_child(ph)
	ph.add_child(EdStyle.header("미리보기"))
	_preview_info = Label.new()
	_preview_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_info.clip_text = true
	ph.add_child(_preview_info)
	ph.add_child(EdStyle.button("맞춤", func(): _update_preview(true), "선택한 단계에 맞춰 보기"))
	ph.add_child(EdStyle.button("전체", func(): _canvas.fit()))
	_canvas = WorldCanvas.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(300, 300)
	_canvas.layers["terrain"] = false
	_canvas.overlay = _draw_overlay
	_canvas.pressed.connect(_on_canvas_press)
	right.add_child(_canvas)
	_canvas.set_data(model.geo, model.places.values(), model.routes, model.factions)

	var bot := HBoxContainer.new()
	root.add_child(bot)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	bot.add_child(_status)

	_confirm = ConfirmationDialog.new()
	_confirm.cancel_button_text = "아니오"
	_confirm.title = "확인"
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)


func _on_confirmed() -> void:
	if _confirm_cb.is_valid():
		_confirm_cb.call()


func _ask(text: String, cb: Callable, ok := "예") -> void:
	_confirm.dialog_text = text
	_confirm.ok_button_text = ok
	_confirm_cb = cb
	_confirm.popup_centered(Vector2i(480, 160))


# ------------------------------------------------------------------ change plumbing

func _change(fn: Callable, rebuild_form := false) -> Variant:
	hist.push(model.snapshot())
	var r: Variant = fn.call()
	_after_change(rebuild_form)
	return r


func _after_change(rebuild_form := true) -> void:
	var n := model.chapters().size()
	ci = clampi(ci, 0, n - 1) if n > 0 else -1
	si = clampi(si, -1, _cur_steps().size() - 1)
	_refresh_chapters()
	_refresh_steps()
	_update_title()
	_update_preview()
	if rebuild_form:
		_build_ch_form.call_deferred()
		_build_step_form.call_deferred()


func _update_title() -> void:
	var d := model.is_dirty()
	_title.text = "시나리오 에디터" + (" *" if d else "")
	DisplayServer.window_set_title("시나리오 에디터 — %s%s" % [model.path.get_file(), " *" if d else ""])
	_undo_btn.disabled = not hist.can_undo()
	_redo_btn.disabled = not hist.can_redo()


func _undo() -> void:
	var s: Variant = hist.undo(model.snapshot())
	if s == null:
		EdCommon.flash(_status, "되돌릴 것이 없습니다")
		return
	model.restore(s)
	_after_change(true)
	EdCommon.flash(_status, "되돌림")


func _redo() -> void:
	var s: Variant = hist.redo(model.snapshot())
	if s == null:
		EdCommon.flash(_status, "다시 할 것이 없습니다")
		return
	model.restore(s)
	_after_change(true)
	EdCommon.flash(_status, "다시 함")


func _save() -> bool:
	get_viewport().gui_release_focus()          # commit the field being typed in
	if not model.is_dirty():
		EdCommon.flash(_status, "바뀐 것이 없습니다")
		return true
	var e := model.save()
	if e != "":
		EdCommon.flash(_status, e, true)
		return false
	_update_title()
	var w := model.warnings()
	EdCommon.flash(_status, "저장함: %s (이전 판은 .bak)%s" % [model.path.get_file(), ("  · 경고 %d: %s" % [w.size(), w[0]]) if not w.is_empty() else ""])
	return true


func _run_check() -> void:
	get_viewport().gui_release_focus()
	var errs := model.validate()
	var w := model.warnings()
	var lines: Array = []
	for e in errs:
		lines.append("✗ " + e)
	for x in w:
		lines.append("△ " + x)
	var dlg := AcceptDialog.new()
	dlg.title = "검사 — 오류 %d · 경고 %d" % [errs.size(), w.size()]
	dlg.dialog_text = "문제 없음" if lines.is_empty() else "\n".join(lines.slice(0, 30)) + ("\n…" if lines.size() > 30 else "")
	dlg.ok_button_text = "닫기"
	add_child(dlg)
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered(Vector2i(720, 200))
	EdCommon.flash(_status, "검사: 오류 %d · 경고 %d" % [errs.size(), w.size()], not errs.is_empty())


func _on_back() -> void:
	get_viewport().gui_release_focus()
	if model.is_dirty():
		_ask("저장하지 않은 변경이 있습니다.\n버리고 편집기 모음으로 갈까요?", _go_hub)
	else:
		_go_hub()


func _go_hub() -> void:
	get_tree().change_scene_to_file(HUB)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if model.is_dirty():
			_ask("저장하지 않은 변경이 있습니다.\n버리고 끝낼까요?", get_tree().quit)
		else:
			get_tree().quit()


func _on_campaign_picked(i: int) -> void:
	var p := String(_camp_paths[i])
	if p == model.path:
		return
	if model.is_dirty():
		_camp_opt.select(_camp_paths.find(model.path))
		_ask("저장하지 않은 변경이 있습니다.\n버리고 '%s' 를 열까요?" % p.get_file(), _switch_campaign.bind(i))
	else:
		_open_campaign(p)


func _switch_campaign(i: int) -> void:
	_camp_opt.select(i)
	_open_campaign(String(_camp_paths[i]))


func _on_play() -> void:
	if ci < 0:
		return
	get_viewport().gui_release_focus()
	if model.is_dirty():
		_ask("게임은 저장된 파일을 읽습니다.\n저장하고 %d장부터 재생할까요?" % (ci + 1), _save_and_launch, "저장 후 재생")
	else:
		_launch()


func _save_and_launch() -> void:
	if _save():
		_launch()


func _launch() -> void:
	var pid := ModStore.launch_game(["--chapter=%d" % ci, "--campaign=%s" % model.path.get_file().get_basename()])
	EdCommon.flash(_status, ("월드맵 실행: %d장 (pid %d)" % [ci + 1, pid]) if pid > 0 else "실행 실패", pid <= 0)


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.ctrl_pressed and e.keycode == KEY_S:
		_save()
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k := e as InputEventKey
	if k.ctrl_pressed and k.keycode == KEY_Z:
		if k.shift_pressed:
			_redo()
		else:
			_undo()
	elif k.ctrl_pressed and k.keycode == KEY_Y:
		_redo()
	elif k.keycode == KEY_ESCAPE:
		_pick_cb = Callable()
		EdCommon.flash(_status, "")
	else:
		return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ chapters

func _refresh_chapters() -> void:
	_ch_list.clear()
	var ch := model.chapters()
	for i in ch.size():
		var c: Dictionary = ch[i]
		var yr := ("%d년" % int(c["year"])) if c.has("year") else ""
		_ch_list.add_item("%d. %s  (%s)%s" % [i + 1, c.get("title", ""), yr, "  ⚔" if String(c.get("battle", "")) != "" else ""])
		_ch_list.set_item_tooltip(i, "%s · 전투맵 %s" % [c.get("id", ""), c.get("battle", "없음")])
	if ci >= 0 and ci < ch.size():
		_ch_list.select(ci)


func _select_chapter(i: int) -> void:
	ci = i
	if i >= 0:
		_ch_list.select(i)
	_build_ch_form()
	_refresh_steps()
	_select_step(0 if not _cur_steps().is_empty() else -1)


func _on_part_changed(t: int) -> void:
	part = ScenarioModel.PARTS[t]
	_refresh_steps()
	_select_step(0 if not _cur_steps().is_empty() else -1)


func _add_chapter() -> void:
	var at := ci + 1
	ci = _change(func(): return model.add_chapter(at), true)
	_select_chapter(ci)
	EdCommon.flash(_status, "새 장 추가")


func _dup_chapter() -> void:
	if ci < 0:
		return
	var i := ci
	ci = _change(func(): return model.duplicate_chapter(i), true)
	_select_chapter(ci)


func _del_chapter() -> void:
	if ci < 0:
		return
	var c: Dictionary = model.chapters()[ci]
	_ask("%d장 '%s' 을(를) 지울까요?" % [ci + 1, c.get("title", "")], _del_chapter_now.bind(ci))


func _del_chapter_now(i: int) -> void:
	_change(func(): model.delete_chapter(i), true)
	_select_chapter(mini(i, model.chapters().size() - 1))
	EdCommon.flash(_status, "장 삭제")


func _move_chapter(d: int) -> void:
	if ci < 0:
		return
	var i := ci
	ci = _change(func(): return model.move_chapter(i, d))
	_refresh_chapters()


func _set_ch(key: String, v: Variant) -> void:
	if ci < 0:
		return
	var i := ci
	_change(func(): _set_ch_raw(i, key, v))


func _set_ch_raw(i: int, key: String, v: Variant) -> void:
	var c: Dictionary = model.chapters()[i]
	if typeof(v) == TYPE_NIL or (v is String and v == ""):
		c.erase(key)
	else:
		c[key] = v


func _commit_ch_id(t: String) -> void:
	var v := t.strip_edges()
	var err := ""
	if v == "":
		err = "장 id 는 비울 수 없습니다"
	for j in model.chapters().size():
		if j != ci and String(model.chapters()[j].get("id", "")) == v:
			err = "이미 있는 장 id: " + v
	if err != "":
		EdCommon.flash(_status, err, true)
		_build_ch_form.call_deferred()
		return
	_set_ch("id", v)


func _commit_ch_title(t: String) -> void:
	if t.strip_edges() == "":
		EdCommon.flash(_status, "제목은 비울 수 없습니다", true)
		_build_ch_form.call_deferred()
		return
	_set_ch("title", t.strip_edges())


func _build_ch_form() -> void:
	for c in _ch_form.get_children():
		c.queue_free()
	if ci < 0:
		return
	var c: Dictionary = model.chapters()[ci]
	_ch_form.add_child(EdStyle.header("%d장 정보" % (ci + 1)))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("v_separation", 4)
	_ch_form.add_child(g)
	EdCommon.row(g, "id", EdStyle.line(String(c.get("id", "")), _commit_ch_id))
	EdCommon.row(g, "제목", EdStyle.line(String(c.get("title", "")), _commit_ch_title))
	EdCommon.row(g, "연도", _fspin(float(c.get("year", 184)), 100, 400, 1, func(v: float): _set_ch("year", int(v))))
	EdCommon.row(g, "계절", EdStyle.option(ScenarioModel.SEASONS, ScenarioModel.SEASONS.map(func(s): return ScenarioModel.SEASON_NAMES[s]),
		String(c.get("season", "")), func(s: String): _set_ch("season", s)))
	var mids: Array = [""]
	mids.append_array(model.maps.keys())
	var labels: Array = mids.map(func(k): return "(없음 — 전투 없이 다음 장)" if k == "" else "%s (%s)" % [model.maps[k], k])
	EdCommon.row(g, "전투맵", EdStyle.option(mids, labels, String(c.get("battle", "")), func(k: String): _set_ch("battle", k)))
	EdCommon.row(g, "출진 제목", EdStyle.line(String(c.get("battle_title", "")), func(t: String): _set_ch("battle_title", t.strip_edges()),
		"비우면 장 제목"), "'출진 — ○○' 버튼 글. 비우면 장 제목을 씀")
	var rw: Dictionary = c.get("rewards", {})
	_ch_form.add_child(EdStyle.button("이긴 뒤 보상… (합류 %d · 보물 %d · 금 %d)" % [(rw.get("join", []) as Array).size(),
		(rw.get("items", []) as Array).size(), int(rw.get("gold", 0))], _edit_rewards))


# ------------------------------------------------------------------ 보상·시나리오 정보·새 시나리오

var _panel: AcceptDialog
var _panel_box: VBoxContainer


## 작은 창 하나를 돌려 쓴다. fill(box) 이 내용을 채우고, 값이 바뀌면 다시 채운다.
func _open_panel(title: String, fill: Callable) -> void:
	if _panel == null:
		_panel = AcceptDialog.new()
		_panel.ok_button_text = "닫기"
		_panel.exclusive = false
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(520, 420)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_panel.add_child(sc)
		_panel_box = VBoxContainer.new()
		_panel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(_panel_box)
		add_child(_panel)
	_panel.title = title
	for c in _panel_box.get_children():
		c.queue_free()
	fill.call(_panel_box)
	if not _panel.visible:
		_panel.popup_centered()


func _edit_rewards() -> void:
	if ci < 0:
		return
	var i := ci
	_open_panel("%d장을 이긴 뒤 보상" % (i + 1), func(box: VBoxContainer):
		StoryForms.gift(self, box, model.chapters()[i].get("rewards", {}), func(d: Dictionary):
			_change(func(): _set_ch_raw(i, "rewards", d), true)
			_edit_rewards.call_deferred()))


func _edit_info() -> void:
	_open_panel("시나리오 정보", func(box: VBoxContainer):
		var g := GridContainer.new()
		g.columns = 2
		box.add_child(g)
		EdCommon.row(g, "제목", EdStyle.line(String(model.data.get("title", "")), func(t: String):
			_change(func(): model.data["title"] = t.strip_edges())))
		StoryForms.generals(self, box, "처음부터 함께하는 장수", model.data.get("roster_start", []), func(a: Array):
			_change(func(): model.data["roster_start"] = a)
			_edit_info.call_deferred()))


func _new_campaign() -> void:
	if model.is_dirty():
		EdCommon.flash(_status, "먼저 지금 시나리오를 저장하세요", true)
		return
	_open_panel("새 시나리오", func(box: VBoxContainer):
		var g := GridContainer.new()
		g.columns = 2
		box.add_child(g)
		var id := LineEdit.new()
		id.placeholder_text = "영문 소문자·숫자·밑줄"
		EdCommon.row(g, "파일 이름", id)
		var title := LineEdit.new()
		title.text = "새 이야기"
		EdCommon.row(g, "제목", title)
		var copy := CheckBox.new()
		copy.text = "지금 시나리오(%s)를 통째로 베낀다" % String(model.data.get("title", ""))
		box.add_child(copy)
		var msg := _label("")
		box.add_child(EdStyle.button("만들기", func():
			var e := make_campaign(id.text.strip_edges(), title.text.strip_edges(), copy.button_pressed)
			if e == "":
				_panel.hide()
			else:
				EdCommon.flash(msg, e, true)))
		box.add_child(msg))


func make_campaign(id: String, title: String, copy: bool) -> String:
	var e := EdAssets.check_name(id)
	var p := "res://data/campaign/%s.json" % id
	if e == "" and p in ScenarioModel.list_campaigns():
		e = "같은 이름의 시나리오가 있습니다"
	if e == "" and title == "":
		e = "제목을 쓰세요"
	if e == "":
		e = EdCommon.write_json(p, WorldModel.normalize(model.new_campaign(id, title, copy)))
	if e != "":
		return e
	_camp_paths = ScenarioModel.list_campaigns()
	_camp_opt.clear()
	for x in _camp_paths:
		_camp_opt.add_item(String(x).get_file().get_basename())
	_switch_campaign(_camp_paths.find(p))
	return ""


# ------------------------------------------------------------------ steps

func _cur_steps() -> Array:
	if ci < 0 or ci >= model.chapters().size():
		return []
	return model.chapters()[ci].get(part, [])


func _cur_step() -> Dictionary:
	var s := _cur_steps()
	return s[si] if si >= 0 and si < s.size() else {}


func _refresh_steps() -> void:
	_step_list.clear()
	if ci >= 0 and ci < model.chapters().size():
		var c: Dictionary = model.chapters()[ci]
		for p in ScenarioModel.PARTS.size():
			var key: String = ScenarioModel.PARTS[p]
			_part_bar.set_tab_title(p, "%s (%d)" % [ScenarioModel.PART_NAMES[key], (c.get(key, []) as Array).size()])
	var s := _cur_steps()
	for i in s.size():
		var st: Dictionary = s[i]
		var bad := model.validate_step(st)
		_step_list.add_item("%d  %s" % [i + 1, model.summary(st)])
		if not bad.is_empty():
			_step_list.set_item_custom_fg_color(i, EdStyle.RED)
			_step_list.set_item_tooltip(i, "\n".join(bad))
	if si >= 0 and si < s.size():
		_step_list.select(si)


func _select_step(i: int) -> void:
	si = clampi(i, -1, _cur_steps().size() - 1)
	if si >= 0:
		_step_list.select(si)
		_step_list.ensure_current_is_visible()
	else:
		_step_list.deselect_all()
	_pick_cb = Callable()
	_build_step_form()
	_update_preview(true)


func _add_step() -> void:
	if ci < 0:
		return
	var t := String(_type_opt.get_item_metadata(_type_opt.selected))
	var at := si + 1 if si >= 0 else _cur_steps().size()
	var c := ci
	var p := part
	si = _change(func(): return model.add_step(c, p, at, t), true)
	_select_step(si)
	EdCommon.flash(_status, "단계 추가: " + String(ScenarioModel.STEP_NAMES[t]))


func _dup_step() -> void:
	if si < 0:
		return
	var c := ci
	var p := part
	var i := si
	si = _change(func(): return model.duplicate_step(c, p, i), true)
	_select_step(si)


func _del_step() -> void:
	if si < 0:
		return
	var c := ci
	var p := part
	var i := si
	_change(func(): model.delete_step(c, p, i), true)
	_select_step(mini(i, _cur_steps().size() - 1))


func _move_step(d: int) -> void:
	if si < 0:
		return
	var c := ci
	var p := part
	var i := si
	si = _change(func(): return model.move_step(c, p, i, d))
	_refresh_steps()
	_update_preview()


## Set (or erase, v = null) a value inside the current step by a key path, as one undo step.
func _set_key(keys: Array, v: Variant, rebuild := false) -> void:
	if si < 0:
		return
	var c := ci
	var p := part
	var i := si
	_change(func(): _set_key_raw(model.steps(c, p)[i], keys, v), rebuild)


func set_key(keys: Array, v: Variant, rebuild := false) -> void:
	_set_key(keys, v, rebuild)


## 지금 단계의 여러 값을 한 번에 (null 은 지운다). 만화를 바꾸면 쪽 범위도 푼다.
func set_step(d: Dictionary) -> void:
	if si < 0:
		return
	var st: Dictionary = model.steps(ci, part)[si]
	_change(func():
		if d.has("comic"):
			st.erase("pages")
		for k in d:
			_set_key_raw(st, [k], d[k]), true)


static func _set_key_raw(d: Dictionary, keys: Array, v: Variant) -> void:
	var o: Dictionary = d
	for k in keys.slice(0, keys.size() - 1):
		o = o[k]
	var last: Variant = keys[keys.size() - 1]
	if typeof(v) == TYPE_NIL:
		o.erase(last)
	else:
		o[last] = v


# ------------------------------------------------------------------ step form

func _label(t: String, wrap := true) -> Label:
	var l := Label.new()
	l.text = t
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _fspin(v: float, lo: float, hi: float, step: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.value_changed.connect(cb)
	return s


## Place picker: option list + "◎" (pick on the preview map).
func _place_picker(current: String, on_pick: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	var ob := EdStyle.option(_place_items.map(func(x): return x[0]), _place_items.map(func(x): return x[1]), current, on_pick)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ob)
	h.add_child(EdStyle.button("◎", _arm_pick.bind(on_pick), "미리보기 지도에서 고르기"))
	return h


func _arm_pick(on_pick: Callable) -> void:
	_pick_cb = on_pick
	EdCommon.flash(_status, "미리보기 지도에서 지명을 누르세요 (Esc 취소)")


func _faction_picker(current: String, on_pick: Callable) -> OptionButton:
	var ids: Array = model.factions.keys()
	return EdStyle.option(ids, ids.map(func(k): return "%s (%s)" % [model.faction_name(k), k]), current, on_pick)


func _build_step_form() -> void:
	for c in _step_form.get_children():
		c.queue_free()
	var st := _cur_step()
	if st.is_empty():
		_step_form.add_child(_label("단계를 고르거나, 가운데 아래에서 종류를 골라 '추가' 하세요."))
		return
	var t := ScenarioModel.step_type(st)
	_step_form.add_child(EdStyle.header("%d장 %s %d — %s" % [ci + 1, ScenarioModel.PART_NAMES[part], si + 1, ScenarioModel.STEP_NAMES.get(t, "?")]))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("v_separation", 4)
	_step_form.add_child(g)
	match t:
		"narrate":
			_step_form.add_child(EdStyle.text_area(String(st["narrate"]), func(x: String): _set_key(["narrate"], x.strip_edges()), 80))
			EdCommon.row(g, "머무름(초)", _fspin(float(st.get("hold", 0.0)), 0, 30, 0.1, _set_opt_num.bind(["hold"])),
				"0 = 클릭할 때까지 (자동 진행 땐 글 길이만큼)")
		"say":
			_say_form(st)
		"focus":
			_focus_form(g, st)
		"march":
			_march_form(g, st)
		"control":
			_control_form(st)
		"mark":
			var m: Dictionary = st["mark"]
			EdCommon.row(g, "지명", _place_picker(String(m.get("place", "")), func(id: String): _set_key(["mark", "place"], id)))
			EdCommon.row(g, "모양", EdStyle.option(ScenarioModel.MARK_ICONS, ScenarioModel.MARK_ICONS.map(func(k): return ScenarioModel.MARK_NAMES[k]),
				String(m.get("icon", "battle")), func(k: String): _set_key(["mark", "icon"], k)))
		"year":
			EdCommon.row(g, "연도", _fspin(float(st["year"]), 100, 400, 1, func(v: float): _set_key(["year"], int(v))))
			EdCommon.row(g, "계절", EdStyle.option(ScenarioModel.SEASONS, ScenarioModel.SEASONS.map(func(s): return ScenarioModel.SEASON_NAMES[s]),
				String(st.get("season", "")), _set_season))
		"wait":
			EdCommon.row(g, "대기(초)", _fspin(float(st["wait"]), 0, 30, 0.1, func(v: float): _set_key(["wait"], v)))
		"comic":
			StoryForms.comic(self, _step_form, g, st)
		"scene":
			StoryForms.scene(self, _step_form, g, st)
		"theater":
			EdCommon.row(g, "전역도", EdStyle.option(ScenarioModel.theaters(), ScenarioModel.theaters().map(func(k): return String(model.maps.get(k, k))),
				String(st["theater"]), func(k: String): _set_key(["theater"], k)), "싸움터 둘레 지도에 양쪽 군대가 모이는 장면")
		"join":
			StoryForms.gift(self, _step_form, st, func(d: Dictionary): set_step(d), true)
		_:
			_step_form.add_child(_label(JSON.stringify(st)))
	var bad := model.validate_step(st)
	if not bad.is_empty():
		var l := _label("✗ " + "\n✗ ".join(bad))
		l.add_theme_color_override("font_color", EdStyle.RED)
		_step_form.add_child(l)


## Optional number: 0 removes the key (the game then uses its default).
func _set_opt_num(v: float, keys: Array) -> void:
	if v > 0.0:
		_set_key(keys, v)
	else:
		_set_key(keys, null)


func _set_season(s: String) -> void:
	if s != "":
		_set_key(["season"], s)
	else:
		_set_key(["season"], null)


func _say_form(st: Dictionary) -> void:
	var row := HBoxContainer.new()
	_step_form.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var face := TextureRect.new()
	face.custom_minimum_size = Vector2(110, 110)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture = Portraits.for_name(String(st.get("who", "")))
	row.add_child(face)
	var wg := GridContainer.new()
	wg.columns = 2
	col.add_child(wg)
	var who := EdStyle.line(String(st.get("who", "")), func(x: String): _set_key(["who"], x.strip_edges(), true), "장수 이름 (generals.json)")
	EdCommon.row(wg, "말하는 이", who)
	var sug := ItemList.new()
	sug.custom_minimum_size = Vector2(0, 58)
	sug.max_columns = 0
	sug.same_column_width = true
	sug.fixed_column_width = 76
	sug.tooltip_text = "명부(generals.json)에서 고르기 — 이름을 치면 걸러짐"
	col.add_child(sug)
	_fill_names(sug, String(st.get("who", "")))
	who.text_changed.connect(func(q: String): _fill_names(sug, q))
	sug.item_selected.connect(func(i: int): _set_key(["who"], sug.get_item_text(i), true))
	var known := model.generals.has(String(st.get("who", "")))
	var kt := ("명부에 있음 · " + ("초상 있음" if face.texture != null else "초상 없음")) if known else "△ 명부에 없는 이름 (초상 없음)"
	var kl := _label(kt, false)
	if not known:
		kl.add_theme_color_override("font_color", EdStyle.RED)
	col.add_child(kl)
	_step_form.add_child(_label("대사"))
	_step_form.add_child(EdStyle.text_area(String(st["say"]), func(x: String): _set_key(["say"], x.strip_edges()), 70))


func _fill_names(sug: ItemList, q: String) -> void:
	sug.clear()
	var qq := q.strip_edges()
	var n := 0
	for gname in model.generals:
		if qq == "" or String(gname).begins_with(qq) or String(gname).contains(qq):
			sug.add_item(String(gname))
			n += 1
			if n >= 40:
				break


func _focus_form(g: GridContainer, st: Dictionary) -> void:
	var f: Variant = st["focus"]
	var is_place := f is String
	EdCommon.row(g, "대상", EdStyle.option(["place", "coord"], ["지명", "좌표 (경도·위도)"], "place" if is_place else "coord", _focus_mode))
	if is_place:
		EdCommon.row(g, "지명", _place_picker(String(f), func(id: String): _set_key(["focus"], id)))
	else:
		EdCommon.row(g, "경도", _fspin(float(f[0]), 60, 160, 0.05, _set_focus_coord.bind(0)))
		EdCommon.row(g, "위도", _fspin(float(f[1]), 0, 60, 0.05, _set_focus_coord.bind(1)))
	EdCommon.row(g, "확대", _fspin(float(st.get("zoom", 2.5)), 0.5, 8, 0.1, func(v: float): _set_key(["zoom"], v)), "1 = 지도 전체, 3 = 1/3 너비")
	EdCommon.row(g, "이동 시간(초)", _fspin(float(st.get("dur", 0.0)), 0, 10, 0.1, _set_opt_num.bind(["dur"])), "0 = 기본(1.6초)")


func _focus_mode(k: String) -> void:
	var f: Variant = _cur_step()["focus"]
	if k == "place" and not f is String:
		_set_key(["focus"], String(model.place_ids[0]) if not model.place_ids.is_empty() else "", true)
	elif k == "coord" and f is String:
		var p: Dictionary = model.places.get(String(f), {"lon": 112.0, "lat": 33.0})
		_set_key(["focus"], [float(p["lon"]), float(p["lat"])], true)


func _set_focus_coord(v: float, axis: int) -> void:
	var f: Array = (_cur_step()["focus"] as Array).duplicate()
	f[axis] = WorldModel.r2(v)
	_set_key(["focus"], f)


func _march_form(g: GridContainer, st: Dictionary) -> void:
	var m: Dictionary = st["march"]
	EdCommon.row(g, "세력", _faction_picker(String(m.get("faction", "")), func(k: String): _set_key(["march", "faction"], k)))
	EdCommon.row(g, "부대 이름", EdStyle.line(String(m.get("label", "")), func(x: String): _set_key(["march", "label"], x.strip_edges()), "예: 조조군"))
	EdCommon.row(g, "시간(초)", _fspin(float(m.get("dur", 0.0)), 0, 20, 0.1, _set_opt_num.bind(["march", "dur"])), "0 = 길이에 맞춰 자동")
	var who: Variant = m.get("who", [])
	EdCommon.row(g, "이끄는 장수", EdStyle.line(", ".join(PackedStringArray(who if who is Array else [who])), func(x: String):
		var l := Array(x.split(",", false)).map(func(s): return String(s).strip_edges()).filter(func(s): return s != "")
		_set_key(["march", "who"], l if not l.is_empty() else null), "예: 조조, 하후돈"), "군기 옆에 얼굴이 나온다 (쉼표로 둘까지)")
	EdCommon.row(g, "병사", EdStyle.option(ScenarioModel.MARCH_TROOPS.keys(), ScenarioModel.MARCH_TROOPS.values(), String(m.get("troop", "spear")),
		func(k: String): _set_key(["march", "troop"], k)), "물길에서는 배로 바뀐다")
	EdCommon.row(g, "규모", EdStyle.option(["s", "m", "l"], ["작은 부대", "보통", "큰 군대"], String(m.get("size", "m")), func(k: String): _set_key(["march", "size"], k)))
	var carts := CheckBox.new()
	carts.text = "수레가 따른다"
	carts.button_pressed = bool(m.get("carts", false))
	carts.toggled.connect(func(on: bool): _set_key(["march", "carts"], true if on else null))
	EdCommon.row(g, "", carts)
	var stay := CheckBox.new()
	stay.text = "도착 뒤 군대 남김"
	stay.button_pressed = bool(m.get("stay", true))
	stay.toggled.connect(_set_stay)
	EdCommon.row(g, "", stay)
	_step_form.add_child(_label("경로 — 지명 사이는 길(routes)을 따라 최단 경로"))
	var path: Array = m.get("path", [])
	for i in path.size():
		var row := HBoxContainer.new()
		_step_form.add_child(row)
		row.add_child(_label("%d." % (i + 1), false))
		var pp := _place_picker(String(path[i]), _set_path_at.bind(i))
		pp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(pp)
		row.add_child(EdStyle.button("▲", _move_path.bind(i, -1), "앞으로"))
		row.add_child(EdStyle.button("✕", _del_path.bind(i), "빼기"))
	_step_form.add_child(EdStyle.button("+ 경유지 추가", _add_path))


func _set_stay(on: bool) -> void:
	if on:
		_set_key(["march", "stay"], null)
	else:
		_set_key(["march", "stay"], false)


func _path_copy() -> Array:
	return ((_cur_step()["march"] as Dictionary).get("path", []) as Array).duplicate()


func _set_path_at(id: String, i: int) -> void:
	var p := _path_copy()
	p[i] = id
	_set_key(["march", "path"], p, true)


func _move_path(i: int, d: int) -> void:
	var p := _path_copy()
	var j := i + d
	if j < 0 or j >= p.size():
		return
	var x: Variant = p[i]
	p[i] = p[j]
	p[j] = x
	_set_key(["march", "path"], p, true)


func _del_path(i: int) -> void:
	var p := _path_copy()
	p.remove_at(i)
	_set_key(["march", "path"], p, true)


func _add_path() -> void:
	var p := _path_copy()
	p.append(p[p.size() - 1] if not p.is_empty() else String(model.place_ids[0]))
	_set_key(["march", "path"], p, true)


func _control_form(st: Dictionary) -> void:
	_step_form.add_child(_label("판도 변경 (지명 → 세력)"))
	var c: Dictionary = st["control"]
	for k in c.keys():
		var row := HBoxContainer.new()
		_step_form.add_child(row)
		var pp := _place_picker(String(k), _control_rekey.bind(String(k)))
		pp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(pp)
		var fp := _faction_picker(String(c[k]), _control_set.bind(String(k)))
		fp.custom_minimum_size = Vector2(170, 0)
		row.add_child(fp)
		row.add_child(EdStyle.button("✕", _control_del.bind(String(k)), "빼기"))
	_step_form.add_child(EdStyle.button("+ 지명 추가", _control_add))


func _control_set(f: String, place: String) -> void:
	_set_key(["control", place], f)


func _control_del(place: String) -> void:
	_set_key(["control", place], null, true)


func _control_rekey(new_id: String, old_id: String) -> void:
	var c: Dictionary = _cur_step()["control"]
	if new_id != old_id and c.has(new_id):
		EdCommon.flash(_status, "이미 들어 있는 지명: " + model.place_name(new_id), true)
		_build_step_form.call_deferred()
		return
	var out := {}
	for k in c:
		out[new_id if k == old_id else k] = c[k]
	_set_key(["control"], out, true)


func _control_add() -> void:
	var c: Dictionary = (_cur_step()["control"] as Dictionary).duplicate()
	for id in model.place_ids:
		if not c.has(id):
			c[id] = model.factions.keys()[0]
			break
	_set_key(["control"], c, true)


# ------------------------------------------------------------------ preview

func _on_canvas_press(button: int, mp: Vector2, _shift: bool) -> void:
	if button != MOUSE_BUTTON_LEFT or not _pick_cb.is_valid():
		return
	var id := _canvas.place_at(_canvas.to_screen(mp), 10.0)
	if id == "":
		return
	var cb := _pick_cb
	_pick_cb = Callable()
	cb.call(id)
	_build_step_form.call_deferred()
	EdCommon.flash(_status, "고름: " + model.place_name(id))


## Steps of the selected chapter that have run by the selected step (win/lose run after the intro).
func _seq_so_far() -> Array:
	var seq: Array = []
	if ci < 0 or ci >= model.chapters().size():
		return seq
	var c: Dictionary = model.chapters()[ci]
	if part != "intro":
		seq.append_array(c.get("intro", []))
	seq.append_array((c.get(part, []) as Array).slice(0, si + 1))
	return seq


## Last camera (focus step) at or before the selected step, as [map pos, zoom], or [] if none.
func _camera_at() -> Array:
	var seq := _seq_so_far()
	for k in range(seq.size() - 1, -1, -1):
		var st: Dictionary = seq[k]
		if st.has("focus"):
			var f: Variant = st["focus"]
			var p := _canvas.place_pos(String(f)) if f is String else _canvas.proj(float(f[0]), float(f[1]))
			return [p, float(st.get("zoom", 2.5))]
	return []


func _view_rect(center: Vector2, zoom: float) -> Rect2:
	var ms := _canvas.map_size()
	var fit := minf(GAME_VIEW.x / ms.x, GAME_VIEW.y / ms.y)
	var vis := GAME_VIEW / (fit * maxf(zoom, 0.1))
	return Rect2(center - vis * 0.5, vis)


func _fit_rect(r: Rect2, lo := 0.3, hi := 4.0) -> void:
	_canvas.center_on(r.get_center(), clampf(minf(_canvas.size.x / maxf(r.size.x, 1.0), _canvas.size.y / maxf(r.size.y, 1.0)), lo, hi))


func _rect_of(ids: Array, pad: float) -> Rect2:
	var r := Rect2(_canvas.place_pos(String(ids[0])), Vector2.ZERO)
	for id in ids:
		r = r.expand(_canvas.place_pos(String(id)))
	return r.grow(pad)


func _update_preview(recenter := false) -> void:
	if ci < 0:
		_canvas.control_map = {}
		_preview_info.text = ""
		_canvas.queue_redraw()
		return
	_canvas.control_map = model.control_at(ci, part, si)
	var st := _cur_step()
	var t := ScenarioModel.step_type(st)
	var cam := _camera_at()
	if recenter and _canvas.size.x > 10:
		match t:
			"march":
				var chain := model.march_chain((st["march"] as Dictionary).get("path", []))
				if not chain.is_empty():
					_fit_rect(_rect_of(chain, 70))
			"mark":
				_canvas.center_on(_canvas.place_pos(String((st["mark"] as Dictionary).get("place", ""))), maxf(_canvas.scale_px, 1.6))
			"control":
				var keys: Array = (st["control"] as Dictionary).keys()
				if not keys.is_empty():
					_fit_rect(_rect_of(keys, 90), 0.3, 2.5)
			_:
				if not cam.is_empty():
					_fit_rect(_view_rect(cam[0], cam[1]).grow(40))
	var info := "판도 %d곳" % _canvas.control_map.size()
	match t:
		"march":
			var chain := model.march_chain((st["march"] as Dictionary).get("path", []))
			info += " · 행군 %d구간: %s" % [maxi(chain.size() - 1, 0), " → ".join(chain.map(func(x): return model.place_name(String(x))))]
		"control":
			info += " · 이 단계에서 %d곳 바뀜" % (st["control"] as Dictionary).size()
	if not cam.is_empty():
		info += " · 카메라 ×%.1f" % float(cam[1])
	_preview_info.text = "  " + info
	_preview_info.tooltip_text = info
	_canvas.queue_redraw()


func _draw_overlay(c: WorldCanvas) -> void:
	var st := _cur_step()
	var t := ScenarioModel.step_type(st)
	# camera frame (this focus step, or the one in effect)
	var cam := _camera_at()
	if not cam.is_empty():
		var vr := _view_rect(cam[0], cam[1])
		var a := c.to_screen(vr.position)
		var b := c.to_screen(vr.end)
		var col := Color(0.62, 0.2, 0.14, 0.95 if t == "focus" else 0.45)
		c.draw_rect(Rect2(a, b - a), col, false, 3.0 if t == "focus" else 1.5)
		var p := c.to_screen(cam[0])
		c.draw_line(p - Vector2(12, 0), p + Vector2(12, 0), col, 2.0)
		c.draw_line(p - Vector2(0, 12), p + Vector2(0, 12), col, 2.0)
		c.label(a + Vector2(8, 20), "카메라 ×%.1f" % float(cam[1]), 14, col, false)
	# marks so far in this chapter (the selected one strong)
	var seq := _seq_so_far()
	for k in seq.size():
		var s2: Dictionary = seq[k]
		if not s2.has("mark"):
			continue
		var m: Dictionary = s2["mark"]
		if not c.has_place(String(m.get("place", ""))):
			continue
		var cur: bool = k == seq.size() - 1 and t == "mark"
		var icon := String(m.get("icon", "battle"))
		var mc: Color = MARK_COLORS.get(icon, MARK_COLORS["battle"])
		mc.a = 1.0 if cur else 0.55
		var ps := c.to_screen(c.place_pos(String(m["place"]))) + Vector2(0, -20)
		c.draw_circle(ps, 14.0 if cur else 10.0, mc)
		c.label(ps, String(MARK_CHARS.get(icon, "戰")), 16 if cur else 12, Color(1, 0.97, 0.9), true)
	if t == "march":
		var m: Dictionary = st["march"]
		var chain := model.march_chain(m.get("path", []))
		var pts := PackedVector2Array()
		for k in chain.size() - 1:
			var seg := c.route_pts_screen(String(chain[k]), String(chain[k + 1]))
			if not pts.is_empty():
				seg.remove_at(0)
			pts.append_array(seg)
		var fc := c._fac_color(String(m.get("faction", "")))
		fc.a = 1.0
		c.draw_arrow_path(pts, Color(1, 1, 1, 0.85), 8.0)
		c.draw_arrow_path(pts, fc, 4.0)
		for id in m.get("path", []):
			if c.has_place(String(id)):
				c.draw_circle(c.to_screen(c.place_pos(String(id))), 8.0, fc, false, 2.5, true)
		if not pts.is_empty():
			c.label(pts[0] + Vector2(0, -18), "%s %s" % [model.faction_name(String(m.get("faction", ""))), m.get("label", "")], 15, fc.darkened(0.2), true)
	elif t == "control":
		for k in st["control"]:
			if c.has_place(String(k)):
				var ps := c.to_screen(c.place_pos(String(k)))
				var fc := c._fac_color(String(st["control"][k]))
				fc.a = 1.0
				c.draw_circle(ps, 15.0, fc, false, 3.0, true)
				c.label(ps + Vector2(0, 30), "→ " + model.faction_name(String(st["control"][k])), 13, fc.darkened(0.3), true)
