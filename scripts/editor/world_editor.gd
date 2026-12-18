extends Control
## 월드 에디터: 전국 지도의 지명·길·주 경계·세력 (data/world/*.json).
## 도구 — 선택·이동 / 지명 추가 / 길 잇기 / 주 경계. 휠 = 확대, 가운데·오른쪽 끌기 = 지도 이동.
## Ctrl+Z / Ctrl+Shift+Z(Ctrl+Y) 되돌리기·다시, Ctrl+S 저장, Delete 선택 삭제, Esc 선택 해제.
## 데이터·검사는 world_model.gd (tests/editor_world_test.gd).
## 실행 인자: --shot=<png> (1.5초 뒤 화면 저장 후 종료) --select=<지명 id> --province=<주 id> --tab=<n>

const HUB := "res://scenes/editor/editor_hub.tscn"
enum Tool { SELECT, ADD, CONNECT, PROVINCE }
const TOOL_NAMES := ["선택·이동", "지명 추가", "길 잇기", "주 경계"]
const TOOL_TIPS := ["지명을 눌러 고르고 끌어서 옮김 · 길을 눌러 고름",
	"빈 곳을 누르면 새 지명", "지명 두 곳을 차례로 누르면 길 (종류는 오른쪽에서)",
	"주 안을 눌러 고름 · 꼭짓점 끌기 · Shift+클릭 = 변에 꼭짓점 추가 · 오른쪽 클릭 = 꼭짓점 삭제 · ◆ 끌기 = 이름 위치"]
const LAYER_NAMES := {"coast": "해안·섬", "rivers": "강", "lakes": "호수", "ranges": "산맥", "terrain": "고원·사막",
	"provinces": "주 경계", "regions": "지역 이름", "routes": "길", "places": "지명", "labels": "지명 이름"}

var model := WorldModel.new()
var hist := EdCommon.History.new()
var canvas: WorldCanvas
var tool := Tool.SELECT
var route_kind := "road"
var sel_place := ""
var sel_route := -1
var sel_prov := -1
var sel_faction := ""
var _drag: Dictionary = {}
var _args: Dictionary = {}
var _confirm_cb: Callable

var _title: Label
var _status: Label
var _counts: Label
var _tool_btns: Array = []
var _kind_opt: OptionButton
var _search: LineEdit
var _search_list: ItemList
var _tabs: TabContainer
var _form: VBoxContainer
var _fac_list: ItemList
var _fac_form: VBoxContainer
var _check_list: ItemList
var _confirm: ConfirmationDialog
var _undo_btn: Button
var _redo_btn: Button


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	theme = EdStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().set_auto_accept_quit(false)
	var err := model.load_all()
	_build_ui()
	if err != "":
		EdCommon.flash(_status, err, true)
		return
	canvas.set_data(model.geo, model.places, model.routes, model.factions)
	_refresh_all()
	EdCommon.flash(_status, "불러옴: 지명 %d · 길 %d · 주 %d · 세력 %d" % [model.places.size(), model.routes.size(),
		model.provinces().size(), model.factions.size()])
	_apply_args.call_deferred()


