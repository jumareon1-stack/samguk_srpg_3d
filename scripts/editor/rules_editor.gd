extends Control
## 규칙·AI 설정 에디터: 왼쪽에서 파일을 고르면 설명과 함께 값이 묶음별로 펼쳐진다.
## 값 옆 −/＋ 로 조금씩, 칸에 직접 쳐서도 바꾼다. 바뀐 값은 붉게 보이고 ↺ 로 저장된 값으로 되돌린다.
## Ctrl+S 저장, Ctrl+Z / Ctrl+Y 되돌리기·다시, Ctrl+F 찾기. 규칙은 RulesModel, 저장 때 <파일>.bak 을 남긴다.

var model := RulesModel.new()
var hist := {}                       # file id -> EdCommon.History
var cur := "ai"
var names := {}                      # 장수 id -> 이름
var _list: ItemList
var _form: VBoxContainer
var _scroll: ScrollContainer
var _find: LineEdit
var _status: Label
var _ask: ConfirmationDialog


func _ready() -> void:
	theme = EdStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var gens: Variant = EdJson.read("res://data/generals.json")
	if gens is Dictionary:
		gens = gens.get("generals", gens.values())
	for g in (gens if gens is Array else []):
		if g is Dictionary and g.has("id"):
			names[String(g["id"])] = String(g.get("name", g["id"]))
	model.load_all()
	for f in RulesModel.FILES:
		hist[f[0]] = EdCommon.History.new()
	_build()
	_fill_list()
	show_file(cur)
	if model.load_error != "":
		EdCommon.flash(_status, model.load_error, true)


func _build() -> void:
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + s, 12)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	v.add_child(bar)
	bar.add_child(EdStyle.button("← 편집기 모음", _leave))
	var t := EdStyle.header("규칙·AI 설정")
	t.add_theme_font_size_override("font_size", 22)
	bar.add_child(t)
	_find = LineEdit.new()
	_find.placeholder_text = "이름·설명으로 찾기 (Ctrl+F)"
	_find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_find.clear_button_enabled = true
	_find.text_changed.connect(func(_x: String): _fill_form())
	bar.add_child(_find)
	bar.add_child(EdStyle.button("되돌리기", undo, "Ctrl+Z"))
	bar.add_child(EdStyle.button("다시", redo, "Ctrl+Y"))
	bar.add_child(EdStyle.button("저장", save, "Ctrl+S — 고친 파일을 모두 저장"))
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(210, 0)
	_list.add_theme_font_size_override("font_size", 17)
	_list.item_selected.connect(func(i: int): show_file(String(RulesModel.FILES[i][0])))
	h.add_child(_list)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(_scroll)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_theme_constant_override("separation", 6)
	_scroll.add_child(_form)
	_status = Label.new()
	_status.text = "값을 고친 뒤 Ctrl+S 로 저장하면 다음 전투부터 쓰입니다."
	v.add_child(_status)
	_ask = ConfirmationDialog.new()
	_ask.dialog_text = "저장하지 않은 변경이 있습니다. 버리고 나갈까요?"
	_ask.ok_button_text = "버리고 나가기"
	_ask.cancel_button_text = "머무르기"
	_ask.confirmed.connect(_go_hub)
	add_child(_ask)


func _fill_list() -> void:
	_list.clear()
	for f in RulesModel.FILES:
		var i := _list.add_item(String(f[1]) + (" ●" if model.dirty(f[0]) else ""))
		_list.set_item_tooltip(i, String(f[2]))
		if f[0] == cur:
			_list.select(i)


func show_file(id: String) -> void:
	cur = id
	_fill_list()
	_fill_form()
	_scroll.scroll_vertical = 0


func _fill_form() -> void:
	for c in _form.get_children():
		_form.remove_child(c)
		c.queue_free()
	if not model.data.has(cur):
		return
	_note(model.about(cur))
	var d: Dictionary = model.data[cur]
	var plain := []
	for k in d:
		if k != "_doc" and not d[k] is Dictionary:
			plain.append(k)
	if not plain.is_empty():
		_group("기본", [], plain)
	for k in d:
		if k != "_doc" and d[k] is Dictionary:
			_section([k])


## 사전 하나: 제목 + 설명 + 값 줄, 안쪽 사전은 이어서.
func _section(path: Array) -> void:
	var d: Dictionary = model.value(cur, path)
	var plain := []
	for k in d:
		if not d[k] is Dictionary:
			plain.append(k)
	var add := model.can_add(cur, path)
	if not plain.is_empty() or add or d.is_empty() or model.doc(cur, path) != "":
		_group(_title(path), path, plain)
	if add:
		_add_row(path)
	for k in d:
		if d[k] is Dictionary:
			_section(path + [k])


func _title(path: Array) -> String:
	var out := []
	for k in path:
		out.append("%s (%s)" % [names[k], k] if names.has(k) and path[0] == "generals" else str(k))
	return " › ".join(PackedStringArray(out))


func _match(path: Array) -> bool:
	var q := _find.text.strip_edges().to_lower()
	if q == "":
		return true
	return q in _title(path).to_lower() or q in model.doc(cur, path).to_lower()


func _group(title: String, path: Array, keys: Array) -> void:
	var whole := _find.text.strip_edges() == "" or (not path.is_empty() and _match(path))
	var rows := keys.filter(func(k): return whole or _match(path + [k]))
	if rows.is_empty() and not whole:
		return
	var h := HBoxContainer.new()
	h.add_child(EdStyle.header(title))
	if path.size() == 2 and model.can_add(cur, [path[0]]):
		h.add_child(EdStyle.button("✕ 빼기", func(): _edit(func(): model.remove_entry(cur, path); return ""), "이 항목을 지운다 (기본값을 쓴다)"))
	_form.add_child(h)
	if not path.is_empty():
		_note(model.doc(cur, path))
	for k in rows:
		_row(path + [k])


