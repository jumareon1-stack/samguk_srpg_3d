extends Control
## 전투 맵 편집기: data/maps/*.json 을 직접 고친다.
## 왼쪽 = 도구·팔레트, 가운데 = 2D 캔버스(MapCanvas), 오른쪽 = 미니맵 + 선택/규칙/맵/검증 탭, 아래 = 상태 줄.
## 한 번 끌기 = 실행취소 한 단계 (Ctrl+Z / Ctrl+Shift+Z·Ctrl+Y, Ctrl+S 저장). 데이터·검증은 MapModel.
## 사용자 인자(-- 뒤): --map=<이름> --select=<유닛 id> --tab=<select|rules|map|check> --tool=<도구> --shot=<png>

const HUB := "res://scenes/editor/editor_hub.tscn"
const TOOLS := [
	["select", "선택·이동", "V", "누르기 = 고르기, 끌기 = 옮기기 (유닛·구조물·규칙 영역). 오른쪽 끌기 = 화면 이동. Del = 지우기, R = 회전"],
	["paint", "지형 붓", "B", "왼쪽 = 칠하기, 오른쪽 = 스포이트(칸의 지형·높이 집기). 1/3/5 = 붓 크기"],
	["rect", "사각 채우기", "F", "끌어서 사각형을 칠한다. 오른쪽 = 스포이트"],
	["height", "높이", "H", "왼쪽 = 올리기, 오른쪽 = 내리기 (같은 지형, 높이 ± 단위)"],
	["struct", "구조물", "S", "왼쪽 = 놓기(1칸 종류는 끌면 이어 놓기), 오른쪽 = 지우기, R = 놓을 방향 회전"],
	["unit", "유닛", "U", "왼쪽 = 빈 칸에 놓기 / 유닛 고르고 끌어 옮기기, 오른쪽 = 지우기"],
]
const YAWS := [["남쪽 보기 (0)", 0.0], ["동쪽 보기 (90°)", 1.5708], ["북쪽 보기 (180°)", 3.1416], ["서쪽 보기 (-90°)", -1.5708]]
const UNIT_GLBS := ["", "unit_caocao.glb", "unit_guanyu.glb", "unit_xiahoudun.glb", "unit_yellowturban.glb"]

var model: MapModel
var map_name := ""                 # 파일 이름 ("" = 아직 저장 안 한 새 맵)
var history := EdCommon.History.new()
var layers := {"terrain": true, "structures": true, "units": true, "rules": true, "grid": true}
var sel := {}                      # {type: unit|struct|rule, index, key}
var issues: Array = []
var tool := "select"
var brush := 1
var paint_type := "grass"
var paint_h := 0.0
var struct_kind := ""
var struct_rot := 0
var struct_edge := "S"
var unit_side := "enemy"
var unit_troop := ""

var _saved_text := ""
var _stroke_snap: Variant = null
var _stroke_changed := false
var _stroke_terrain := false
var _drag := {}
var _last_cell := Vector2i(-1, -1)
var _visited := {}
var _area_target := {}
var _confirm_action := Callable()
var _args := {}
var press_px := Vector2.ZERO        # 캔버스에서 누른 화면 위치 (규칙 영역 모서리 잡기)

# UI
var canvas: MapCanvas
var rules_panel: MapRulesPanel
var ai_panel: MapAIPanel
var _status: Label
var _hover_label: Label
var _map_pick: OptionButton
var _tool_btns := {}
var _tool_help: Label
var _terrain_box: VBoxContainer
var _terrain_list: ItemList
var _height_spin: SpinBox
var _brush_box: HBoxContainer
var _brush_opt: OptionButton
var _step_box: HBoxContainer
var _step_spin: SpinBox
var _struct_box: VBoxContainer
var _struct_search: LineEdit
var _struct_list: ItemList
var _struct_rot_opt: OptionButton
var _unit_box: VBoxContainer
var _unit_side_opt: OptionButton
var _unit_troop_opt: OptionButton
var _tabs: TabContainer
var _sel_info: Label
var _unit_form: GridContainer
var _struct_form: GridContainer
var _uf := {}                      # 유닛 폼 컨트롤
var _sf := {}                      # 구조물 폼 컨트롤
var _sel_buttons: HBoxContainer
var _map_form := {}
var _check_list: ItemList
var _check_label: Label
var _minimap: Control
var _confirm: ConfirmationDialog
var _undo_btn: Button
var _redo_btn: Button
var _layer_checks := {}


func _ready() -> void:
	MapModel.load_catalogs()
	theme = _editor_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	history.limit = 48
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	get_tree().set_auto_accept_quit(false)
	_build_ui()
	var first := String(_args.get("map", ""))
	var names := MapModel.list_maps()
	if first == "" or not first in names:
		first = "hulao_pass" if "hulao_pass" in names else (names[0] if not names.is_empty() else "")
	if first != "":
		_load_map(first)
	else:
		_new_map_now(20, 14, "grass")
	set_tool(String(_args.get("tool", "select")))
	if String(_args.get("select", "")).contains(":"):      # --select=win:0 = 규칙 조건
		var kv := String(_args["select"]).split(":")
		select({"type": "rule", "key": kv[0], "index": int(kv[1])})
	elif _args.has("select"):
		var i := model.unit_index(String(_args["select"]))
		if i >= 0:
			select({"type": "unit", "index": i})
	if _args.has("tab"):
		var t: int = ["select", "rules", "map", "check"].find(String(_args["tab"]))
		if t >= 0:
			_tabs.current_tab = t
	if _args.has("shot"):
		_take_shot(String(_args["shot"]))


func _take_shot(path: String) -> void:
	for i in 8:
		await get_tree().process_frame
	if _args.has("select") and sel.get("type") == "unit":
		var u: Dictionary = model.units()[int(sel["index"])]
		canvas.set_zoom(30.0, canvas.size * 0.5)
		canvas.center_on(MapModel.cell_of(u["tile"]))
		canvas.hover = MapModel.cell_of(u["tile"])
		on_hover(canvas.hover)
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()


# ================================================================== UI

static func _box(bg: Color, border := Color(0.45, 0.38, 0.3), bw := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


## EdCommon.theme() 위에 입력 칸·단추·목록을 종이 빛으로 (기본 어두운 칸에 먹 글씨가 안 보여서)
static func _editor_theme() -> Theme:
	var t := EdCommon.theme()
	t.default_font_size = 14
	var ink := EdCommon.INK
	var field := _box(Color(0.99, 0.97, 0.92))
	var focus := _box(Color(0.99, 0.97, 0.92), EdCommon.RED, 2)
	for cls in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", cls, field)
		t.set_stylebox("focus", cls, focus)
		t.set_stylebox("read_only", cls, _box(Color(0.9, 0.87, 0.8)))
		t.set_color("font_color", cls, ink)
		t.set_color("font_placeholder_color", cls, Color(ink, 0.45))
		t.set_color("caret_color", cls, ink)
		t.set_color("selection_color", cls, Color(0.85, 0.7, 0.4, 0.6))
		t.set_color("font_selected_color", cls, ink)
	t.set_color("font_readonly_color", "LineEdit", Color(ink, 0.6))
	var btn := _box(Color(0.86, 0.81, 0.7))
	var hov := _box(Color(0.91, 0.87, 0.77))
	var prs := _box(Color(0.72, 0.6, 0.42), EdCommon.RED, 2)
	var dis := _box(Color(0.86, 0.81, 0.7, 0.45), Color(0.45, 0.38, 0.3, 0.4))
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, btn)
		t.set_stylebox("hover", cls, hov)
		t.set_stylebox("pressed", cls, prs)
		t.set_stylebox("hover_pressed", cls, prs)
		t.set_stylebox("disabled", cls, dis)
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, cls, ink)
		t.set_color("font_disabled_color", cls, Color(ink, 0.35))
	t.set_color("font_color", "MenuButton", ink)
	for cls in ["CheckBox"]:
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, cls, ink)
		for sbn in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]:
			t.set_stylebox(sbn, cls, StyleBoxEmpty.new())
	t.set_stylebox("panel", "ItemList", field)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", _box(Color(0.85, 0.7, 0.4), Color(0, 0, 0, 0), 0))
	t.set_stylebox("selected_focus", "ItemList", _box(Color(0.85, 0.7, 0.4), EdCommon.RED, 1))
	t.set_stylebox("hovered", "ItemList", _box(Color(0.93, 0.88, 0.76), Color(0, 0, 0, 0), 0))
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	for c in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		t.set_color(c, "ItemList", ink)
	t.set_stylebox("panel", "PopupMenu", _box(Color(0.97, 0.94, 0.86)))
	t.set_stylebox("hover", "PopupMenu", _box(Color(0.85, 0.7, 0.4), Color(0, 0, 0, 0), 0))
	for c in ["font_color", "font_hover_color", "font_accelerator_color"]:
		t.set_color(c, "PopupMenu", ink)
	t.set_color("font_disabled_color", "PopupMenu", Color(ink, 0.4))
	t.set_stylebox("panel", "TabContainer", _box(Color(0.95, 0.92, 0.85)))
	t.set_stylebox("tab_selected", "TabContainer", _box(Color(0.95, 0.92, 0.85), EdCommon.RED, 1))
	t.set_stylebox("tab_unselected", "TabContainer", _box(Color(0.8, 0.75, 0.64)))
	t.set_stylebox("tab_hovered", "TabContainer", _box(Color(0.88, 0.83, 0.72)))
	for c in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		t.set_color(c, "TabContainer", ink)
	t.set_stylebox("panel", "AcceptDialog", _box(EdCommon.PAPER))
	t.set_stylebox("panel", "TooltipPanel", _box(Color(0.99, 0.97, 0.9)))
	t.set_color("font_color", "TooltipLabel", ink)
	return t