func _apply_args() -> void:
	await get_tree().process_frame
	if _args.has("select"):
		_select_place(String(_args["select"]), true)
	if _args.has("province"):
		_set_tool(Tool.PROVINCE)
		var i := model.province_ids().find(String(_args["province"]))
		if i >= 0:
			_select_province(i)
			var lb: Array = model.provinces()[i].get("label", [110, 32])
			canvas.center_on(canvas.proj(float(lb[0]), float(lb[1])), 2.2)
	if _args.has("tab"):
		_tabs.current_tab = int(_args["tab"])
		if _tabs.current_tab == 1 and not model.factions.is_empty():
			_select_faction(String(model.factions.keys()[2 if model.factions.size() > 2 else 0]))
	if _args.has("search"):
		_search.text = String(_args["search"])
		_on_search(_search.text)
	if _args.has("shot"):
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(String(_args["shot"]))
		get_tree().quit()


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

	# --- top bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	root.add_child(top)
	top.add_child(EdStyle.button("← 편집기 모음", _on_back))
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	_title.custom_minimum_size = Vector2(190, 0)
	top.add_child(_title)
	var bg_grp := ButtonGroup.new()
	for i in TOOL_NAMES.size():
		var b := Button.new()
		b.text = TOOL_NAMES[i]
		b.toggle_mode = true
		b.button_group = bg_grp
		b.tooltip_text = TOOL_TIPS[i]
		b.button_pressed = i == 0
		b.pressed.connect(_set_tool.bind(i))
		top.add_child(b)
		_tool_btns.append(b)
	var kl := Label.new()
	kl.text = "  길 종류"
	top.add_child(kl)
	_kind_opt = EdStyle.option(WorldModel.ROUTE_KINDS, WorldModel.ROUTE_KINDS.map(func(k): return WorldModel.ROUTE_NAMES[k]),
		route_kind, func(k: String): route_kind = k)
	top.add_child(_kind_opt)
	var layers := MenuButton.new()
	layers.text = "레이어 ▾"
	layers.flat = false
	var pm := layers.get_popup()
	pm.hide_on_checkable_item_selection = false
	var keys := LAYER_NAMES.keys()
	for i in keys.size():
		pm.add_check_item(LAYER_NAMES[keys[i]], i)
		pm.set_item_checked(i, true)
	pm.id_pressed.connect(func(id: int):
		var k: String = keys[id]
		var on := not pm.is_item_checked(id)
		pm.set_item_checked(id, on)
		canvas.layers[k] = on
		canvas.queue_redraw())
	top.add_child(layers)
	top.add_child(EdStyle.button("전체 보기", func(): canvas.fit()))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_undo_btn = EdStyle.button("↶ 되돌리기", _undo, "Ctrl+Z")
	_redo_btn = EdStyle.button("↷ 다시", _redo, "Ctrl+Shift+Z")
	top.add_child(_undo_btn)
	top.add_child(_redo_btn)
	top.add_child(EdStyle.button("검사", _run_check))
	var save := EdStyle.button("저장 (Ctrl+S)", _save)
	save.add_theme_color_override("font_color", EdStyle.RED)
	top.add_child(save)

	# --- middle: canvas | right panel
	var mid := HSplitContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	canvas = WorldCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(600, 400)
	canvas.pressed.connect(_on_press)
	canvas.dragged.connect(_on_drag)
	canvas.released.connect(_on_release)
	mid.add_child(canvas)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(400, 0)
	right.add_theme_constant_override("separation", 4)
	mid.add_child(right)
	_search = LineEdit.new()
	_search.placeholder_text = "지명 찾기 (이름·한자·id)"
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search)
	right.add_child(_search)
	_search_list = ItemList.new()
	_search_list.custom_minimum_size = Vector2(0, 150)
	_search_list.item_selected.connect(func(i: int): _select_place(String(_search_list.get_item_metadata(i)), true))
	right.add_child(_search_list)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_tabs)
	var sc := ScrollContainer.new()
	sc.name = "선택"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(sc)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_theme_constant_override("separation", 6)
	sc.add_child(_form)

	var fv := VBoxContainer.new()
	fv.name = "세력"
	_tabs.add_child(fv)
	var fbar := HBoxContainer.new()
	fv.add_child(fbar)
	fbar.add_child(EdStyle.button("세력 추가", _add_faction))
	fbar.add_child(EdStyle.button("세력 삭제", _delete_faction))
	_fac_list = ItemList.new()
	_fac_list.custom_minimum_size = Vector2(0, 170)
	_fac_list.item_selected.connect(func(i: int): _select_faction(String(_fac_list.get_item_metadata(i))))
	fv.add_child(_fac_list)
	_fac_form = VBoxContainer.new()
	fv.add_child(_fac_form)

	var cv := VBoxContainer.new()
	cv.name = "검사"
	_tabs.add_child(cv)
	_check_list = ItemList.new()
	_check_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(_check_list)

	# --- status bar
	var bot := HBoxContainer.new()
	root.add_child(bot)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	bot.add_child(_status)
	_counts = Label.new()
	bot.add_child(_counts)

	_confirm = ConfirmationDialog.new()
	_confirm.ok_button_text = "예"
	_confirm.cancel_button_text = "아니오"
	_confirm.title = "확인"
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)


func _on_confirmed() -> void:
	if _confirm_cb.is_valid():
		_confirm_cb.call()


func _ask(text: String, cb: Callable) -> void:
	_confirm.dialog_text = text
	_confirm_cb = cb
	_confirm.popup_centered(Vector2i(460, 150))