func _note(text: String) -> void:
	if text == "":
		return
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", Color(0.38, 0.33, 0.26))
	_form.add_child(l)


func _row(path: Array) -> void:
	var v: Variant = model.value(cur, path)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = str(path[-1])
	l.custom_minimum_size = Vector2(190, 0)
	if model.changed(cur, path):
		l.add_theme_color_override("font_color", EdStyle.RED)
	h.add_child(l)
	if v is bool:
		var cb := CheckBox.new()
		cb.button_pressed = v
		cb.text = "켜짐" if v else "꺼짐"
		cb.custom_minimum_size = Vector2(226, 0)
		cb.toggled.connect(func(on: bool): commit(path, "true" if on else "false"))
		h.add_child(cb)
	else:
		var num: bool = v is int or v is float
		var le := EdStyle.line(String(v) if v is String else EdJson.short(v), func(t: String): commit(path, t))
		if num:
			h.add_child(EdStyle.button("−", func(): nudge(path, -1)))
			le.custom_minimum_size = Vector2(150, 0)
		else:
			le.custom_minimum_size = Vector2(226, 0)
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(le)
		if num:
			h.add_child(EdStyle.button("＋", func(): nudge(path, 1)))
	var back := EdStyle.button("↺", func(): _edit(func(): model.revert(cur, path); return ""), "저장된 값으로: %s" % EdJson.short(model.saved_value(cur, path)))
	back.disabled = not model.changed(cur, path) or model.saved_value(cur, path) == null
	h.add_child(back)
	var n := Label.new()
	n.text = model.doc(cur, path)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_stretch_ratio = 2.0
	h.add_child(n)
	_form.add_child(h)


func _add_row(path: Array) -> void:
	var h := HBoxContainer.new()
	var le := LineEdit.new()
	le.placeholder_text = "장수 이름 또는 id"
	le.custom_minimum_size = Vector2(190, 0)
	h.add_child(le)
	var go := func():
		var key := le.text.strip_edges()
		for id in names:
			if names[id] == key:
				key = id
				break
		_edit(func(): return model.add_entry(cur, path, key, names))
	le.text_submitted.connect(func(_x: String): go.call())
	h.add_child(EdStyle.button("＋ 장수 추가", go))
	_form.add_child(h)


## −/＋ 한 번의 폭: 값 크기에 맞춘다 (정수는 1 이상).
static func step_of(v: Variant) -> float:
	var a := absf(float(v))
	if v is int:
		return 1.0 if a < 50.0 else (5.0 if a < 200.0 else 10.0)
	return 0.01 if a < 0.2 else (0.05 if a < 2.0 else (0.5 if a < 20.0 else 5.0))


func nudge(path: Array, dir: int) -> void:
	var v: Variant = model.value(cur, path)
	var n: float = snappedf(float(v) + step_of(v) * dir, 0.001)
	commit(path, str(int(n)) if v is int else str(n))


func commit(path: Array, text: String) -> void:
	_edit(func(): return model.set_text(cur, path, text))


## 바꾸기 앞뒤로 되돌리기 기록·화면 갱신. f 는 오류 글("" 이면 성공)을 돌려준다.
func _edit(f: Callable) -> void:
	var before: Dictionary = model.data[cur].duplicate(true)
	var err := String(f.call())
	if err != "":
		EdCommon.flash(_status, err, true)
	elif not EdJson.same(before, model.data[cur]):
		hist[cur].push(before)
		EdCommon.flash(_status, "고쳤습니다 — 아직 저장하지 않았습니다.")
	_refresh.call_deferred()


func _refresh() -> void:
	var y := _scroll.scroll_vertical
	_fill_list()
	_fill_form()
	await get_tree().process_frame
	_scroll.scroll_vertical = y


func undo() -> void:
	var s: Variant = hist[cur].undo(model.data[cur])
	if s != null:
		model.data[cur] = s
		_refresh()


func redo() -> void:
	var s: Variant = hist[cur].redo(model.data[cur])
	if s != null:
		model.data[cur] = s
		_refresh()


func save() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit:
		f.release_focus()               # 치던 값도 넣는다
	var done := []
	for x in RulesModel.FILES:
		if model.data.has(x[0]) and model.dirty(x[0]):
			var e := model.save(x[0])
			if e != "":
				EdCommon.flash(_status, "%s: %s" % [x[1], e], true)
				return
			done.append(x[1])
	RulesData.reload()
	AIRules.reload()
	EdCommon.flash(_status, "저장할 변경이 없습니다." if done.is_empty() else "저장했습니다: " + ", ".join(PackedStringArray(done)))
	_refresh()


func _leave() -> void:
	if model.any_dirty():
		_ask.popup_centered()
	else:
		_go_hub()


func _go_hub() -> void:
	get_tree().change_scene_to_file("res://scenes/editor/editor_hub.tscn")


func _unhandled_key_input(e: InputEvent) -> void:
	_shortcut(e)


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.ctrl_pressed and e.keycode in [KEY_S, KEY_F]:
		_shortcut(e)


func _shortcut(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo and e.ctrl_pressed):
		return
	match e.keycode:
		KEY_S: save()
		KEY_Z: undo()
		KEY_Y: redo()
		KEY_F: _find.grab_focus()
		_: return
	get_viewport().set_input_as_handled()