func _build_ui() -> void:
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 4)
	add_child(root)
	root.add_child(_build_top())
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	root.add_child(mid)
	mid.add_child(_build_left())
	canvas = MapCanvas.new()
	canvas.ed = self
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(canvas)
	mid.add_child(_build_right())
	var bar := HBoxContainer.new()
	root.add_child(bar)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(_status)
	_hover_label = Label.new()
	_hover_label.custom_minimum_size = Vector2(620, 0)
	_hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hover_label.clip_text = true
	_hover_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(_hover_label)
	_confirm = ConfirmationDialog.new()
	_confirm.ok_button_text = "예"
	_confirm.cancel_button_text = "아니오"
	_confirm.confirmed.connect(func():
		var f := _confirm_action
		_confirm_action = Callable()
		if f.is_valid():
			f.call())
	add_child(_confirm)


func _btn(parent: Control, text: String, fn: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(fn)
	parent.add_child(b)
	return b


func _build_top() -> Control:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	_btn(top, "← 편집기 모음", func(): ask_discard(func():
		get_tree().set_auto_accept_quit(true)
		get_tree().change_scene_to_file(HUB)))
	var l := Label.new()
	l.text = " 맵"
	top.add_child(l)
	_map_pick = OptionButton.new()
	_map_pick.custom_minimum_size = Vector2(220, 0)
	_map_pick.item_selected.connect(_on_map_picked)
	top.add_child(_map_pick)
	_btn(top, "새 맵", _new_map_dialog)
	_btn(top, "저장", save, "Ctrl+S")
	_btn(top, "다른 이름으로", _save_as_dialog)
	top.add_child(VSeparator.new())
	_undo_btn = _btn(top, "↶ 되돌리기", undo, "Ctrl+Z")
	_redo_btn = _btn(top, "↷ 다시", redo, "Ctrl+Shift+Z / Ctrl+Y")
	top.add_child(VSeparator.new())
	_btn(top, "검증", func():
		revalidate()
		_tabs.current_tab = 3)
	_btn(top, "전투 미리보기", _preview, "저장된 맵으로 전투 장면을 따로 띄운다")
	_btn(top, "전체 보기", func():
		canvas.fit()
		minimap_changed())
	top.add_child(VSeparator.new())
	var ll := Label.new()
	ll.text = "보기:"
	top.add_child(ll)
	for k in [["terrain", "지형"], ["structures", "구조물"], ["units", "유닛"], ["rules", "규칙"], ["grid", "격자"]]:
		var cb := CheckBox.new()
		cb.text = k[1]
		cb.button_pressed = true
		cb.toggled.connect(func(on: bool):
			layers[k[0]] = on
			canvas.queue_redraw())
		top.add_child(cb)
		_layer_checks[k[0]] = cb
	return top


func _section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", EdCommon.RED)
	parent.add_child(l)


func _build_left() -> Control:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(250, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	pc.add_child(v)
	_section(v, "도구")
	var g := GridContainer.new()
	g.columns = 2
	v.add_child(g)
	var group := ButtonGroup.new()
	for t in TOOLS:
		var b := Button.new()
		b.text = "%s (%s)" % [t[1], t[2]]
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): set_tool(t[0]))
		g.add_child(b)
		_tool_btns[t[0]] = b
	_tool_help = Label.new()
	_tool_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tool_help.custom_minimum_size = Vector2(240, 0)
	_tool_help.add_theme_font_size_override("font_size", 13)
	_tool_help.modulate = Color(1, 1, 1, 0.8)
	v.add_child(_tool_help)
	v.add_child(HSeparator.new())
	# 붓 크기 / 높이 단위
	_brush_box = HBoxContainer.new()
	var bl := Label.new()
	bl.text = "붓 크기"
	_brush_box.add_child(bl)
	_brush_opt = OptionButton.new()
	for n in [1, 3, 5]:
		_brush_opt.add_item("%d×%d" % [n, n])
	_brush_opt.item_selected.connect(func(i: int): brush = [1, 3, 5][i])
	_brush_box.add_child(_brush_opt)
	v.add_child(_brush_box)
	_step_box = HBoxContainer.new()
	var sl := Label.new()
	sl.text = "높이 단위"
	_step_box.add_child(sl)
	_step_spin = SpinBox.new()
	_step_spin.min_value = 0.05
	_step_spin.max_value = 1.0
	_step_spin.step = 0.05
	_step_spin.value = 0.1
	_step_box.add_child(_step_spin)
	v.add_child(_step_box)
	# 지형 팔레트
	_terrain_box = VBoxContainer.new()
	_terrain_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_terrain_box.size_flags_stretch_ratio = 4.0
	_section(_terrain_box, "지형 (위: 이 맵의 범례)")
	_terrain_list = ItemList.new()
	_terrain_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_terrain_list.custom_minimum_size = Vector2(0, 200)
	_terrain_list.item_selected.connect(_on_terrain_picked)
	_terrain_box.add_child(_terrain_list)
	var hh := HBoxContainer.new()
	var hl := Label.new()
	hl.text = "높이"
	hh.add_child(hl)
	_height_spin = SpinBox.new()
	_height_spin.min_value = -1.0
	_height_spin.max_value = 5.0
	_height_spin.step = 0.05
	_height_spin.value_changed.connect(func(x: float): paint_h = x)
	hh.add_child(_height_spin)
	_terrain_box.add_child(hh)
	v.add_child(_terrain_box)
	# 구조물 팔레트
	_struct_box = VBoxContainer.new()
	_struct_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_struct_box.size_flags_stretch_ratio = 4.0
	_section(_struct_box, "구조물")
	_struct_search = LineEdit.new()
	_struct_search.placeholder_text = "찾기 (이름·id)"
	_struct_search.clear_button_enabled = true
	_struct_search.text_changed.connect(func(_t: String): _fill_struct_list())
	_struct_box.add_child(_struct_search)
	_struct_list = ItemList.new()
	_struct_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_struct_list.custom_minimum_size = Vector2(0, 200)
	_struct_list.item_selected.connect(func(i: int):
		struct_kind = String(_struct_list.get_item_metadata(i))
		canvas.queue_redraw())
	_struct_box.add_child(_struct_list)
	var rh := HBoxContainer.new()
	var rl := Label.new()
	rl.text = "방향"
	rh.add_child(rl)
	_struct_rot_opt = OptionButton.new()
	for r in ["0° (가장자리: 북)", "90° (동)", "180° (남)", "270° (서)"]:
		_struct_rot_opt.add_item(r)
	_struct_rot_opt.item_selected.connect(func(i: int): _set_struct_rot(i))
	rh.add_child(_struct_rot_opt)
	_struct_box.add_child(rh)
	v.add_child(_struct_box)
	_fill_struct_list()
	# 유닛 팔레트
	_unit_box = VBoxContainer.new()
	_section(_unit_box, "새 유닛")
	_unit_side_opt = OptionButton.new()
	_unit_side_opt.add_item("아군 (player)")
	_unit_side_opt.add_item("적군 (enemy)")
	_unit_side_opt.select(1)
	_unit_side_opt.item_selected.connect(func(i: int): unit_side = MapModel.SIDES[i])
	_unit_box.add_child(_unit_side_opt)
	_unit_troop_opt = OptionButton.new()
	_fill_troops(_unit_troop_opt, "")
	_unit_troop_opt.item_selected.connect(func(i: int): unit_troop = String(_unit_troop_opt.get_item_metadata(i)))
	_unit_box.add_child(_unit_troop_opt)
	v.add_child(_unit_box)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	_section(v, "그림 읽기")
	var key := RichTextLabel.new()
	key.bbcode_enabled = true
	key.fit_content = true
	key.scroll_active = false
	key.add_theme_font_size_override("normal_font_size", 13)
	key.add_theme_color_override("default_color", EdCommon.INK)
	key.text = "\n".join(["[color=#2e61cc]●[/color] 아군  [color=#c72a1f]●[/color] 적군  [color=#f2bf1a]◎[/color] 두목  ○ 복병",
		"흰 선 = 유닛이 바라보는 쪽", "진한 칸 = 막는 구조물", "갈색 칸 = 통로 (성문·다리)", "굵은 선 = 가장자리 담·목책",
		"[color=#26a64d]■[/color] 승리 영역  [color=#d9331f]■[/color] 패배 영역", "✕ = 검증 문제 칸", "밝을수록 높은 칸, 어두울수록 낮은 칸"])
	v.add_child(key)
	return pc


func _fill_troops(o: OptionButton, cur: String) -> void:
	o.clear()
	o.add_item("(병종 없음)")
	o.set_item_metadata(0, "")
	for k in MapModel.troop_types:
		o.add_item("%s (%s)" % [MapModel.troop_types[k].get("name", k), k])
		o.set_item_metadata(o.item_count - 1, String(k))
	if cur != "" and not MapModel.troop_types.has(cur):
		o.add_item("? %s" % cur)
		o.set_item_metadata(o.item_count - 1, cur)
	for i in o.item_count:
		if String(o.get_item_metadata(i)) == cur:
			o.select(i)


static func _swatch(c: Color) -> ImageTexture:
	var img := Image.create(14, 14, false, Image.FORMAT_RGB8)
	img.fill(c)
	for i in 14:
		for e in [0, 13]:
			img.set_pixel(i, e, Color.BLACK)
			img.set_pixel(e, i, Color.BLACK)
	return ImageTexture.create_from_image(img)


func _fill_terrain_list() -> void:
	_terrain_list.clear()
	var lg := model.legend()
	var keys := lg.keys()
	for k in keys:
		var e: Variant = lg[k]
		if not (e is Array and e.size() >= 2):
			continue
		var t := String(e[0])
		var nm := String(MapModel.terrain_types.get(t, {}).get("name", t))
		var i := _terrain_list.add_item("[%s] %s  h%s" % [k, nm, _fmt_h(float(e[1]))], _swatch(MapCanvas.terrain_color(t, float(e[1]))))
		_terrain_list.set_item_metadata(i, {"t": t, "h": float(e[1])})
		_terrain_list.set_item_tooltip(i, "%s (%s) 높이 %s" % [nm, t, e[1]])
	var sep := _terrain_list.add_item("── 모든 지형 (높이는 아래 칸) ──")
	_terrain_list.set_item_selectable(sep, false)
	_terrain_list.set_item_disabled(sep, true)
	for t in MapModel.terrain_types:
		var tt: Dictionary = MapModel.terrain_types[t]
		var i := _terrain_list.add_item("%s  %s%s" % [tt.get("name", t), t, "" if tt.get("pass", true) else " ✕"], _swatch(MapCanvas.terrain_color(t, 0.0)))
		_terrain_list.set_item_metadata(i, {"t": String(t)})
		_terrain_list.set_item_tooltip(i, "%s — 이동 비용 %s, 방어 %s%s" % [tt.get("name", t), tt.get("cost", 1), tt.get("defense", 0), "" if tt.get("pass", true) else ", 통과 불가"])
	_mark_terrain_pick()