func _set_tool(t: int) -> void:
	tool = t as Tool
	(_tool_btns[t] as Button).button_pressed = true
	canvas.pending = ""
	canvas.edit_vertices = tool == Tool.PROVINCE
	EdCommon.flash(_status, TOOL_TIPS[t])
	canvas.queue_redraw()


# ------------------------------------------------------------------ change plumbing

## Every edit goes through here: snapshot for undo, apply, refresh.
func _change(fn: Callable, rebuild_form := false) -> Variant:
	hist.push(model.snapshot())
	var r: Variant = fn.call()
	_after_change(rebuild_form)
	return r


## Edits that can fail: fn returns "" or an error; the undo step is kept only on success.
func _try_change(fn: Callable, rebuild_form := false) -> String:
	var snap := model.snapshot()
	var err := String(fn.call())
	if err != "":
		model.restore(snap)
		EdCommon.flash(_status, err, true)
		return err
	hist.push(snap)
	_after_change(rebuild_form)
	return ""


func _after_change(rebuild_form := true) -> void:
	canvas.set_data(model.geo, model.places, model.routes, model.factions)
	if sel_place != "" and model.place_index(sel_place) < 0:
		sel_place = ""
	if sel_route >= model.routes.size():
		sel_route = -1
	if sel_prov >= model.provinces().size():
		sel_prov = -1
	if sel_faction != "" and not model.factions.has(sel_faction):
		sel_faction = ""
	_sync_canvas_sel()
	_update_title()
	_on_search(_search.text)
	_fill_factions()
	if rebuild_form:
		_rebuild_form.call_deferred()
		_fill_fac_form.call_deferred()


func _refresh_all() -> void:
	_after_change(true)


func _update_title() -> void:
	var d := model.dirty_files()
	_title.text = "월드 에디터" + (" *" if not d.is_empty() else "")
	_title.tooltip_text = "바뀐 파일: " + ", ".join(d) if not d.is_empty() else "바뀐 것 없음"
	DisplayServer.window_set_title("월드 에디터%s" % (" * (" + ", ".join(d) + ")" if not d.is_empty() else ""))
	_counts.text = "지명 %d · 길 %d · 주 %d · 세력 %d" % [model.places.size(), model.routes.size(), model.provinces().size(), model.factions.size()]
	_undo_btn.disabled = not hist.can_undo()
	_redo_btn.disabled = not hist.can_redo()


func _sync_canvas_sel() -> void:
	canvas.sel_place = sel_place
	canvas.sel_route = sel_route
	canvas.sel_province = sel_prov
	canvas.queue_redraw()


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


func _save() -> void:
	var d := model.dirty_files()
	if d.is_empty():
		EdCommon.flash(_status, "바뀐 것이 없습니다")
		return
	var e := model.save()
	if e != "":
		_run_check()
		EdCommon.flash(_status, e, true)
		return
	_update_title()
	EdCommon.flash(_status, "저장함: %s (이전 판은 .bak)" % ", ".join(d.map(func(f): return f + ".json")))


func _run_check() -> void:
	var errs := model.validate()
	_check_list.clear()
	for e in errs:
		_check_list.add_item("✗ " + e)
	if errs.is_empty():
		_check_list.add_item("✓ 문제 없음")
	_tabs.set_tab_title(2, "검사 (%d)" % errs.size() if not errs.is_empty() else "검사")
	_tabs.current_tab = 2
	EdCommon.flash(_status, "검사: 오류 %d건" % errs.size(), not errs.is_empty())


func _on_back() -> void:
	if model.is_dirty():
		_ask("저장하지 않은 변경이 있습니다.\n버리고 편집기 모음으로 갈까요?", func(): get_tree().change_scene_to_file(HUB))
	else:
		get_tree().change_scene_to_file(HUB)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if model.is_dirty():
			_ask("저장하지 않은 변경이 있습니다.\n버리고 끝낼까요?", func(): get_tree().quit())
		else:
			get_tree().quit()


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
	elif k.keycode == KEY_DELETE:
		_delete_selected()
	elif k.keycode == KEY_ESCAPE:
		canvas.pending = ""
		_clear_sel()
	else:
		return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ selection