static func _fmt_h(h: float) -> String:
	return ("%.2f" % h).rstrip("0").rstrip(".") if h != 0.0 else "0"


func _mark_terrain_pick() -> void:
	for i in _terrain_list.item_count:
		var md: Variant = _terrain_list.get_item_metadata(i)
		if md is Dictionary and String(md["t"]) == paint_type and md.has("h") and absf(float(md["h"]) - paint_h) < 0.001:
			_terrain_list.select(i)
			_terrain_list.ensure_current_is_visible()
			return
	_terrain_list.deselect_all()


func _on_terrain_picked(i: int) -> void:
	var md: Variant = _terrain_list.get_item_metadata(i)
	if not md is Dictionary:
		return
	paint_type = String(md["t"])
	if md.has("h"):
		paint_h = float(md["h"])
		_height_spin.set_value_no_signal(paint_h)
	if not tool in ["paint", "rect"]:
		set_tool("paint")


func _fill_struct_list() -> void:
	_struct_list.clear()
	var q := _struct_search.text.strip_edges().to_lower()
	for k in MapModel.structure_kinds:
		var sk: Dictionary = MapModel.structure_kinds[k]
		var nm := String(sk.get("name", k))
		if q != "" and not nm.to_lower().contains(q) and not String(k).contains(q):
			continue
		var sz: Array = sk.get("size", [1, 1])
		var tags := PackedStringArray()
		if sz != [1, 1]:
			tags.append("%dx%d" % [int(sz[0]), int(sz[1])])
		if sk.get("blocks", false):
			tags.append("막음")
		if sk.get("passage", false) or sk.get("bridge", false):
			tags.append("통로")
		if sk.get("edge", false):
			tags.append("가장자리")
		var i := _struct_list.add_item("%s  %s" % [nm, " ".join(tags)])
		_struct_list.set_item_metadata(i, String(k))
		_struct_list.set_item_tooltip(i, "%s (%s)" % [nm, k])
		if String(k) == struct_kind:
			_struct_list.select(i)


func _set_struct_rot(i: int) -> void:
	struct_rot = i * 90
	struct_edge = MapModel.EDGES[i]
	_struct_rot_opt.select(i)
	canvas.queue_redraw()


func _build_right() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(390, 0)
	_minimap = Control.new()
	_minimap.custom_minimum_size = Vector2(0, 170)
	_minimap.clip_contents = true
	_minimap.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_minimap.draw.connect(_draw_minimap)
	_minimap.gui_input.connect(_minimap_input)
	_minimap.tooltip_text = "미니맵: 눌러서 그곳으로 이동"
	v.add_child(_minimap)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	# 선택
	var ss := ScrollContainer.new()
	ss.name = "선택"
	ss.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(ss)
	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ss.add_child(sv)
	_sel_info = Label.new()
	_sel_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(_sel_info)
	_unit_form = _build_unit_form()
	sv.add_child(_unit_form)
	_struct_form = _build_struct_form()
	sv.add_child(_struct_form)
	_sel_buttons = HBoxContainer.new()
	sv.add_child(_sel_buttons)
	_btn(_sel_buttons, "회전 (R)", rotate_selected)
	_btn(_sel_buttons, "삭제 (Del)", delete_selected)
	_btn(_sel_buttons, "화면 가운데로", func():
		var c := _sel_cell()
		if c.x >= 0:
			canvas.center_on(c)
			minimap_changed())
	# 규칙
	var rs := ScrollContainer.new()
	rs.name = "규칙"
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(rs)
	rules_panel = MapRulesPanel.new()
	rules_panel.ed = self
	rules_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rs.add_child(rules_panel)
	# 맵
	var ms := ScrollContainer.new()
	ms.name = "맵"
	ms.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(ms)
	ms.add_child(_build_map_form())
	# 검증
	var cv := VBoxContainer.new()
	cv.name = "검증"
	_tabs.add_child(cv)
	_check_label = Label.new()
	_check_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_check_label)
	_check_list = ItemList.new()
	_check_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_check_list.item_selected.connect(func(i: int):
		var c: Vector2i = _check_list.get_item_metadata(i)
		if c.x >= 0:
			canvas.center_on(c)
			canvas.hover = c
			on_hover(c)
			minimap_changed())
	cv.add_child(_check_list)
	# 적군 AI (rules.ai) — 검증 탭 번호(3)를 지키려고 맨 뒤에 둔다
	var ais := ScrollContainer.new()
	ais.name = "AI"
	ais.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(ais)
	ai_panel = MapAIPanel.new()
	ai_panel.ed = self
	ai_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ais.add_child(ai_panel)
	return v


func _build_unit_form() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	var id := LineEdit.new()
	MapRulesPanel._commit_on(id, func(t: String): _unit_commit("id", t))
	_uf["id"] = EdCommon.row(g, "id", id, "겹치면 안 된다. 바꾸면 규칙의 id도 함께 바뀐다")
	var nm := LineEdit.new()
	MapRulesPanel._commit_on(nm, func(t: String): _unit_commit("name", t))
	_uf["name"] = EdCommon.row(g, "이름", nm)
	var side := OptionButton.new()
	side.add_item("아군 (player)")
	side.add_item("적군 (enemy)")
	side.item_selected.connect(func(i: int): _unit_commit("side", MapModel.SIDES[i]))
	_uf["side"] = EdCommon.row(g, "진영", side)
	var tile := Label.new()
	_uf["tile"] = EdCommon.row(g, "칸", tile)
	var yaw := OptionButton.new()
	for y in YAWS:
		yaw.add_item(y[0])
	yaw.add_item("(기타 값)")
	yaw.item_selected.connect(func(i: int):
		if i < YAWS.size():
			_unit_commit("yaw", YAWS[i][1]))
	_uf["yaw"] = EdCommon.row(g, "방향", yaw)
	var troop := OptionButton.new()
	troop.item_selected.connect(func(i: int): _unit_commit("troop", String(troop.get_item_metadata(i))))
	_uf["troop"] = EdCommon.row(g, "병종", troop)
	var lv := OptionButton.new()
	for t in ["(지정 안 함 = 1)", "1", "2", "3"]:
		lv.add_item(t)
	lv.item_selected.connect(func(i: int): _unit_commit("level", i))
	_uf["level"] = EdCommon.row(g, "등급", lv)
	for k in [["hp", "체력 hp"], ["atk", "공격 atk"], ["move", "이동 move"], ["range", "사거리 range"]]:
		var le := LineEdit.new()
		le.placeholder_text = "(기본 1)" if k[0] == "range" else ""
		MapRulesPanel._commit_on(le, func(t: String): _unit_commit(k[0], t))
		_uf[k[0]] = EdCommon.row(g, k[1], le, "장수·병종 규칙(TroopRules)이 덮어쓸 수 있다" if k[0] != "range" else "비우면 1")
	var gen := LineEdit.new()
	gen.placeholder_text = "(없음)"
	MapRulesPanel._commit_on(gen, func(t: String): _unit_commit("general", t))
	_uf["general"] = EdCommon.row(g, "장수 general", gen, "data/generals.json 의 장수 id (비우면 없음)")
	var glb := OptionButton.new()
	glb.item_selected.connect(func(i: int): _unit_commit("glb", String(glb.get_item_metadata(i))))
	_uf["glb"] = EdCommon.row(g, "모형 glb", glb, "assets/units/ 아래. 비우면 병종 지휘관 모형")
	var flags := HBoxContainer.new()
	for k in [["boss", "두목"], ["hold", "제자리"], ["hidden", "복병(숨김)"]]:
		var cb := CheckBox.new()
		cb.text = k[1]
		cb.toggled.connect(func(on: bool): _unit_commit(k[0], on))
		flags.add_child(cb)
		_uf[k[0]] = cb
	EdCommon.row(g, "표시", flags, "두목 = boss, 제자리 = hold(움직이지 않음), 복병 = hidden(이벤트로 나타남)")
	# 적군 AI: 그룹, 역할, 호위 대상, 노릴 표적, 후퇴 HP (rules.ai.groups / 유닛 "ai")
	var ag := OptionButton.new()
	ag.item_selected.connect(func(i: int): _unit_commit("ai_group", i - 1))
	_uf["ai_group"] = EdCommon.row(g, "AI 그룹", ag, "AI 탭의 그룹. (자동) = 전투에서 근처 적끼리 묶인다")
	var ar := OptionButton.new()
	for r in MapModel.AI_ROLES:
		ar.add_item(MapAIPanel.ROLE_NAME.get(r, r))
	ar.item_selected.connect(func(i: int): _unit_commit("ai_role", MapModel.AI_ROLES[i]))
	_uf["ai_role"] = EdCommon.row(g, "AI 역할", ar, "호위 = 'of' 장수 곁에 붙음, 저격 = 거리 유지, 치료 = 뒤에서 아군 곁")
	var ast := OptionButton.new()
	ast.add_item("(기본)")
	for st in EnemyAI.STYLES:
		ast.add_item(EnemyAI.style_name(st))
	ast.item_selected.connect(func(i: int): _unit_commit("ai_style", "" if i == 0 else EnemyAI.STYLES[i - 1]))
	_uf["ai_style"] = EdCommon.row(g, "지휘 성향", ast, "(기본) = data/ai_personality.json 또는 능력·특성에서 추정. 신중·매복·기습·사수·맹진·화공")
	for k in [["ai_of", "호위 대상", "호위 역할이 붙을 장수 id"], ["ai_focus", "노릴 표적", "먼저 노릴 아군 id·병종·계열 (예: liubei, cavalry)"],
			["ai_retreat_hp", "후퇴 HP", "이 비율 아래면 물러난다 (예: 0.3, 비우면 장수 0.25·병사 0)"],
			["ai_risk", "위험 감수", "-1(몸을 사림) ~ 1(무모함), 비우면 성향 기본값"]]:
		var le2 := LineEdit.new()
		le2.placeholder_text = "(없음)"
		MapRulesPanel._commit_on(le2, func(t: String): _unit_commit(k[0], t))
		_uf[k[0]] = EdCommon.row(g, k[1], le2, k[2])
	var ex := Label.new()
	ex.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ex.custom_minimum_size = Vector2(200, 0)
	ex.modulate = Color(1, 1, 1, 0.7)
	_uf["extra"] = EdCommon.row(g, "그 밖의 키", ex)
	return g


func _build_struct_form() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	var kind := OptionButton.new()
	for k in MapModel.structure_kinds:
		kind.add_item("%s (%s)" % [MapModel.structure_kinds[k].get("name", k), k])
		kind.set_item_metadata(kind.item_count - 1, String(k))
	kind.item_selected.connect(func(i: int): _struct_commit("kind", String(kind.get_item_metadata(i))))
	_sf["kind"] = EdCommon.row(g, "종류", kind)
	var cell := Label.new()
	_sf["cell"] = EdCommon.row(g, "칸", cell)
	var rot := OptionButton.new()
	for r in ["0°", "90°", "180°", "270°"]:
		rot.add_item(r)
	rot.add_item("(기타 값)")
	rot.item_selected.connect(func(i: int):
		if i < 4:
			_struct_commit("rot", i * 90))
	_sf["rot"] = EdCommon.row(g, "회전 rot", rot)
	var edge := OptionButton.new()
	for e in ["북 N", "동 E", "남 S", "서 W"]:
		edge.add_item(e)
	edge.item_selected.connect(func(i: int): _struct_commit("edge", MapModel.EDGES[i]))
	_sf["edge"] = EdCommon.row(g, "가장자리 edge", edge)
	var label := LineEdit.new()
	label.placeholder_text = "(종류 이름)"
	MapRulesPanel._commit_on(label, func(t: String): _struct_commit("label", t))
	_sf["label"] = EdCommon.row(g, "이름 label", label, "성문 등 이름 바꾸기")
	var hp := LineEdit.new()
	MapRulesPanel._commit_on(hp, func(t: String): _struct_commit("hp", t))
	_sf["hp"] = EdCommon.row(g, "내구 hp", hp, "닫힌 성문 내구 (비우면 종류 기본)")
	var glyph := LineEdit.new()
	MapRulesPanel._commit_on(glyph, func(t: String): _struct_commit("glyph", t))
	_sf["glyph"] = EdCommon.row(g, "깃발 글자", glyph)
	var style := OptionButton.new()
	style.add_item("(맵 지역)")
	for s in MapModel.STYLES:
		style.add_item(s)
	style.item_selected.connect(func(i: int): _struct_commit("style", "" if i == 0 else MapModel.STYLES[i - 1]))
	_sf["style"] = EdCommon.row(g, "양식 style", style)
	var fl := OptionButton.new()
	for t in ["(종류 기본)", "탐 (true)", "안 탐 (false)"]:
		fl.add_item(t)
	fl.item_selected.connect(func(i: int): _struct_commit("flammable", i))
	_sf["flammable"] = EdCommon.row(g, "불 flammable", fl)
	var ex := OptionButton.new()
	for e in ["북 N", "동 E", "남 S", "서 W"]:
		ex.add_item(e)
	ex.item_selected.connect(func(i: int): _struct_commit("exit", MapModel.EDGES[i]))
	_sf["exit"] = EdCommon.row(g, "나가는 쪽 exit", ex)
	var other := Label.new()
	other.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	other.custom_minimum_size = Vector2(200, 0)
	other.modulate = Color(1, 1, 1, 0.7)
	_sf["extra"] = EdCommon.row(g, "그 밖의 키", other)
	return g


func _build_map_form() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := GridContainer.new()
	g.columns = 2
	v.add_child(g)
	var nm := LineEdit.new()
	MapRulesPanel._commit_on(nm, func(t: String): edit(func(): model.data["name"] = t))
	_map_form["name"] = EdCommon.row(g, "전투 이름", nm)
	var bd := OptionButton.new()
	bd.item_selected.connect(func(i: int): edit(func(): model.data["backdrop"] = String(bd.get_item_metadata(i))))
	_map_form["backdrop"] = EdCommon.row(g, "배경 backdrop", bd)
	var rg := OptionButton.new()
	rg.add_item("(강북 기본)")
	for s in MapModel.STYLES:
		rg.add_item(s)
	rg.item_selected.connect(func(i: int): edit(func():
		if i == 0:
			model.data.erase("region")
		else:
			model.data["region"] = MapModel.STYLES[i - 1]))
	_map_form["region"] = EdCommon.row(g, "지역 양식 region", rg)
	var size := Label.new()
	_map_form["size"] = EdCommon.row(g, "크기", size)
	var file := Label.new()
	file.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	file.custom_minimum_size = Vector2(200, 0)
	_map_form["file"] = EdCommon.row(g, "파일", file)
	var cam := HBoxContainer.new()
	var caml := Label.new()
	caml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cam.add_child(caml)
	_map_form["camera"] = caml
	_btn(cam, "화면 가운데로 정하기", func():
		var c := canvas.cell_at(canvas.size * 0.5)
		if model.in_bounds(c):
			edit(func():
				if not model.data.get("camera") is Dictionary:
					model.data["camera"] = {}
				model.data["camera"]["focus"] = [c.x, c.y])
			_refresh_map_form(), "전투 시작 때 카메라가 볼 칸을 지금 캔버스 가운데 칸으로")
	EdCommon.row(g, "시작 시점", cam)
	var dl := Label.new()
	dl.text = "설명 (_doc)"
	v.add_child(dl)
	var doc := TextEdit.new()
	doc.custom_minimum_size = Vector2(0, 160)
	doc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	doc.focus_exited.connect(func():
		if doc.text != String(model.data.get("_doc", "")):
			edit(func(): model.data["_doc"] = doc.text))
	_map_form["doc"] = doc
	v.add_child(doc)
	var lg := HBoxContainer.new()
	var lgl := Label.new()
	lgl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lg.add_child(lgl)
	_map_form["legend"] = lgl
	_btn(lg, "안 쓰는 범례 정리", func():
		var un := model.unused_legend()
		edit(func():
			for k in un:
				model.legend().erase(k))
		_fill_terrain_list()
		flash("안 쓰는 범례 %d개 지움" % un.size()))
	v.add_child(lg)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.modulate = Color(1, 1, 1, 0.75)
	info.text = "맵 크기 바꾸기는 아직 없다 — 새 맵을 만들거나 생성기(tools/gen_*.py)를 쓴다."
	v.add_child(info)
	return v


# ================================================================== map files

func _refresh_map_pick() -> void:
	_map_pick.clear()
	var names := MapModel.list_maps()
	for n in names:
		_map_pick.add_item(n)
	if map_name == "":
		_map_pick.add_item("(새 맵 — 저장 안 됨)")
		_map_pick.select(_map_pick.item_count - 1)
	else:
		_map_pick.select(names.find(map_name))


func _on_map_picked(i: int) -> void:
	var n := _map_pick.get_item_text(i)
	if n == map_name or n.begins_with("("):
		return
	_refresh_map_pick()          # 고르기를 되돌려 두고, 확인 뒤 연다
	ask_discard(func(): _load_map(n))


func _load_map(n: String) -> void:
	var m := MapModel.new()
	var err := m.load_file(MapModel.map_path(n))
	if err != "":
		flash(err, true)
		return
	map_name = n
	_set_model(m)
	var gen := MapModel.generator_for(n)
	if gen != "":
		flash("%s 열림 — 생성기 %s 로 만든 맵: 생성기를 다시 돌리면 여기서 고친 것이 덮어써진다%s" % [n, gen, " (이미 편집됨 _edited)" if m.data.get("_edited", false) else ""], false, true)
	else:
		flash("%s 열림" % n)


func _set_model(m: MapModel) -> void:
	model = m
	m.rules()
	m.structures()
	m.units()
	_saved_text = m.to_text()
	history.clear()
	sel = {}
	_drag = {}
	_refresh_map_pick()
	_fill_terrain_list()
	canvas.rebuild_terrain()
	await get_tree().process_frame
	canvas.fit()
	_refresh_all()


func _refresh_all() -> void:
	revalidate()
	rules_panel.rebuild()
	ai_panel.rebuild()
	_refresh_map_form()
	_refresh_inspector()
	_update_title()
	canvas.queue_redraw()
	minimap_changed()


func is_dirty() -> bool:
	return model != null and (map_name == "" or model.to_text() != _saved_text)


func _update_title() -> void:
	var t := "전투 맵 편집기 — %s%s" % [map_name if map_name != "" else "(새 맵)", " *" if is_dirty() else ""]
	get_window().title = t
	_undo_btn.disabled = not history.can_undo()
	_redo_btn.disabled = not history.can_redo()


## 저장 안 한 변경이 있으면 묻고 fn
func ask_discard(fn: Callable) -> void:
	if not is_dirty() or (map_name == "" and not history.can_undo()):
		fn.call()
		return
	_ask("저장하지 않은 변경이 있다. 버리고 계속할까?", fn)


func _ask(text: String, fn: Callable) -> void:
	_confirm.dialog_text = text
	_confirm_action = fn
	_confirm.popup_centered(Vector2i(460, 140))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		ask_discard(func(): get_tree().quit())


func save() -> void:
	if map_name == "":
		_save_as_dialog()
		return
	_save_to(map_name)