func _clear_sel() -> void:
	sel_place = ""
	sel_route = -1
	sel_prov = -1
	_sync_canvas_sel()
	_rebuild_form()


func _select_place(id: String, center := false) -> void:
	if model.place_index(id) < 0:
		return
	sel_place = id
	sel_route = -1
	sel_prov = -1
	_sync_canvas_sel()
	_rebuild_form()
	_tabs.current_tab = 0
	if center:
		canvas.center_on(canvas.place_pos(id), maxf(canvas.scale_px, 2.0))


func _select_route(i: int) -> void:
	sel_place = ""
	sel_route = i
	sel_prov = -1
	_sync_canvas_sel()
	_rebuild_form()
	_tabs.current_tab = 0


func _select_province(i: int) -> void:
	sel_place = ""
	sel_route = -1
	sel_prov = i
	_sync_canvas_sel()
	_rebuild_form()
	_tabs.current_tab = 0


func _delete_selected() -> void:
	if sel_place != "":
		var id := sel_place
		var n := model.routes_of(id).size()
		var refs := WorldModel.campaign_refs(id)
		var msg := "'%s' (%s) 을(를) 지울까요?\n이어진 길 %d개도 함께 지워집니다." % [model.place(id).get("name", ""), id, n]
		if refs > 0:
			msg += "\n주의: 캠페인 파일에서 %d번 가리키고 있습니다." % refs
		_ask(msg, func():
			var dropped: int = _change(func(): return model.delete_place(id), true)
			EdCommon.flash(_status, "지명 삭제: %s (길 %d개 함께)" % [id, dropped]))
	elif sel_route >= 0:
		var r: Dictionary = model.routes[sel_route]
		var i := sel_route
		_change(func(): model.delete_route(i), true)
		sel_route = -1
		_sync_canvas_sel()
		EdCommon.flash(_status, "길 삭제: %s — %s" % [r["a"], r["b"]])


# ------------------------------------------------------------------ canvas tools

func _on_press(button: int, mp: Vector2, shift: bool) -> void:
	var s := canvas.to_screen(mp)
	var ll := canvas.unproj(mp)
	if tool == Tool.PROVINCE:
		_province_press(button, s, ll, shift)
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	var hit := canvas.place_at(s)
	match tool:
		Tool.SELECT:
			if hit != "":
				_select_place(hit)
				_drag = {"what": "place", "id": hit, "pushed": false}
			else:
				var r := canvas.route_at(s)
				if r >= 0:
					_select_route(r)
				else:
					_clear_sel()
		Tool.ADD:
			if hit != "":
				_select_place(hit)
				return
			var p: Dictionary = _change(func(): return model.add_place(ll.x, ll.y))
			_select_place(String(p["id"]))
			EdCommon.flash(_status, "새 지명 %s (%.2f, %.2f) — 오른쪽에서 id·이름을 고치세요" % [p["id"], p["lon"], p["lat"]])
		Tool.CONNECT:
			if hit == "":
				canvas.pending = ""
				canvas.queue_redraw()
				return
			if canvas.pending == "":
				canvas.pending = hit
				canvas.queue_redraw()
				EdCommon.flash(_status, "길 시작: %s — 이을 곳을 누르세요 (Esc 취소)" % model.place(hit).get("name", hit))
				return
			var a := canvas.pending
			canvas.pending = ""
			if model.route_index(a, hit) >= 0:
				EdCommon.flash(_status, "이미 이어진 길입니다", true)
				_select_route(model.route_index(a, hit))
				return
			if a == hit:
				canvas.queue_redraw()
				return
			if _try_change(func(): return model.add_route(a, hit, route_kind)) != "":
				return
			_select_route(model.routes.size() - 1)
			EdCommon.flash(_status, "길 추가: %s — %s (%s)" % [a, hit, WorldModel.ROUTE_NAMES[route_kind]])