func _save_to(n: String, skip_check := false) -> void:
	issues = model.validate()
	_fill_check()
	var errs := MapModel.error_count(issues)
	if errs > 0 and not skip_check:
		_tabs.current_tab = 3
		_ask("검증 오류 %d개가 있다 (검증 탭). 그래도 저장할까?" % errs, func(): _save_to(n, true))
		return
	var gen := MapModel.generator_for(n)
	var err := model.save_file(MapModel.map_path(n), gen != "")
	if err != "":
		flash("저장 실패: " + err, true)
		return
	map_name = n
	_saved_text = model.to_text()
	_refresh_map_pick()
	_refresh_map_form()
	_update_title()
	if gen != "":
		flash("저장: data/maps/%s.json — 주의: 생성기 %s 를 다시 돌리면 이 편집이 덮어써진다 (_edited 표시 남김)" % [n, gen], false, true)
	else:
		flash("저장: data/maps/%s.json (이전 판은 .bak)" % n)


func _save_as_dialog() -> void:
	var d := ConfirmationDialog.new()
	d.title = "다른 이름으로 저장"
	var v := VBoxContainer.new()
	var l := Label.new()
	l.text = "data/maps/ 에 저장할 파일 이름 (영문 소문자·숫자·밑줄)"
	v.add_child(l)
	var le := LineEdit.new()
	le.text = map_name if map_name != "" else "new_map"
	v.add_child(le)
	var err := Label.new()
	err.modulate = Color(0.8, 0.1, 0.1)
	v.add_child(err)
	d.add_child(v)
	d.get_ok_button().text = "저장"
	d.cancel_button_text = "취소"
	var check := func(t: String):
		var e := MapModel.check_file_name(t)
		if e == "" and t != map_name and FileAccess.file_exists(MapModel.map_path(t)):
			e = "이미 있는 맵 — 저장하면 덮어쓴다"
		err.text = e
		d.get_ok_button().disabled = MapModel.check_file_name(t) != ""
	le.text_changed.connect(check)
	check.call(le.text)
	d.confirmed.connect(func():
		var n := le.text.strip_edges()
		if MapModel.check_file_name(n) != "":
			return
		if n != map_name and FileAccess.file_exists(MapModel.map_path(n)):
			_ask("%s.json 을 덮어쓸까?" % n, func(): _save_to(n))
		else:
			_save_to(n))
	d.visibility_changed.connect(func():
		if not d.visible:
			d.queue_free())
	add_child(d)
	d.popup_centered(Vector2i(440, 150))
	le.grab_focus()
	le.select_all()


func _new_map_dialog() -> void:
	ask_discard(func():
		var d := ConfirmationDialog.new()
		d.title = "새 맵"
		var g := GridContainer.new()
		g.columns = 2
		var cs := SpinBox.new()
		cs.min_value = 4
		cs.max_value = 256
		cs.value = 24
		EdCommon.row(g, "가로 칸 cols", cs)
		var rs := SpinBox.new()
		rs.min_value = 4
		rs.max_value = 256
		rs.value = 18
		EdCommon.row(g, "세로 칸 rows", rs)
		var to := OptionButton.new()
		for t in MapModel.terrain_types:
			to.add_item("%s (%s)" % [MapModel.terrain_types[t].get("name", t), t])
			to.set_item_metadata(to.item_count - 1, String(t))
		EdCommon.row(g, "바탕 지형", to)
		d.add_child(g)
		d.get_ok_button().text = "만들기"
		d.cancel_button_text = "취소"
		d.confirmed.connect(func(): _new_map_now(int(cs.value), int(rs.value), String(to.get_item_metadata(to.selected))))
		d.visibility_changed.connect(func():
			if not d.visible:
				d.queue_free())
		add_child(d)
		d.popup_centered(Vector2i(360, 180)))


func _new_map_now(c: int, r: int, terrain: String) -> void:
	map_name = ""
	paint_type = terrain
	paint_h = 0.0
	_set_model(MapModel.create(c, r, terrain))
	flash("새 맵 %d×%d — '다른 이름으로'로 저장" % [c, r])


func _preview() -> void:
	if map_name == "" or is_dirty():
		_ask("전투 미리보기는 저장된 파일로 띄운다. 저장하고 띄울까?", func():
			save()
			if map_name != "" and not is_dirty():
				_launch())
		return
	_launch()


func _launch() -> void:
	var pid := ModStore.launch_game(["--map=" + map_name])
	flash("전투 미리보기 실행 (%s, pid %d)" % [map_name, pid] if pid > 0 else "전투 미리보기 실행 실패", pid <= 0)


# ================================================================== edits / undo

## 한 번의 변경 (폼 입력 등): 바뀌었으면 실행취소 단계 하나
func edit(fn: Callable) -> void:
	var snap: Dictionary = model.data.duplicate(true)
	fn.call()
	if model.data != snap:
		history.push(snap)
		_after_change(false)


func _after_change(terrain: bool) -> void:
	if terrain:
		canvas.rebuild_terrain()
		_fill_terrain_list()
	revalidate()
	_refresh_inspector()
	_refresh_map_form()
	_update_title()
	canvas.queue_redraw()
	minimap_changed()


func rules_changed() -> void:
	rules_panel.call_deferred("rebuild")
	ai_panel.call_deferred("rebuild")


func ai_changed() -> void:
	ai_panel.call_deferred("rebuild")
	canvas.queue_redraw()


## 캔버스에서 AI 그룹 gi의 표적(target)·경유지(waypoint)·발동 영역(trigger)을 끌어 그린다
func start_ai_area(gi: int, key: String) -> void:
	_area_target = {"ai": true, "gi": gi, "key": key}
	tool = "area"
	set_tool("area")
	for b in _tool_btns.values():
		b.button_pressed = false
	flash("캔버스에서 끌어서 AI 그룹 %d의 %s 영역을 정한다" % [gi + 1, {"target": "표적", "waypoint": "경유지", "trigger": "발동"}.get(key, key)])


func undo() -> void:
	if canvas.is_dragging() or not history.can_undo():
		return
	model.data = history.undo(model.data)
	_after_undo("되돌림")


func redo() -> void:
	if canvas.is_dragging() or not history.can_redo():
		return
	model.data = history.redo(model.data)
	_after_undo("다시 함")


func _after_undo(msg: String) -> void:
	_fix_selection()
	canvas.rebuild_terrain()
	_fill_terrain_list()
	_refresh_all()
	flash(msg)


func _fix_selection() -> void:
	var t := String(sel.get("type", ""))
	var i := int(sel.get("index", -1))
	if t == "unit" and i >= model.units().size() or t == "struct" and i >= model.structures().size():
		sel = {}
	elif t == "rule" and i >= (model.rules().get(sel["key"], []) as Array).size():
		sel = {}


func _stroke_begin() -> void:
	_stroke_snap = model.data.duplicate(true)
	_stroke_changed = false
	_stroke_terrain = false


func _mark(terrain := false) -> void:
	_stroke_changed = true
	if terrain:
		_stroke_terrain = true
		canvas.rebuild_terrain()
	canvas.queue_redraw()


func _stroke_end() -> void:
	if _stroke_snap != null and _stroke_changed and model.data != _stroke_snap:
		history.push(_stroke_snap)
		_after_change(_stroke_terrain)
		if _stroke_terrain:
			_mark_terrain_pick()
	_stroke_snap = null


func revalidate() -> void:
	issues = model.validate()
	_fill_check()
	canvas.queue_redraw()


func _fill_check() -> void:
	_check_list.clear()
	var errs := MapModel.error_count(issues)
	_check_label.text = "오류 %d · 경고 %d%s" % [errs, issues.size() - errs, "  — 문제 없음" if issues.is_empty() else "  (누르면 그 칸으로)"]
	for it in issues:
		var c: Vector2i = it["cell"]
		var i := _check_list.add_item("%s %s%s" % ["✕" if it["err"] else "!", it["msg"], "  @(%d,%d)" % [c.x, c.y] if c.x >= 0 else ""])
		_check_list.set_item_metadata(i, c)
		_check_list.set_item_custom_fg_color(i, Color(0.7, 0.1, 0.05) if it["err"] else Color(0.6, 0.4, 0.0))
	_tabs.set_tab_title(3, "검증 (%d)" % errs if errs > 0 else "검증")


func flash(text: String, err := false, warn := false) -> void:
	EdCommon.flash(_status, text, err)
	_status.modulate = Color.WHITE
	_status.add_theme_color_override("font_color", Color(0.75, 0.12, 0.08) if err else (Color(0.72, 0.36, 0.0) if warn else EdCommon.INK))


# ================================================================== tools

func set_tool(t: String) -> void:
	if not _tool_btns.has(t) and t != "area":
		return
	if t != "area":
		_area_target = {}
	tool = t
	if _tool_btns.has(t):
		_tool_btns[t].button_pressed = true
	_terrain_box.visible = t in ["paint", "rect"]
	_brush_box.visible = t in ["paint", "height"]
	_step_box.visible = t == "height"
	_struct_box.visible = t == "struct"
	_unit_box.visible = t == "unit"
	for x in TOOLS:
		if x[0] == t:
			_tool_help.text = x[3]
	if t == "area":
		_tool_help.text = "규칙 영역: 캔버스에서 끌어서 사각형을 정한다 (Esc = 취소)"
	if t == "height" and not model.has_heights():
		flash("이 맵은 높이가 모두 0 — 높이 도구로 언덕을 올릴 수 있다")
	canvas.queue_redraw()


func start_area(key: String, index: int) -> void:
	_area_target = {"key": key, "index": index}
	select({"type": "rule", "key": key, "index": index})
	tool = "area"
	set_tool("area")
	for b in _tool_btns.values():
		b.button_pressed = false
	flash("캔버스에서 끌어서 %s 조건 %d의 영역을 정한다" % ["승리" if key == "win" else "패배", index + 1])