func _province_press(button: int, s: Vector2, ll: Vector2, shift: bool) -> void:
	if sel_prov >= 0:
		var vi := canvas.vertex_at(sel_prov, s)
		if button == MOUSE_BUTTON_RIGHT:
			if vi >= 0:
				var pi := sel_prov
				if _try_change(func(): return model.delete_vertex(pi, vi), true) == "":
					EdCommon.flash(_status, "꼭짓점 삭제")
			return
		if canvas.label_at(sel_prov, s):
			_drag = {"what": "label", "pushed": false}
			return
		if vi >= 0 and not shift:
			_drag = {"what": "vertex", "vi": vi, "pushed": false}
			return
		if shift:
			var ei := canvas.edge_at(sel_prov, s)
			if ei >= 0:
				var pi := sel_prov
				_change(func(): model.insert_vertex(pi, ei, ll.x, ll.y), true)
				_drag = {"what": "vertex", "vi": ei + 1, "pushed": true}
				EdCommon.flash(_status, "꼭짓점 추가")
				return
	if button != MOUSE_BUTTON_LEFT:
		return
	var pi := canvas.province_at(s)
	if pi >= 0:
		_select_province(pi)
	else:
		_clear_sel()


func _on_drag(mp: Vector2) -> void:
	if _drag.is_empty():
		return
	if not _drag["pushed"]:
		hist.push(model.snapshot())
		_drag["pushed"] = true
	var ll := canvas.unproj(mp)
	match String(_drag["what"]):
		"place":
			model.move_place(String(_drag["id"]), ll.x, ll.y)
			canvas.refresh()
			EdCommon.flash(_status, "%s → (%.2f, %.2f)" % [_drag["id"], WorldModel.r2(ll.x), WorldModel.r2(ll.y)])
		"vertex":
			model.move_vertex(sel_prov, int(_drag["vi"]), ll.x, ll.y)
			canvas.queue_redraw()
		"label":
			model.set_label(sel_prov, ll.x, ll.y)
			canvas.queue_redraw()


func _on_release(_mp: Vector2) -> void:
	if not _drag.is_empty() and _drag["pushed"]:
		_after_change(true)
	_drag = {}


func _on_search(t: String) -> void:
	_search_list.clear()
	canvas.highlight.clear()
	var q := t.strip_edges().to_lower()
	for p in model.places:
		var hay := ("%s %s %s" % [p.get("name", ""), p.get("hanja", ""), p["id"]]).to_lower()
		if q == "" or hay.contains(q):
			var i := _search_list.add_item("%s  %s  · %s" % [p.get("name", ""), p.get("hanja", ""),
				WorldModel.KIND_NAMES.get(String(p.get("kind", "")), "")])
			_search_list.set_item_metadata(i, String(p["id"]))
			_search_list.set_item_tooltip(i, String(p["id"]))
			_search_list.set_item_icon_modulate(i, WorldCanvas.KIND_COLORS.get(String(p.get("kind", "")), Color.BLACK))
			if q != "":
				canvas.highlight[String(p["id"])] = true
			if String(p["id"]) == sel_place:
				_search_list.select(i)
	canvas.queue_redraw()


# ------------------------------------------------------------------ selection form

func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 5)
	_form.add_child(g)
	return g


func _rebuild_form() -> void:
	for c in _form.get_children():
		c.queue_free()
	if sel_place != "":
		_place_form()
	elif sel_route >= 0:
		_route_form()
	elif sel_prov >= 0:
		_province_form()
	else:
		var l := Label.new()
		l.text = "지도에서 지명·길을 누르거나, '주 경계' 도구로 주를 고르세요.\n\n%s" % "\n".join(TOOL_TIPS.map(func(x): return "· " + x))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_form.add_child(l)