func tool_press(c: Vector2i, alt: bool, _shift: bool) -> void:
	_stroke_begin()
	_drag = {}
	_last_cell = c
	match tool:
		"select":
			_select_press(c)
		"paint":
			if alt:
				_eyedrop(c)
			elif model.paint(c, paint_type, paint_h, brush):
				_mark(true)
		"rect":
			if alt:
				_eyedrop(c)
			else:
				_drag = {"mode": "rect", "a": c}
				canvas.drag_rect = Rect2i(c, Vector2i.ONE)
		"height":
			_visited = {}
			_drag = {"mode": "height", "alt": alt}
			_height_at(c, alt)
		"struct":
			if alt:
				_drag = {"mode": "struct_del"}
				_struct_delete_at(c)
			else:
				_drag = {"mode": "struct_place"}
				_struct_place(c, true)
		"unit":
			var ui := model.unit_at(c)
			if alt:
				if ui >= 0:
					model.delete_unit(ui)
					sel = {}
					_mark()
					_refresh_inspector()
			elif ui >= 0:
				select({"type": "unit", "index": ui})
				_drag = {"mode": "unit", "i": ui}
			elif model.in_bounds(c):
				var ni := model.add_unit(c, unit_side, unit_troop)
				if ni >= 0:
					_mark()
					select({"type": "unit", "index": ni})
					_drag = {"mode": "unit", "i": ni}
		"area":
			if model.in_bounds(c):
				_drag = {"mode": "area", "a": c}
				canvas.drag_rect = Rect2i(c, Vector2i.ONE)


func tool_drag(c: Vector2i) -> void:
	var mode := String(_drag.get("mode", ""))
	match tool:
		"paint":
			if _drag.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
				var changed := false
				for p in _line(_last_cell, c):
					changed = model.paint(p, paint_type, paint_h, brush) or changed
				if changed:
					_mark(true)
			_last_cell = c
			return
	match mode:
		"rect", "area":
			var a: Vector2i = _drag["a"]
			var cc := c.clamp(Vector2i.ZERO, Vector2i(model.cols() - 1, model.rows() - 1))
			canvas.drag_rect = Rect2i(a.min(cc), (a - cc).abs() + Vector2i.ONE)
		"height":
			for p in _line(_last_cell, c):
				_height_at(p, bool(_drag["alt"]))
		"struct_place":
			_struct_place(c, false)
		"struct_del":
			_struct_delete_at(c)
		"unit":
			if model.in_bounds(c) and model.move_unit(int(_drag["i"]), c):
				_mark()
				_refresh_inspector()
		"struct":
			var s: Dictionary = model.structures()[int(_drag["i"])]
			var fp := model.footprint(s)
			var p: Vector2i = c - _drag["grab"]
			p = p.clamp(Vector2i.ZERO, Vector2i(model.cols(), model.rows()) - fp)
			if model.move_structure(int(_drag["i"]), p):
				_mark()
				_refresh_inspector()
		"rule_move":
			var cond: Dictionary = model.rules()[_drag["key"]][_drag["index"]]
			var r: Rect2i = MapModel.rect_of(cond["rect"])
			var p: Vector2i = c - _drag["grab"]
			p = p.clamp(Vector2i.ZERO, Vector2i(model.cols(), model.rows()) - r.size)
			var nr := MapModel.rect_to_array(Rect2i(p, r.size))
			if nr != cond["rect"]:
				cond["rect"] = nr
				_mark()
		"rule_resize":
			var cond: Dictionary = model.rules()[_drag["key"]][_drag["index"]]
			var fixed: Vector2i = _drag["fixed"]
			var cc := c.clamp(Vector2i.ZERO, Vector2i(model.cols() - 1, model.rows() - 1))
			var nr := MapModel.rect_to_array(Rect2i(fixed.min(cc), (fixed - cc).abs() + Vector2i.ONE))
			if nr != cond["rect"]:
				cond["rect"] = nr
				_mark()
	_last_cell = c


func tool_release(_c: Vector2i) -> void:
	var mode := String(_drag.get("mode", ""))
	if mode == "rect":
		var r := canvas.drag_rect
		if model.fill_rect(r.position, r.end - Vector2i.ONE, paint_type, paint_h):
			_mark(true)
	elif mode == "area" and _area_target.has("ai"):
		var r := canvas.drag_rect
		var gi := int(_area_target["gi"])
		var key := String(_area_target["key"])
		if gi < model.ai_groups().size():
			var g: Dictionary = model.ai_groups()[gi]
			var v: Array = MapModel.rect_to_array(r) if r.size != Vector2i.ONE or key == "trigger" else [r.position.x, r.position.y]
			if key == "trigger":
				g["trigger"] = {"player_in_rect": v}
			else:
				g[key] = v
			_mark()
		_area_target = {}
		set_tool("select")
		ai_changed()
	elif mode == "area" and not _area_target.is_empty():
		var r := canvas.drag_rect
		var key := String(_area_target["key"])
		var idx := int(_area_target["index"])
		var list: Array = model.rules().get(key, [])
		if idx < list.size():
			list[idx]["rect"] = MapModel.rect_to_array(r)
			_mark()
		_area_target = {}
		set_tool("select")
		rules_changed()
	elif mode in ["rule_move", "rule_resize"]:
		rules_changed()
	canvas.drag_rect = Rect2i()
	_drag = {}
	_stroke_end()


## a→b 칸들 (끌 때 빠르게 움직여도 빈틈 없이)
func _line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if n == 0 or a.x < -1000:
		out.append(b)
		return out
	for i in range(1, n + 1):
		var p := Vector2(a).lerp(Vector2(b), float(i) / n)
		out.append(Vector2i(roundi(p.x), roundi(p.y)))
	return out


func _eyedrop(c: Vector2i) -> void:
	if not model.in_bounds(c):
		return
	var t := model.cell_terrain(c)
	paint_type = String(t[0])
	paint_h = float(t[1])
	_height_spin.set_value_no_signal(paint_h)
	_mark_terrain_pick()
	flash("스포이트: %s 높이 %s" % [MapModel.terrain_types.get(paint_type, {}).get("name", paint_type), _fmt_h(paint_h)])


func _height_at(c: Vector2i, lower: bool) -> void:
	if _visited.has(c):
		return
	_visited[c] = true
	if model.raise(c, -_step_spin.value if lower else _step_spin.value, brush):
		_mark(true)


func _struct_place(c: Vector2i, first: bool) -> void:
	if struct_kind == "" or not model.in_bounds(c):
		if first and struct_kind == "":
			flash("왼쪽 목록에서 구조물 종류를 먼저 고른다", true)
		return
	var k: Dictionary = MapModel.structure_kinds[struct_kind]
	var fp := BattleGrid.footprint(k, {"rot": struct_rot})
	if not first and fp != Vector2i.ONE:
		return
	if not Rect2i(0, 0, model.cols(), model.rows()).encloses(Rect2i(c, fp)):
		if first:
			flash("맵 밖으로 나간다", true)
		return
	for i in model.structures_at(c):
		var s: Dictionary = model.structures()[i]
		if String(s.get("kind")) == struct_kind and MapModel.cell_of(s["cell"]) == c and String(s.get("edge", struct_edge)) == struct_edge:
			return
	var ni := model.add_structure(struct_kind, c, struct_rot, struct_edge)
	if ni >= 0:
		sel = {"type": "struct", "index": ni}
		_mark()
		_refresh_inspector()


func _struct_delete_at(c: Vector2i) -> void:
	var i := model.structure_at(c)
	if i >= 0:
		model.delete_structure(i)
		sel = {}
		_mark()
		_refresh_inspector()


func _select_press(c: Vector2i) -> void:
	var mp := press_px
	# 고른 규칙 영역의 모서리 = 크기 바꾸기
	if layers["rules"] and sel.get("type") == "rule":
		var cond := _sel_rule()
		if cond.get("rect") is Array:
			var r := MapModel.rect_of(cond["rect"])
			var corners := [r.position, Vector2i(r.end.x - 1, r.position.y), Vector2i(r.position.x, r.end.y - 1), r.end - Vector2i.ONE]
			var px: Array = [canvas.cell_rect(r.position).position, Vector2(canvas.cell_rect(Vector2i(r.end.x - 1, 0)).end.x, canvas.cell_rect(r.position).position.y),
				Vector2(canvas.cell_rect(r.position).position.x, canvas.cell_rect(Vector2i(0, r.end.y - 1)).end.y), canvas.cell_rect(r.end - Vector2i.ONE).end]
			for j in 4:
				if mp.distance_to(px[j]) < 9.0:
					_drag = {"mode": "rule_resize", "key": sel["key"], "index": sel["index"], "fixed": corners[3 - j]}
					return
	var ui := model.unit_at(c) if layers["units"] else -1
	if ui >= 0:
		select({"type": "unit", "index": ui})
		_drag = {"mode": "unit", "i": ui}
		return
	var si := model.structure_at(c) if layers["structures"] else -1
	if si >= 0:
		select({"type": "struct", "index": si})
		_drag = {"mode": "struct", "i": si, "grab": c - MapModel.cell_of(model.structures()[si]["cell"])}
		return
	if layers["rules"]:
		var rcs := model.rect_conditions()
		for j in range(rcs.size() - 1, -1, -1):
			var r: Rect2i = rcs[j]["rect"]
			if r.has_point(c):
				select({"type": "rule", "key": rcs[j]["key"], "index": rcs[j]["index"]})
				_drag = {"mode": "rule_move", "key": rcs[j]["key"], "index": rcs[j]["index"], "grab": c - r.position}
				return
	select({})


func select(s: Dictionary) -> void:
	var was_rule: bool = sel.get("type") == "rule" or s.get("type") == "rule"
	sel = s
	_refresh_inspector()
	if was_rule:
		rules_changed()
	if not s.is_empty() and _tabs.current_tab == 3:
		pass
	elif not s.is_empty() and s.get("type") != "rule":
		_tabs.current_tab = 0
	canvas.queue_redraw()


func _sel_rule() -> Dictionary:
	if sel.get("type") != "rule":
		return {}
	var list: Variant = model.rules().get(sel["key"], [])
	var i := int(sel["index"])
	return list[i] if list is Array and i < list.size() and list[i] is Dictionary else {}