func _place_form() -> void:
	var id := sel_place
	var p := model.place(id)
	_form.add_child(EdStyle.header("지명 — %s" % p.get("name", "")))
	var g := _grid()
	EdCommon.row(g, "id", EdStyle.line(id, _commit_place_id.bind(id)), "영문 snake_case, 겹치면 안 됨")
	EdCommon.row(g, "이름", EdStyle.line(String(p.get("name", "")), func(t: String): _set_field(id, "name", t.strip_edges())))
	EdCommon.row(g, "한자", EdStyle.line(String(p.get("hanja", "")), func(t: String): _set_field(id, "hanja", t.strip_edges())))
	EdCommon.row(g, "종류", EdStyle.option(WorldModel.KINDS, WorldModel.KINDS.map(func(k): return "%s (%s)" % [WorldModel.KIND_NAMES[k], k]),
		String(p.get("kind", "")), func(k: String): _set_field(id, "kind", k)))
	var lon := _spin(float(p.get("lon", 110)), 60.0, 160.0)
	lon.value_changed.connect(func(v: float):
		_change(func(): model.move_place(id, v, float(model.place(id)["lat"]))))
	EdCommon.row(g, "경도", lon)
	var lat := _spin(float(p.get("lat", 32)), 0.0, 60.0)
	lat.value_changed.connect(func(v: float):
		_change(func(): model.move_place(id, float(model.place(id)["lon"]), v)))
	EdCommon.row(g, "위도", lat)
	var pids := model.province_ids()
	pids.append("foreign")
	var prov := EdStyle.option(pids, pids.map(func(x): return "%s (%s)" % [model.province_name(x), x]),
		String(p.get("province", "")), func(k: String): _set_field(id, "province", k))
	EdCommon.row(g, "주", prov)
	var guess := model.province_at(float(p["lon"]), float(p["lat"]))
	if guess != String(p.get("province", "")):
		var hint := Label.new()
		hint.text = "  위치상 주: %s" % model.province_name(guess)
		hint.add_theme_color_override("font_color", EdStyle.RED)
		_form.add_child(hint)
	var nl := Label.new()
	nl.text = "설명"
	_form.add_child(nl)
	_form.add_child(EdStyle.text_area(String(p.get("note", "")), func(t: String): _set_field(id, "note", t.strip_edges()), 70))

	# battle maps
	var bl := Label.new()
	bl.text = "전투맵"
	_form.add_child(bl)
	var maps: Array = p.get("battle_maps", [])
	for m in maps:
		var row := HBoxContainer.new()
		var ml := Label.new()
		ml.text = "· %s (%s)" % [model.map_names.get(String(m), "없는 맵!"), m]
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not model.map_names.has(String(m)):
			ml.add_theme_color_override("font_color", EdStyle.RED)
		row.add_child(ml)
		row.add_child(EdStyle.button("빼기", _remove_map.bind(id, String(m))))
		_form.add_child(row)
	var addrow := HBoxContainer.new()
	var mids: Array = model.map_names.keys()
	var pick := EdStyle.option(mids, mids.map(func(k): return "%s (%s)" % [model.map_names[k], k]), "", func(_k: String): pass)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addrow.add_child(pick)
	addrow.add_child(EdStyle.button("추가", _add_map.bind(id, pick)))
	_form.add_child(addrow)

	# routes
	var rl := Label.new()
	rl.text = "이어진 길"
	_form.add_child(rl)
	for ri in model.routes_of(id):
		var r: Dictionary = model.routes[ri]
		var other := String(r["b"]) if String(r["a"]) == id else String(r["a"])
		var b := EdStyle.button("→ %s  (%s)" % [model.place(other).get("name", other), WorldModel.ROUTE_NAMES.get(String(r["kind"]), r["kind"])],
			_select_route.bind(ri))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_form.add_child(b)
	var del := EdStyle.button("이 지명 삭제 (Delete)", _delete_selected)
	del.add_theme_color_override("font_color", EdStyle.RED)
	_form.add_child(del)


func _commit_place_id(t: String, id: String) -> void:
	var nid := t.strip_edges()
	var err := ""
	if not WorldModel.valid_id(nid):
		err = "id 는 영문 소문자로 시작, 소문자·숫자·_ 만 (snake_case)"
	elif nid != id and model.place_index(nid) >= 0:
		err = "이미 있는 id: " + nid
	if err != "":
		EdCommon.flash(_status, err, true)
		_rebuild_form.call_deferred()
		return
	var refs := WorldModel.campaign_refs(id)
	_change(func(): return model.rename_place(id, nid))
	sel_place = nid
	_sync_canvas_sel()
	_rebuild_form.call_deferred()
	EdCommon.flash(_status, "id 변경 %s → %s%s" % [id, nid, ("  (주의: 캠페인에서 옛 id 를 %d번 가리킴)" % refs) if refs > 0 else ""], refs > 0)


func _remove_map(id: String, m: String) -> void:
	_change(func(): _remove_map_raw(id, m), true)


func _remove_map_raw(id: String, m: String) -> void:
	var arr: Array = model.place(id).get("battle_maps", [])
	arr.erase(m)
	if arr.is_empty():
		model.place(id).erase("battle_maps")