func _sel_cell() -> Vector2i:
	match String(sel.get("type", "")):
		"unit":
			return MapModel.cell_of(model.units()[int(sel["index"])].get("tile"))
		"struct":
			return MapModel.cell_of(model.structures()[int(sel["index"])].get("cell"))
		"rule":
			var c := _sel_rule()
			if c.get("rect") is Array:
				return MapModel.rect_of(c["rect"]).get_center()
	return Vector2i(-1, -1)


func delete_selected() -> void:
	var t := String(sel.get("type", ""))
	var i := int(sel.get("index", -1))
	if t == "":
		return
	var key := String(sel.get("key", ""))
	sel = {}
	match t:
		"unit":
			edit(func(): model.delete_unit(i))
		"struct":
			edit(func(): model.delete_structure(i))
		"rule":
			edit(func():
				model.conditions(key).remove_at(i)
				if model.conditions(key).is_empty():
					model.rules().erase(key))
			rules_changed()
	_refresh_inspector()
	canvas.queue_redraw()


func rotate_selected() -> void:
	if sel.get("type") == "struct":
		edit(func(): model.rotate_structure(int(sel["index"])))
	elif sel.get("type") == "unit":
		edit(func():
			var u: Dictionary = model.units()[int(sel["index"])]
			var y := float(u.get("yaw", 0.0))
			var j := 0
			for k in YAWS.size():
				if absf(wrapf(y - float(YAWS[k][1]), -PI, PI)) < 0.05:
					j = k
			u["yaw"] = MapModel.normalize(YAWS[(j + 1) % YAWS.size()][1]))


# ================================================================== inspector

func _refresh_inspector() -> void:
	var t := String(sel.get("type", ""))
	_unit_form.visible = t == "unit"
	_struct_form.visible = t == "struct"
	_sel_buttons.visible = t != ""
	match t:
		"unit":
			_fill_unit_form(model.units()[int(sel["index"])])
		"struct":
			_fill_struct_form(model.structures()[int(sel["index"])])
		"rule":
			var c := _sel_rule()
			var r: Array = c.get("rect", [0, 0, 0, 0])
			_sel_info.text = "%s 조건 %d: %s\n영역 (%d,%d)–(%d,%d)\n끌어서 옮기고, 노란 모서리를 끌어 크기를 바꾼다. 나머지는 규칙 탭에서." % [
				"승리" if sel["key"] == "win" else "패배", int(sel["index"]) + 1, MapModel.COND_NAME.get(String(c.get("type", "")), ""),
				int(r[0]), int(r[1]), int(r[2]), int(r[3])]
		_:
			_sel_info.text = "선택 없음.\n선택 도구(V)로 유닛·구조물·규칙 영역을 누르면 여기서 고친다.\n\n단축키: Ctrl+Z 되돌리기, Ctrl+Shift+Z/Ctrl+Y 다시, Ctrl+S 저장, Del 지우기, R 회전, Esc 선택 해제, 휠 확대, 가운데/오른쪽 끌기 이동."


func _fill_unit_form(u: Dictionary) -> void:
	var c := MapModel.cell_of(u.get("tile"))
	_sel_info.text = "유닛 %s — %s" % [u.get("name", ""), "아군" if u.get("side") == "player" else "적군"]
	_set_le(_uf["id"], String(u.get("id", "")))
	_set_le(_uf["name"], String(u.get("name", "")))
	(_uf["side"] as OptionButton).select(maxi(MapModel.SIDES.find(String(u.get("side", ""))), 0))
	(_uf["tile"] as Label).text = "(%d, %d)  — 캔버스에서 끌어 옮긴다" % [c.x, c.y]
	var yaw := float(u.get("yaw", 0.0))
	var yi := YAWS.size()
	for k in YAWS.size():
		if absf(wrapf(yaw - float(YAWS[k][1]), -PI, PI)) < 0.05:
			yi = k
	var yo: OptionButton = _uf["yaw"]
	yo.set_item_text(YAWS.size(), "(기타 %s)" % u.get("yaw", 0))
	yo.select(yi)
	_fill_troops(_uf["troop"], String(u.get("troop", "")))
	(_uf["level"] as OptionButton).select(clampi(int(u.get("level", 0)), 0, 3))
	for k in ["hp", "atk", "move", "range"]:
		_set_le(_uf[k], str(u[k]) if u.has(k) else "")
	_set_le(_uf["general"], String(u.get("general", "")) if u.get("general") is String else (str(u["general"]) if u.has("general") else ""))
	var go: OptionButton = _uf["glb"]
	go.clear()
	var cur := String(u.get("glb", ""))
	var glbs: Array = UNIT_GLBS.duplicate()
	if not cur in glbs:
		glbs.append(cur)
	for gname in glbs:
		go.add_item(gname if gname != "" else "(없음 — 병종 지휘관)")
		go.set_item_metadata(go.item_count - 1, gname)
		if gname == cur:
			go.select(go.item_count - 1)
	for k in ["boss", "hold", "hidden"]:
		(_uf[k] as CheckBox).set_pressed_no_signal(bool(u.get(k, false)))
	var agp: OptionButton = _uf["ai_group"]
	agp.clear()
	agp.add_item("(자동)")
	var gs: Array = model.ai_groups() if model.rules().get("ai") is Dictionary and model.ai().get("groups") is Array else []
	for gi in gs.size():
		agp.add_item("%s %s" % [gs[gi].get("id", gi + 1), gs[gi].get("name", "")])
	agp.select(model.group_of_unit(String(u.get("id", ""))) + 1)
	var uai: Dictionary = u.get("ai", {}) if u.get("ai") is Dictionary else {}
	(_uf["ai_role"] as OptionButton).select(maxi(MapModel.AI_ROLES.find(String(uai.get("role", ""))), 0))
	_set_le(_uf["ai_of"], String(uai.get("of", "")))
	_set_le(_uf["ai_focus"], String(uai.get("focus", "")))
	_set_le(_uf["ai_retreat_hp"], str(uai["retreat_hp"]) if uai.has("retreat_hp") else "")
	_set_le(_uf["ai_risk"], str(uai["risk"]) if uai.has("risk") else "")
	(_uf["ai_style"] as OptionButton).select(EnemyAI.STYLES.find(String(uai.get("style", ""))) + 1)
	var known := ["id", "name", "side", "tile", "yaw", "troop", "level", "hp", "atk", "move", "range", "general", "glb", "boss", "hold", "hidden", "ai"]
	var extra := PackedStringArray()
	for k in u:
		if not k in known:
			extra.append("%s=%s" % [k, JSON.stringify(u[k])])
	(_uf["extra"] as Label).text = ", ".join(extra) if not extra.is_empty() else "(없음)"


static func _set_le(le: LineEdit, t: String) -> void:
	le.text = t
	le.set_meta("orig", t)


func _unit_commit(key: String, v: Variant) -> void:
	if sel.get("type") != "unit":
		return
	var i := int(sel["index"])
	var u: Dictionary = model.units()[i]
	match key:
		"id":
			var err := [""]
			edit(func(): err[0] = model.rename_unit(i, String(v)))
			if err[0] != "":
				flash(err[0], true)
			rules_changed()
		"name", "general":
			edit(func():
				if String(v).strip_edges() == "" and key == "general":
					u.erase(key)
				else:
					u[key] = String(v).strip_edges())
		"hp", "atk", "move", "range":
			var s := String(v).strip_edges()
			if s == "" and key == "range":
				edit(func(): u.erase("range"))
			elif s.is_valid_int() and int(s) >= (1 if key != "move" else 0):
				edit(func(): u[key] = int(s))
			else:
				flash("%s: 0 이상의 정수를 넣는다" % key, true)
		"troop":
			edit(func():
				if String(v) == "":
					u.erase("troop")
				else:
					u["troop"] = String(v))
		"level":
			edit(func():
				if int(v) == 0:
					u.erase("level")
				else:
					u["level"] = int(v))
		"boss", "hold", "hidden":
			edit(func():
				if bool(v):
					u[key] = true
				else:
					u.erase(key))
		"ai_group":
			edit(func(): model.set_unit_group(String(u.get("id", "")), int(v)))
			ai_changed()
		"ai_role", "ai_of", "ai_focus", "ai_retreat_hp", "ai_style", "ai_risk":
			var k2 := key.trim_prefix("ai_")
			var s2 := String(v).strip_edges()
			if k2 == "retreat_hp" and s2 != "" and not s2.is_valid_float():
				flash("후퇴 HP: 0~1 사이 수", true)
			elif k2 == "risk" and s2 != "" and not s2.is_valid_float():
				flash("위험 감수: -1~1 사이 수", true)
			else:
				edit(func():
					var a2: Dictionary = u.get("ai", {}) if u.get("ai") is Dictionary else {}
					if s2 == "":
						a2.erase(k2)
					else:
						a2[k2] = clampf(float(s2), 0.0, 1.0) if k2 == "retreat_hp" else (clampf(float(s2), -1.0, 1.0) if k2 == "risk" else s2)
					if a2.is_empty():
						u.erase("ai")
					else:
						u["ai"] = a2)
		_:
			edit(func(): u[key] = MapModel.normalize(v))
	_refresh_inspector()


func _fill_struct_form(s: Dictionary) -> void:
	var k := model.kind_of(s)
	var kn := String(s.get("kind", ""))
	var c := MapModel.cell_of(s.get("cell"))
	var fp := model.footprint(s)
	_sel_info.text = "구조물 %s — %s%s%s" % [k.get("name", kn), "막음 " if k.get("blocks", false) else "",
		"통로 " if k.get("passage", false) or k.get("bridge", false) else "", "%dx%d" % [fp.x, fp.y]]
	var ko: OptionButton = _sf["kind"]
	for j in ko.item_count:
		if String(ko.get_item_metadata(j)) == kn:
			ko.select(j)
	(_sf["cell"] as Label).text = "(%d, %d)  — 캔버스에서 끌어 옮긴다" % [c.x, c.y]
	var edge := bool(k.get("edge", false))
	_row_visible(_sf["rot"], not edge)
	_row_visible(_sf["edge"], edge)
	var rot := float(s.get("rot", 0))
	var ri := 4
	for j in 4:
		if is_equal_approx(fposmod(rot, 360.0), j * 90.0):
			ri = j
	(_sf["rot"] as OptionButton).set_item_text(4, "(기타 %s)" % s.get("rot", 0))
	(_sf["rot"] as OptionButton).select(ri)
	(_sf["edge"] as OptionButton).select(maxi(MapModel.EDGES.find(String(s.get("edge", "S"))), 0))
	_set_le(_sf["label"], String(s.get("label", "")))
	_row_visible(_sf["hp"], k.has("gate_hp"))
	_set_le(_sf["hp"], str(s["hp"]) if s.has("hp") else "")
	(_sf["hp"] as LineEdit).placeholder_text = "(기본 %s)" % k.get("gate_hp", "")
	_row_visible(_sf["glyph"], k.has("glyph"))
	_set_le(_sf["glyph"], String(s.get("glyph", "")))
	(_sf["glyph"] as LineEdit).placeholder_text = "(기본 %s)" % k.get("glyph", "")
	(_sf["style"] as OptionButton).select(MapModel.STYLES.find(String(s.get("style", ""))) + 1)
	(_sf["flammable"] as OptionButton).select(0 if not s.has("flammable") else (1 if s["flammable"] else 2))
	_row_visible(_sf["exit"], k.get("oneway", false))
	(_sf["exit"] as OptionButton).select(maxi(MapModel.EDGES.find(String(s.get("exit", "S"))), 0))
	var known := ["kind", "cell", "rot", "edge", "label", "hp", "glyph", "style", "flammable", "exit"]
	var extra := PackedStringArray()
	for key in s:
		if not key in known:
			extra.append("%s=%s" % [key, JSON.stringify(s[key])])
	(_sf["extra"] as Label).text = ", ".join(extra) if not extra.is_empty() else "(없음)"


## 폼 줄(이름표 + 칸) 보이기/숨기기
static func _row_visible(c: Control, on: bool) -> void:
	c.visible = on
	var p := c.get_parent()
	var idx := c.get_index()
	if p is HBoxContainer:
		return
	if idx > 0:
		(p.get_child(idx - 1) as Control).visible = on


func _struct_commit(key: String, v: Variant) -> void:
	if sel.get("type") != "struct":
		return
	var s: Dictionary = model.structures()[int(sel["index"])]
	match key:
		"kind":
			edit(func():
				s["kind"] = String(v)
				var k := model.kind_of(s)
				if k.get("edge", false):
					if not s.has("edge"):
						s["edge"] = "S"
				else:
					s.erase("edge"))
		"rot":
			edit(func():
				if int(v) == 0:
					s.erase("rot")
				else:
					s["rot"] = int(v))
		"edge", "exit":
			edit(func(): s[key] = String(v))
		"label", "glyph", "style":
			edit(func():
				if String(v).strip_edges() == "":
					s.erase(key)
				else:
					s[key] = String(v).strip_edges())
		"hp":
			var t := String(v).strip_edges()
			if t == "":
				edit(func(): s.erase("hp"))
			elif t.is_valid_int() and int(t) > 0:
				edit(func(): s["hp"] = int(t))
			else:
				flash("내구는 1 이상의 정수", true)
		"flammable":
			edit(func():
				if int(v) == 0:
					s.erase("flammable")
				else:
					s["flammable"] = int(v) == 1)
	_refresh_inspector()


func _refresh_map_form() -> void:
	if model == null:
		return
	_set_le(_map_form["name"], String(model.data.get("name", "")))
	var bd: OptionButton = _map_form["backdrop"]
	bd.clear()
	bd.add_item("(없음)")
	bd.set_item_metadata(0, "")
	var cur := String(model.data.get("backdrop", ""))
	var names: Array = Array(MapModel.list_backdrops())
	if cur != "" and not cur in names:
		names.append(cur)
	for n in names:
		bd.add_item(n)
		bd.set_item_metadata(bd.item_count - 1, n)
		if n == cur:
			bd.select(bd.item_count - 1)
	(_map_form["region"] as OptionButton).select(MapModel.STYLES.find(String(model.data.get("region", ""))) + 1)
	(_map_form["size"] as Label).text = "%d × %d 칸 · 구조물 %d · 유닛 %d" % [model.cols(), model.rows(), model.structures().size(), model.units().size()]
	var gen := MapModel.generator_for(map_name) if map_name != "" else ""
	(_map_form["file"] as Label).text = ("data/maps/%s.json" % map_name if map_name != "" else "(저장 안 됨)") + \
		("\n생성기: %s — 다시 돌리면 편집이 덮어써진다%s" % [gen, " (_edited)" if model.data.get("_edited", false) else ""] if gen != "" else "")
	var cam: Variant = model.data.get("camera", {})
	(_map_form["camera"] as Label).text = "focus %s zoom %s" % [cam.get("focus", "-"), cam.get("zoom", "-")] if cam is Dictionary else "-"
	var doc: TextEdit = _map_form["doc"]
	if not doc.has_focus():
		doc.text = String(model.data.get("_doc", ""))
	(_map_form["legend"] as Label).text = "범례 %d개 (안 쓰는 것 %d)" % [model.legend().size(), model.unused_legend().size()]


# ================================================================== hover / minimap / keys

func on_hover(c: Vector2i) -> void:
	if model == null or not model.in_bounds(c):
		_hover_label.text = ""
		return
	var t := model.cell_terrain(c)
	var tt: Dictionary = MapModel.terrain_types.get(t[0], {})
	var parts := PackedStringArray()
	parts.append("(%d, %d) [%s] %s h%s%s" % [c.x, c.y, model.cell_char(c), tt.get("name", t[0]), _fmt_h(float(t[1])), "" if model.passable(c) else " · 통행 불가"])
	var names := PackedStringArray()
	for i in model.structures_at(c):
		var s: Dictionary = model.structures()[i]
		names.append(String(s.get("label", model.kind_of(s).get("name", s.get("kind")))) + (" %s" % s["edge"] if s.has("edge") else ""))
	if not names.is_empty():
		parts.append("구조물: " + ", ".join(names))
	var ui := model.unit_at(c)
	if ui >= 0:
		var u: Dictionary = model.units()[ui]
		parts.append("유닛: %s(%s) %s%s%s" % [u.get("name", ""), u.get("id", ""), "아군" if u.get("side") == "player" else "적",
			" 두목" if u.get("boss", false) else "", " 복병" if u.get("hidden", false) else ""])
	_hover_label.text = "  ·  ".join(parts)


func minimap_changed() -> void:
	if _minimap:
		_minimap.queue_redraw()


func _minimap_rect() -> Rect2:
	var sz := _minimap.size - Vector2(8, 8)
	var m := Vector2(maxi(model.cols(), 1), maxi(model.rows(), 1))
	var s := minf(sz.x / m.x, sz.y / m.y)
	return Rect2((_minimap.size - m * s) * 0.5, m * s)


func _draw_minimap() -> void:
	_minimap.draw_rect(Rect2(Vector2.ZERO, _minimap.size), Color(0.2, 0.19, 0.17))
	if model == null or canvas.terrain_tex == null:
		return
	var r := _minimap_rect()
	_minimap.draw_texture_rect(canvas.terrain_tex, r, false)
	var s := r.size.x / maxi(model.cols(), 1)
	for u in model.units():
		if u is Dictionary:
			var c := MapModel.cell_of(u.get("tile"))
			_minimap.draw_rect(Rect2(r.position + Vector2(c) * s, Vector2(s, s)).grow(0.5),
				MapCanvas.PLAYER_COL if u.get("side") == "player" else MapCanvas.ENEMY_COL)
	# 캔버스에 보이는 부분
	var a := canvas.cell_at(Vector2.ZERO)
	var b := canvas.cell_at(canvas.size)
	var vr := Rect2(r.position + Vector2(a) * s, Vector2(b - a) * s).intersection(r)
	_minimap.draw_rect(vr, Color(1, 0.9, 0.3), false, 1.5)


func _minimap_input(ev: InputEvent) -> void:
	var press: bool = ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT
	var drag: bool = ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if press or drag:
		var r := _minimap_rect()
		var s := r.size.x / maxi(model.cols(), 1)
		var c := Vector2i(((ev.position - r.position) / s).floor())
		canvas.center_on(c)
		minimap_changed()


func _shortcut_input(ev: InputEvent) -> void:
	if not ev is InputEventKey or not ev.pressed or ev.echo:
		return
	var k := ev as InputEventKey
	var focus := get_viewport().gui_get_focus_owner()
	var typing := focus is LineEdit or focus is TextEdit or focus is SpinBox
	if k.ctrl_pressed:
		match k.keycode:
			KEY_S:
				if focus is LineEdit or focus is TextEdit:
					focus.release_focus()
				save()
			KEY_Z:
				if typing:
					return
				if k.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				if typing:
					return
				redo()
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if typing or k.alt_pressed:
		return
	match k.keycode:
		KEY_DELETE, KEY_BACKSPACE:
			delete_selected()
		KEY_R:
			if tool == "struct":
				_set_struct_rot((struct_rot / 90 + 1) % 4)
			else:
				rotate_selected()
		KEY_ESCAPE:
			if tool == "area":
				set_tool("select")
			select({})
		KEY_V:
			set_tool("select")
		KEY_B:
			set_tool("paint")
		KEY_F:
			set_tool("rect")
		KEY_H:
			set_tool("height")
		KEY_S:
			set_tool("struct")
		KEY_U:
			set_tool("unit")
		KEY_1:
			_set_brush(0)
		KEY_3:
			_set_brush(1)
		KEY_5:
			_set_brush(2)
		_:
			return
	get_viewport().set_input_as_handled()


func _set_brush(i: int) -> void:
	brush = [1, 3, 5][i]
	_brush_opt.select(i)
	canvas.queue_redraw()