func _add_map(id: String, pick: OptionButton) -> void:
	if pick.selected < 0:
		return
	var mid := String(pick.get_item_metadata(pick.selected))
	if (model.place(id).get("battle_maps", []) as Array).has(mid):
		EdCommon.flash(_status, "이미 있는 전투맵", true)
		return
	_change(func(): _add_map_raw(id, mid), true)


func _add_map_raw(id: String, mid: String) -> void:
	var pl := model.place(id)
	if not pl.has("battle_maps"):
		pl["battle_maps"] = []
	(pl["battle_maps"] as Array).append(mid)


func _flip_route(i: int) -> void:
	_change(func(): _flip_route_raw(i), true)


func _flip_route_raw(i: int) -> void:
	var rr: Dictionary = model.routes[i]
	var t: Variant = rr["a"]
	rr["a"] = rr["b"]
	rr["b"] = t
	if rr.has("via"):
		(rr["via"] as Array).reverse()


func _spin(v: float, lo: float, hi: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = v
	s.custom_arrow_step = 0.05
	return s


func _set_field(id: String, key: String, v: String) -> void:
	if key == "name" and v == "":
		EdCommon.flash(_status, "이름은 비울 수 없습니다", true)
		_rebuild_form.call_deferred()
		return
	_change(func(): model.place(id)[key] = v)
	_search_list.queue_redraw()
	EdCommon.flash(_status, "%s.%s 변경" % [id, key])


func _route_form() -> void:
	var i := sel_route
	var r: Dictionary = model.routes[i]
	_form.add_child(EdStyle.header("길"))
	for end in ["a", "b"]:
		var pid := String(r[end])
		var b := EdStyle.button("%s: %s (%s)" % [end.to_upper(), model.place(pid).get("name", "없는 지명!"), pid], _select_place.bind(pid, false))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_form.add_child(b)
	var g := _grid()
	EdCommon.row(g, "종류", EdStyle.option(WorldModel.ROUTE_KINDS, WorldModel.ROUTE_KINDS.map(func(k): return WorldModel.ROUTE_NAMES[k]),
		String(r.get("kind", "road")), func(k: String): _change(func(): model.routes[i]["kind"] = k)))
	var via: Array = r.get("via", [])
	var vl := Label.new()
	vl.text = "꺾임점 %d개" % via.size()
	EdCommon.row(g, "경유", vl)
	if not via.is_empty():
		_form.add_child(EdStyle.button("꺾임점 모두 지우기 (곧은 길)", func(): _change(func(): model.routes[i].erase("via"), true)))
	_form.add_child(EdStyle.button("A·B 뒤집기", _flip_route.bind(i)))
	var del := EdStyle.button("이 길 삭제 (Delete)", _delete_selected)
	del.add_theme_color_override("font_color", EdStyle.RED)
	_form.add_child(del)


func _province_form() -> void:
	var pi := sel_prov
	var p: Dictionary = model.provinces()[pi]
	_form.add_child(EdStyle.header("주 — %s" % p.get("name", "")))
	var g := _grid()
	var idl := Label.new()
	idl.text = String(p["id"])
	EdCommon.row(g, "id", idl, "지명이 가리키므로 여기서는 바꾸지 않음")
	EdCommon.row(g, "이름", EdStyle.line(String(p.get("name", "")), func(t: String):
		if t.strip_edges() == "":
			EdCommon.flash(_status, "이름은 비울 수 없습니다", true)
			_rebuild_form.call_deferred()
			return
		_change(func(): model.provinces()[pi]["name"] = t.strip_edges())))
	EdCommon.row(g, "한자", EdStyle.line(String(p.get("hanja", "")), func(t: String): _change(func(): model.provinces()[pi]["hanja"] = t.strip_edges())))
	var vl := Label.new()
	vl.text = "%d개" % (p["pts"] as Array).size()
	EdCommon.row(g, "꼭짓점", vl)
	var lb: Array = p.get("label", [0, 0])
	var ll := Label.new()
	ll.text = "%.2f, %.2f" % [float(lb[0]), float(lb[1])]
	EdCommon.row(g, "이름 위치", ll)
	var n := 0
	for pl in model.places:
		if String(pl.get("province", "")) == String(p["id"]):
			n += 1
	var nl := Label.new()
	nl.text = "%d곳" % n
	EdCommon.row(g, "속한 지명", nl)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = "'주 경계' 도구에서:\n· 흰 네모(꼭짓점) 끌기 = 옮기기\n· Shift+클릭(변 위) = 꼭짓점 넣기\n· 오른쪽 클릭(꼭짓점) = 지우기\n· ◆ 끌기 = 주 이름 위치"
	_form.add_child(help)
	if tool != Tool.PROVINCE:
		_form.add_child(EdStyle.button("주 경계 도구로", _set_tool.bind(Tool.PROVINCE)))


# ------------------------------------------------------------------ factions

func _fill_factions() -> void:
	_fac_list.clear()
	for k in model.factions:
		var f: Dictionary = model.factions[k]
		var img := Image.create(14, 14, false, Image.FORMAT_RGB8)
		img.fill(model.faction_color(k))
		var i := _fac_list.add_item("%s  %s  (%s)" % [f.get("name", ""), f.get("hanja", ""), k], ImageTexture.create_from_image(img))
		_fac_list.set_item_metadata(i, String(k))
		if String(k) == sel_faction:
			_fac_list.select(i)


func _select_faction(id: String) -> void:
	sel_faction = id
	_fill_factions()
	_fill_fac_form()


func _fill_fac_form() -> void:
	for c in _fac_form.get_children():
		c.queue_free()
	if sel_faction == "" or not model.factions.has(sel_faction):
		return
	var id := sel_faction
	var f: Dictionary = model.factions[id]
	var g := GridContainer.new()
	g.columns = 2
	_fac_form.add_child(g)
	EdCommon.row(g, "id", EdStyle.line(id, func(t: String):
		var nid := t.strip_edges()
		var err := ""
		if not WorldModel.valid_id(nid):
			err = "id 는 영문 소문자로 시작, 소문자·숫자·_ 만"
		elif nid != id and model.factions.has(nid):
			err = "이미 있는 세력 id: " + nid
		if err != "":
			EdCommon.flash(_status, err, true)
			_fill_fac_form.call_deferred()
			return
		var refs := WorldModel.campaign_refs(id)
		_change(func(): model.rename_faction(id, nid))
		sel_faction = nid
		_fill_factions()
		_fill_fac_form.call_deferred()
		EdCommon.flash(_status, "세력 id 변경 %s → %s%s" % [id, nid, ("  (주의: 캠페인에서 옛 id 를 %d번 가리킴)" % refs) if refs > 0 else ""], refs > 0)))
	for key in [["name", "이름"], ["hanja", "한자"], ["leader", "군주"]]:
		var k: String = key[0]
		EdCommon.row(g, key[1], EdStyle.line(String(f.get(k, "")), func(t: String):
			if k == "name" and t.strip_edges() == "":
				EdCommon.flash(_status, "이름은 비울 수 없습니다", true)
				_fill_fac_form.call_deferred()
				return
			_change(func(): model.factions[id][k] = t.strip_edges())))
	var cp := ColorPickerButton.new()
	cp.color = model.faction_color(id)
	cp.edit_alpha = false
	cp.custom_minimum_size = Vector2(0, 30)
	cp.popup_closed.connect(func():
		var c := cp.color
		var arr := [int(roundf(c.r * 255)), int(roundf(c.g * 255)), int(roundf(c.b * 255))]
		if model.faction_color(id) != Color8(arr[0], arr[1], arr[2]):
			_change(func(): model.factions[id]["color"] = arr)
			EdCommon.flash(_status, "%s 색 %s" % [id, arr]))
	EdCommon.row(g, "색", cp)


func _add_faction() -> void:
	var id: String = _change(func(): return model.add_faction())
	_select_faction(id)
	EdCommon.flash(_status, "세력 추가: %s — id·이름·색을 정하세요" % id)


func _delete_faction() -> void:
	if sel_faction == "":
		EdCommon.flash(_status, "지울 세력을 고르세요", true)
		return
	var id := sel_faction
	var refs := WorldModel.campaign_refs(id)
	_ask("세력 '%s' (%s) 을(를) 지울까요?%s" % [model.factions[id].get("name", ""), id,
		("\n주의: 캠페인 파일에서 %d번 가리키고 있습니다." % refs) if refs > 0 else ""], func():
		_change(func(): model.factions.erase(id))
		sel_faction = ""
		_fill_factions()
		_fill_fac_form()
		EdCommon.flash(_status, "세력 삭제: " + id))
