class_name EdRecordEditor
extends Control
## 레코드 편집 화면 공통 틀 (유닛 에디터·스킬 에디터가 상속).
## 위: [편집기 모음] 분류 · 검색 · 추가/복제/삭제 · 검사 · 되돌리기(선택) · 실행 취소/다시 · 저장
## 왼쪽: "ID 이름" 목록, 오른쪽: 제목 · 그림 띠 · 2열 입력 격자. 아래: 상태 줄.
## 입력값이 틀리면 그 칸 이름이 빨개지고, 다른 레코드로 넘어가거나 저장하려 하면 "입력값을 확인하세요 · <필드>".
## 작업 사본(rec)을 고치다가 레코드를 떠날 때 모델에 넣는다(_commit). 저장은 모델이 파일별로 원자적으로 한다.
## 명령줄: -- --cat=<분류> --select=<id> [--scroll=<px>] --shot=<png 절대 경로> (스크린숏 찍고 종료)

const HUB := "res://scenes/editor/editor_hub.tscn"
const ERR_COL := Color(0.78, 0.12, 0.08)
const DIM := Color(0.42, 0.36, 0.3)

var cat_opt: OptionButton
var search: LineEdit
var list: ItemList
var scroll: ScrollContainer
var form: VBoxContainer
var status: Label
var dirty_lbl: Label
var btn_add: Button
var btn_dup: Button
var btn_del: Button
var btn_revert: Button
var btn_undo: Button
var btn_redo: Button
var btn_save: Button
var btn_check: Button

var cat := ""
var cur_id := ""
var rec: Dictionary = {}
var rec_dirty := false
var form_hist := EdCommon.History.new()
var field_labels := {}        # 필드 이름 -> Label (오류면 빨강)
var json_errors := {}         # 필드 이름 -> 메시지 (JSON·숫자 칸 해석 실패)
var _cats: Array = []
var _ids: Array[String] = []
var _last_key := ""
var _dialog: ConfirmationDialog
var _dialog_ok: Callable
var _dialog_alt: Callable
var _alt_btn: Button
var _args := {}


# ------------------------------------------------------------------ 하위 클래스가 채우는 것

func _title() -> String:
	return "편집기"

func _categories() -> Array:                 # [[key, 이름], ...]
	return []

func _entries(_c: String) -> Array:          # [[id, 표시], ...]
	return []

func _search_text(_c: String, id: String) -> String:
	return id

func _fetch(_c: String, _id: String) -> Dictionary:
	return {}

func _build(_c: String, _id: String) -> void:
	pass

func _check(_c: String, _id: String) -> Array:      # [[필드, 메시지], ...]
	return []

func _warn(_c: String, _id: String) -> Array:
	return []

func _commit(_c: String, id: String) -> String:     # 모델에 넣고 (바뀌었을 수 있는) id 를 돌려준다
	return id

func _revert_rec(c: String, id: String) -> Dictionary:
	return _fetch(c, id)

func _model_undo() -> Dictionary:                   # {cat, id}
	return {}

func _model_dirty() -> bool:
	return false

func _save_all() -> String:
	return ""

func _can_add(_c: String) -> bool:
	return false

func _add(_c: String, _base: String) -> String:
	return ""

func _usage(_c: String, _id: String) -> Array:
	return []

func _delete(_c: String, _id: String) -> void:
	pass

func _check_everything() -> Dictionary:            # {errors: [[...]], warnings: [[...]]}
	return {"errors": [], "warnings": []}


# ------------------------------------------------------------------ 화면

func _ready() -> void:
	theme = _paper(EdCommon.theme())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().set_auto_accept_quit(false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			_args[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 8
	root.offset_top = 6
	root.offset_right = -8
	root.offset_bottom = -4
	add_child(root)
	# toolbar
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	root.add_child(bar)
	var hub := Button.new()
	hub.text = "← 편집기 모음"
	hub.pressed.connect(func(): _ask_close(func(): get_tree().change_scene_to_file(HUB)))
	bar.add_child(hub)
	var t := Label.new()
	t.text = " " + _title() + " "
	t.add_theme_font_size_override("font_size", 19)
	bar.add_child(t)
	cat_opt = OptionButton.new()
	cat_opt.custom_minimum_size.x = 130
	_cats = _categories()
	for c in _cats:
		cat_opt.add_item(String(c[1]))
	cat_opt.item_selected.connect(_on_cat)
	bar.add_child(cat_opt)
	search = LineEdit.new()
	search.placeholder_text = "검색 (ID·이름)"
	search.custom_minimum_size.x = 200
	search.clear_button_enabled = true
	search.text_changed.connect(func(_s): _refresh_list())
	bar.add_child(search)
	btn_add = _tool(bar, "추가", func(): _on_add(false), "새 레코드")
	btn_dup = _tool(bar, "복제", func(): _on_add(true), "선택한 레코드를 복사")
	btn_del = _tool(bar, "삭제", _on_delete, "사용처를 보여 주고 확인을 받는다")
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	btn_check = _tool(bar, "전체 검사", _on_check_all, "모든 레코드 검사")
	btn_revert = _tool(bar, "선택 되돌리기", _on_revert, "선택한 레코드를 처음 불러온(마지막 저장) 값으로")
	btn_undo = _tool(bar, "실행 취소", _on_undo, "Ctrl+Z")
	btn_undo.shortcut = _sc(KEY_Z)
	btn_redo = _tool(bar, "다시 실행", _on_redo, "Ctrl+Y")
	btn_redo.shortcut = _sc(KEY_Y)
	dirty_lbl = Label.new()
	dirty_lbl.custom_minimum_size.x = 64
	bar.add_child(dirty_lbl)
	btn_save = _tool(bar, "저장", _on_save, "Ctrl+S — 바뀐 파일만, 원자적 저장(.bak 보관)")
	btn_save.shortcut = _sc(KEY_S)
	# body
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 0
	root.add_child(split)
	list = ItemList.new()
	list.custom_minimum_size.x = 290
	list.item_selected.connect(_on_item)
	split.add_child(list)
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + s, 12)
	scroll.add_child(pad)
	form = VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 6)
	pad.add_child(form)
	status = Label.new()
	status.clip_text = true
	status.custom_minimum_size.y = 24
	root.add_child(status)
	_dialog = ConfirmationDialog.new()
	_dialog.title = _title()
	_dialog.confirmed.connect(func(): if _dialog_ok.is_valid(): _dialog_ok.call())
	_dialog.custom_action.connect(func(_a):
		_dialog.hide()
		if _dialog_alt.is_valid():
			_dialog_alt.call())
	add_child(_dialog)
	# start
	var start := 0
	for i in _cats.size():
		if String(_cats[i][0]) == String(_args.get("cat", "")):
			start = i
	cat_opt.select(start)
	_set_cat(String(_cats[start][0]) if not _cats.is_empty() else "", String(_args.get("select", "")))
	if _args.has("shot"):
		_shoot.call_deferred(String(_args["shot"]))


## Light input boxes on the paper background (EdCommon.theme sets ink text but keeps Godot's dark boxes).
static func _paper(t: Theme) -> Theme:
	var mk := func(bg: Color, border: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = border
		s.set_border_width_all(1)
		s.set_corner_radius_all(3)
		s.content_margin_left = 6
		s.content_margin_right = 6
		s.content_margin_top = 3
		s.content_margin_bottom = 3
		return s
	var field: StyleBoxFlat = mk.call(Color(0.985, 0.97, 0.93), Color(0.62, 0.55, 0.45))
	var focus: StyleBoxFlat = mk.call(Color(0, 0, 0, 0), EdCommon.RED)
	var btn: StyleBoxFlat = mk.call(Color(0.86, 0.81, 0.7), Color(0.55, 0.47, 0.36))
	var hov: StyleBoxFlat = mk.call(Color(0.9, 0.85, 0.74), Color(0.45, 0.37, 0.27))
	var prs: StyleBoxFlat = mk.call(Color(0.78, 0.72, 0.6), Color(0.45, 0.37, 0.27))
	var dis: StyleBoxFlat = mk.call(Color(0.88, 0.85, 0.78), Color(0.75, 0.7, 0.62))
	for cls in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", cls, field)
		t.set_stylebox("focus", cls, focus)
		t.set_stylebox("read_only", cls, dis)
		t.set_color("font_placeholder_color", cls, Color(0.55, 0.5, 0.42))
		t.set_color("caret_color", cls, EdCommon.INK)
		t.set_color("selection_color", cls, Color(0.85, 0.7, 0.5))
	for cls in ["Button", "OptionButton", "CheckBox"]:
		t.set_stylebox("normal", cls, btn if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("hover", cls, hov if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("pressed", cls, prs if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("disabled", cls, dis if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("focus", cls, focus)
		for c in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, cls, EdCommon.INK)
		t.set_color("font_disabled_color", cls, Color(0.6, 0.55, 0.48))
	var lst: StyleBoxFlat = mk.call(Color(0.97, 0.95, 0.9), Color(0.62, 0.55, 0.45))
	t.set_stylebox("panel", "ItemList", lst)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", mk.call(Color(0.62, 0.2, 0.14), Color(0.62, 0.2, 0.14)))
	t.set_stylebox("selected_focus", "ItemList", mk.call(Color(0.62, 0.2, 0.14), Color(0.62, 0.2, 0.14)))
	t.set_stylebox("hovered", "ItemList", mk.call(Color(0.9, 0.85, 0.74), Color(0, 0, 0, 0)))
	t.set_color("font_selected_color", "ItemList", Color(1, 0.97, 0.9))
	t.set_color("font_hovered_color", "ItemList", EdCommon.INK)
	t.set_color("guide_color", "ItemList", Color(0, 0, 0, 0.06))
	t.set_color("font_color", "PopupMenu", EdCommon.INK)
	t.set_color("font_hover_color", "PopupMenu", Color(1, 0.97, 0.9))
	t.set_stylebox("panel", "PopupMenu", mk.call(Color(0.97, 0.95, 0.9), Color(0.55, 0.47, 0.36)))
	t.set_stylebox("hover", "PopupMenu", mk.call(Color(0.62, 0.2, 0.14), Color(0.62, 0.2, 0.14)))
	t.set_color("font_color", "TooltipLabel", EdCommon.INK)
	t.set_stylebox("panel", "TooltipPanel", mk.call(Color(0.98, 0.96, 0.9), Color(0.55, 0.47, 0.36)))
	t.set_stylebox("panel", "AcceptDialog", mk.call(EdCommon.PAPER, Color(0.55, 0.47, 0.36)))
	t.set_color("font_color", "CheckBox", EdCommon.INK)
	for c in ["up_icon_modulate", "up_hover_icon_modulate", "up_pressed_icon_modulate", "down_icon_modulate",
			"down_hover_icon_modulate", "down_pressed_icon_modulate"]:
		t.set_color(c, "SpinBox", Color(0.35, 0.28, 0.2))
	t.set_color("icon_normal_color", "OptionButton", Color(0.35, 0.28, 0.2))
	t.set_color("arrow_color", "OptionButton", Color(0.35, 0.28, 0.2))
	return t


func _tool(bar: HBoxContainer, text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	bar.add_child(b)
	return b


func _sc(key: Key) -> Shortcut:
	var s := Shortcut.new()
	var e := InputEventKey.new()
	e.keycode = key
	e.ctrl_pressed = true
	e.command_or_control_autoremap = true
	s.events = [e]
	return s


func _shoot(path: String) -> void:
	for i in 8:
		await get_tree().process_frame
	if _args.has("scroll"):
		scroll.scroll_vertical = int(_args["scroll"])
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("shot ", path)
	get_tree().quit()


# ------------------------------------------------------------------ 목록·선택

func _set_cat(c: String, select := "") -> void:
	cat = c
	cur_id = ""
	rec = {}
	_refresh_list()
	var target := select if select != "" and _ids.has(select) else (_ids[0] if not _ids.is_empty() else "")
	if target != "":
		_open(target)
	else:
		_clear_form()
	btn_add.visible = _can_add(cat)
	btn_dup.visible = _can_add(cat)
	btn_del.visible = _can_add(cat)


func _on_cat(i: int) -> void:
	var c := String(_cats[i][0])
	if c == cat:
		return
	if not _leave():
		for j in _cats.size():
			if String(_cats[j][0]) == cat:
				cat_opt.select(j)
		return
	_set_cat(c)


func _refresh_list() -> void:
	var q := search.text.strip_edges().to_lower()
	list.clear()
	_ids.clear()
	for e in _entries(cat):
		var id := String(e[0])
		if q != "" and not (q in _search_text(cat, id).to_lower() or q in String(e[1]).to_lower()):
			continue
		_ids.append(id)
		list.add_item(String(e[1]))
	_mark_selected()


func _mark_selected() -> void:
	var i := _ids.find(cur_id)
	list.deselect_all()
	if i >= 0:
		list.select(i)
		list.ensure_current_is_visible()


func _on_item(i: int) -> void:
	var id := _ids[i]
	if id == cur_id:
		return
	if not _leave():
		_mark_selected()
		return
	_open(id)


func _open(id: String) -> void:
	cur_id = id
	rec = _fetch(cat, id)
	rec_dirty = false
	form_hist.clear()
	json_errors.clear()
	_last_key = ""
	_mark_selected()
	_rebuild(true)


func _clear_form() -> void:
	for ch in form.get_children():
		form.remove_child(ch)
		ch.queue_free()
	field_labels.clear()


func _rebuild(to_top := false) -> void:
	var sv := scroll.scroll_vertical
	_clear_form()
	json_errors.clear()
	if cur_id != "":
		_build(cat, cur_id)
	_revalidate()
	_update_dirty()
	if not to_top:
		_restore_scroll.call_deferred(sv)
	else:
		scroll.scroll_vertical = 0


func _restore_scroll(v: int) -> void:
	await get_tree().process_frame
	scroll.scroll_vertical = v


## Current record's errors (JSON fields that do not parse + the model's checks).
func _errors() -> Array:
	var e := []
	for k in json_errors:
		e.append([k, json_errors[k]])
	if cur_id != "":
		e.append_array(_check(cat, cur_id))
	return e


func _revalidate() -> void:
	for k in field_labels:
		var l: Label = field_labels[k]
		if is_instance_valid(l):
			l.remove_theme_color_override("font_color")
	var e := _errors()
	for x in e:
		var l: Label = _label_for(String(x[0]))
		if l:
			l.add_theme_color_override("font_color", ERR_COL)
	if not e.is_empty():
		EdCommon.flash(status, "입력값을 확인하세요 · %s — %s%s" % [e[0][0], e[0][1], ("  (외 %d건)" % (e.size() - 1)) if e.size() > 1 else ""], true)
	else:
		var w := _warn(cat, cur_id) if cur_id != "" else []
		if not w.is_empty():
			EdCommon.flash(status, "참고 · %s — %s" % [w[0][0], w[0][1]])
		elif status.modulate != Color(1, 1, 1):
			EdCommon.flash(status, "")


func _label_for(field: String) -> Label:
	if field_labels.has(field):
		return field_labels[field]
	for k in field_labels:     # "효과 2 조건" → "효과 2"
		if field.begins_with(String(k) + " ") or String(k).begins_with(field + " "):
			return field_labels[k]
	return null


## Leave the current record: blocked while it has errors, otherwise committed to the model.
func _leave() -> bool:
	if cur_id == "":
		return true
	var e := _errors()
	if not e.is_empty():
		EdCommon.flash(status, "입력값을 확인하세요 · %s — %s" % [e[0][0], e[0][1]], true)
		return false
	if rec_dirty:
		var nid := _commit(cat, cur_id)
		rec_dirty = false
		form_hist.clear()
		if nid != cur_id:
			cur_id = nid
			_refresh_list()
	_update_dirty()
	return true


func _update_dirty() -> void:
	var d := rec_dirty or _model_dirty()
	dirty_lbl.text = "● 변경됨" if d else ""
	dirty_lbl.modulate = EdCommon.RED
	btn_undo.disabled = not (form_hist.can_undo() or _model_can_undo())
	btn_redo.disabled = not form_hist.can_redo()
	var w := get_window()
	if w:
		w.title = ("* " if d else "") + _title()


func _model_can_undo() -> bool:
	return false


# ------------------------------------------------------------------ 편집

## Change the working record: snapshot for undo (one per field while typing), apply, revalidate.
func edit(key: String, fn: Callable, rebuild := false) -> void:
	if key == "" or key != _last_key:
		form_hist.push(rec)
	_last_key = key
	fn.call()
	rec_dirty = true
	if rebuild:
		_last_key = ""
		_rebuild()
	else:
		_revalidate()
		_update_dirty()


func set_path(path: Array, v: Variant, rebuild := false) -> void:
	edit(str(path), func(): EdJson.set_at(rec, path, v), rebuild)


func erase_path(path: Array, rebuild := true) -> void:
	edit("", func():
		var parent: Variant = EdJson.get_at(rec, path.slice(0, path.size() - 1))
		if parent is Dictionary:
			(parent as Dictionary).erase(path[path.size() - 1])
		elif parent is Array:
			(parent as Array).remove_at(int(path[path.size() - 1])), rebuild)


func _on_undo() -> void:
	if form_hist.can_undo():
		rec = form_hist.undo(rec)
		rec_dirty = true
		_last_key = ""
		_rebuild()
		EdCommon.flash(status, "실행 취소")
		return
	var r := _model_undo()
	if r.is_empty():
		return
	var c := String(r.get("cat", cat))
	if c != cat:
		for j in _cats.size():
			if String(_cats[j][0]) == c:
				cat_opt.select(j)
		cat = c
	_refresh_list()
	var id := String(r.get("id", ""))
	if id != "" and _ids.has(id):
		_open(id)
	elif not _ids.is_empty():
		_open(_ids[0])
	EdCommon.flash(status, "실행 취소 (%s)" % id)


func _on_redo() -> void:
	if form_hist.can_redo():
		rec = form_hist.redo(rec)
		rec_dirty = true
		_last_key = ""
		_rebuild()


func _on_revert() -> void:
	if cur_id == "":
		return
	var id := cur_id
	_confirm("'%s' 을(를) 처음 불러온 값으로 되돌릴까요?\n(이 레코드에서 고친 내용이 사라집니다)" % id, func():
		rec_dirty = false
		form_hist.clear()
		var r := _revert_rec(cat, id)
		_refresh_list()
		if r.is_empty():
			cur_id = ""
			_set_cat(cat)
		else:
			_open(id)
		EdCommon.flash(status, "되돌림 · " + id))


func _on_save() -> void:
	if not _leave():
		return
	var err := _save_all()
	_update_dirty()
	if err == "":
		EdCommon.flash(status, "저장했습니다")
	else:
		EdCommon.flash(status, "저장 실패 · " + err, true)


func _on_add(dup: bool) -> void:
	if not _leave():
		return
	var id := _add(cat, cur_id if dup else "")
	if id == "":
		return
	search.text = ""
	_refresh_list()
	_open(id)
	EdCommon.flash(status, "추가 · %s — ID 를 바꾸고 내용을 채우세요" % id)


func _on_delete() -> void:
	if cur_id == "":
		return
	var id := cur_id
	var u := _usage(cat, id)
	var msg := "'%s' 을(를) 지울까요?" % id
	if not u.is_empty():
		msg += "\n\n사용 중 %d곳:\n  %s%s\n\n지우면 이 참조가 깨집니다(검사에서 오류가 납니다)." % [u.size(), "\n  ".join(PackedStringArray(u.slice(0, 12))),
			"\n  …" if u.size() > 12 else ""]
	_confirm(msg, func():
		rec_dirty = false
		form_hist.clear()
		_delete(cat, id)
		cur_id = ""
		_set_cat(cat)
		_update_dirty()
		EdCommon.flash(status, "삭제 · %s (실행 취소로 되살림)" % id))


func _on_check_all() -> void:
	if not _leave():
		return
	var r := _check_everything()
	var e: Array = r["errors"]
	var w: Array = r["warnings"]
	var lines := PackedStringArray()
	for x in e.slice(0, 30):
		lines.append("오류 · " + " · ".join(PackedStringArray(x.map(func(v): return str(v)))))
	for x in w.slice(0, 30):
		lines.append("참고 · " + " · ".join(PackedStringArray(x.map(func(v): return str(v)))))
	var acc := AcceptDialog.new()
	acc.title = "전체 검사 — 오류 %d · 참고 %d" % [e.size(), w.size()]
	acc.dialog_text = "\n".join(lines) if not lines.is_empty() else "문제 없음"
	add_child(acc)
	acc.popup_centered(Vector2i(760, 0))
	acc.confirmed.connect(acc.queue_free)


func _confirm(text: String, ok: Callable, ok_text := "확인", alt_text := "", alt := Callable()) -> void:
	_dialog.dialog_text = text
	_dialog.ok_button_text = ok_text
	_dialog.cancel_button_text = "취소"
	_dialog_ok = ok
	_dialog_alt = alt
	if _alt_btn:
		_dialog.remove_button(_alt_btn)
		_alt_btn.queue_free()
		_alt_btn = null
	if alt_text != "":
		_alt_btn = _dialog.add_button(alt_text, true, "alt")
	_dialog.popup_centered(Vector2i(520, 0))


func _ask_close(after: Callable) -> void:
	if not (rec_dirty or _model_dirty()):
		after.call()
		return
	_confirm("저장하지 않은 변경이 있습니다.", after, "저장하지 않고 닫기", "저장 후 닫기", func():
		if not _leave():
			return
		var err := _save_all()
		if err != "":
			EdCommon.flash(status, "저장 실패 · " + err, true)
			return
		after.call())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_ask_close(func(): get_tree().quit())


# ------------------------------------------------------------------ 입력 칸 만들기

func header(text: String, sub := "") -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 28)
	form.add_child(l)
	if sub != "":
		var s := Label.new()
		s.text = sub
		s.modulate = DIM
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		form.add_child(s)


func section(title: String, parent: Control = null) -> GridContainer:
	var box := section_box(title, parent)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 4)
	box.add_child(g)
	return g


func section_box(title: String, parent: Control = null) -> VBoxContainer:
	var p: Control = parent if parent else form
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", EdCommon.RED)
	var sep := HSeparator.new()
	p.add_child(sep)
	p.add_child(l)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	return v


func note(parent: Control, text: String, dim := true) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if dim:
		l.modulate = DIM
	parent.add_child(l)
	return l


func _row(grid: Control, label: String, c: Control, tip := "") -> void:
	if grid is GridContainer:
		EdCommon.row(grid, label, c, tip)
		field_labels[label] = grid.get_child(grid.get_child_count() - 2)
		(field_labels[label] as Label).custom_minimum_size.x = 92
	else:
		var l := Label.new()
		l.text = label
		l.tooltip_text = tip
		grid.add_child(l)
		field_labels[label] = l
		c.tooltip_text = tip
		grid.add_child(c)


## Empty cell pair so the next field starts a new grid row.
func pad_row(grid: GridContainer) -> void:
	while grid.get_child_count() % grid.columns != 0:
		grid.add_child(Control.new())


func f_text(grid: Control, label: String, path: Array, tip := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = str(EdJson.get_at(rec, path, ""))
	e.text_changed.connect(func(s): set_path(path, s))
	_row(grid, label, e, tip)
	return e


func f_area(parent: Control, label: String, path: Array, h := 64, tip := "") -> TextEdit:
	var l := Label.new()
	l.text = label
	l.tooltip_text = tip
	parent.add_child(l)
	field_labels[label] = l
	var e := TextEdit.new()
	e.text = str(EdJson.get_at(rec, path, ""))
	e.custom_minimum_size.y = h
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text_changed.connect(func(): set_path(path, e.text))
	parent.add_child(e)
	return e


func _spin(v: Variant, lo: float, hi: float, step: float, arrow: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_arrow_step = arrow
	s.allow_greater = true
	s.allow_lesser = true
	s.value = float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else lo
	s.select_all_on_focus = true
	return s


func f_int(grid: Control, label: String, path: Array, lo: int, hi: int, tip := "", rebuild := false) -> SpinBox:
	var s := _spin(EdJson.get_at(rec, path, lo), lo, hi, 1, 1)
	s.value_changed.connect(func(v): set_path(path, int(v), rebuild))
	_row(grid, label, s, tip)
	return s


func f_num(grid: Control, label: String, path: Array, lo: float, hi: float, arrow := 0.05, tip := "", rebuild := false) -> SpinBox:
	var s := _spin(EdJson.get_at(rec, path, lo), lo, hi, 0.001, arrow)
	s.value_changed.connect(func(v): set_path(path, snappedf(float(v), 0.0001), rebuild))
	_row(grid, label, s, tip)
	return s


func f_bool(grid: Control, label: String, path: Array, text := "", tip := "") -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = bool(EdJson.get_at(rec, path, false))
	c.toggled.connect(func(b): set_path(path, b))
	_row(grid, label, c, tip)
	return c


## Dropdown over [[value, 이름], ...]. A value not in the list is still shown ("값 (알 수 없음)").
func f_opt(grid: Control, label: String, path: Array, opts: Array, tip := "", rebuild := false) -> OptionButton:
	var cur: Variant = EdJson.get_at(rec, path, null)
	var o := make_opt(opts, cur)
	o.item_selected.connect(func(i): set_path(path, o.get_item_metadata(i), rebuild))
	_row(grid, label, o, tip)
	return o


func make_opt(opts: Array, cur: Variant) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	var found := false
	for p in opts:
		o.add_item(String(p[1]))
		o.set_item_metadata(o.item_count - 1, p[0])
		if cur != null and EdJson.same(p[0], cur):
			o.select(o.item_count - 1)
			found = true
	if not found:
		o.add_item("%s (알 수 없음)" % str(cur) if cur != null else "(없음)")
		o.set_item_metadata(o.item_count - 1, cur)
		o.select(o.item_count - 1)
	return o


## Any JSON value in one line (lists, dicts, params). Text that does not parse blocks leaving.
func f_json(grid: Control, label: String, path: Array, tip := "", rebuild := false) -> LineEdit:
	var e := LineEdit.new()
	e.text = EdJson.short(EdJson.get_at(rec, path, null))
	e.text_changed.connect(func(s):
		var r := EdJson.try_parse(s)
		if not r[0]:
			json_errors[label] = "JSON 형식이 아님"
			_revalidate()
			return
		json_errors.erase(label)
		set_path(path, r[1], rebuild))
	_row(grid, label, e, tip if tip != "" else "JSON 값 (예: [\"a\", \"b\"], {\"k\": 1}, 0.5, true)")
	return e


## List of ids with descriptions (특성 등): one row per id [이름 — 설명 ×] and an "추가" dropdown.
## opts: id -> [이름, 설명]
func id_list(parent: Control, label: String, path: Array, opts: Dictionary, add_text := "추가…") -> void:
	var box := VBoxContainer.new()
	parent.add_child(box)
	field_labels[label] = Label.new()       # placeholder so errors can mark the add row
	var cur: Array = EdJson.get_at(rec, path, [])
	for i in cur.size():
		var id := String(cur[i])
		var h := HBoxContainer.new()
		var n := Label.new()
		var o: Array = opts.get(id, ["%s (알 수 없음)" % id, ""])
		n.text = "• %s" % o[0]
		n.custom_minimum_size.x = 190
		if not opts.has(id):
			n.add_theme_color_override("font_color", ERR_COL)
		h.add_child(n)
		var d := Label.new()
		d.text = String(o[1])
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.modulate = DIM
		h.add_child(d)
		var x := Button.new()
		x.text = "×"
		x.tooltip_text = "빼기"
		var idx := i
		x.pressed.connect(func(): edit("", func(): (EdJson.get_at(rec, path) as Array).remove_at(idx), true))
		h.add_child(x)
		box.add_child(h)
	var add := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	add.add_child(l)
	field_labels[label] = l
	var ob := OptionButton.new()
	ob.add_item(add_text)
	ob.set_item_metadata(0, "")
	for id in opts:
		if not cur.has(id):
			ob.add_item("%s — %s" % [opts[id][0], String(opts[id][1]).left(48)])
			ob.set_item_metadata(ob.item_count - 1, id)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.item_selected.connect(func(i):
		var nid := String(ob.get_item_metadata(i))
		if nid != "":
			edit("", func():
				if EdJson.get_at(rec, path) == null:
					EdJson.set_at(rec, path, [])
				(EdJson.get_at(rec, path) as Array).append(nid), true))
	add.add_child(ob)
	box.add_child(add)


## Dict id -> params (병종 능력 등): rows [이름 · params JSON ×] + description, and an add dropdown.
## opts: id -> [이름, 설명, 기본 params]
func dict_rows(parent: Control, label: String, path: Array, opts: Dictionary, allow_null := false) -> void:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var cur: Variant = EdJson.get_at(rec, path, {})
	if not (cur is Dictionary):
		cur = {}
	for id in cur:
		var o: Array = opts.get(id, ["%s (알 수 없음)" % id, "", {}])
		var g := GridContainer.new()
		g.columns = 3
		var key := "%s %s" % [label, o[0]]
		var e := LineEdit.new()
		e.text = EdJson.short(cur[id])
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pid: String = id
		e.text_changed.connect(func(s):
			var r := EdJson.try_parse(s)
			var v: Variant = r[1]
			if not r[0] or (v == null and not allow_null) or (v != null and not (v is Dictionary)):
				json_errors[key] = "파라미터는 {…}%s" % (" 또는 null" if allow_null else "")
				_revalidate()
				return
			json_errors.erase(key)
			set_path(path + [pid], v))
		var n := Label.new()
		n.text = "%s  %s" % [o[0], id]
		n.custom_minimum_size.x = 190
		n.tooltip_text = String(o[1])
		field_labels[key] = n
		if not opts.has(id):
			n.add_theme_color_override("font_color", ERR_COL)
		g.add_child(n)
		g.add_child(e)
		var x := Button.new()
		x.text = "×"
		x.pressed.connect(func(): erase_path(path + [pid]))
		g.add_child(x)
		box.add_child(g)
		if String(o[1]) != "":
			var d := note(box, "    " + String(o[1]))
			d.add_theme_font_size_override("font_size", 13)
	var add := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	add.add_child(l)
	field_labels[label] = l
	var ob := OptionButton.new()
	ob.add_item("추가…")
	ob.set_item_metadata(0, "")
	for id in opts:
		if not (cur as Dictionary).has(id):
			ob.add_item("%s  %s" % [opts[id][0], id])
			ob.set_item_metadata(ob.item_count - 1, id)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.item_selected.connect(func(i):
		var nid := String(ob.get_item_metadata(i))
		if nid != "":
			var dv: Variant = opts[nid][2] if (opts[nid] as Array).size() > 2 else {}
			set_path(path + [nid], dv.duplicate(true) if dv is Dictionary else {}, true))
	add.add_child(ob)
	box.add_child(add)


## Dict key -> number rows (위력·날씨·보너스): [키 · 값 ×] + add dropdown of known keys (or free key).
## keys: [[key, 이름], ...]; is_int(key) decides int vs float.
func num_rows(parent: Control, label: String, path: Array, keys: Array, int_keys: Array = [], free_key := false) -> void:
	var box := GridContainer.new()
	box.columns = 6
	box.add_theme_constant_override("h_separation", 8)
	parent.add_child(box)
	var cur: Variant = EdJson.get_at(rec, path, {})
	if not (cur is Dictionary):
		cur = {}
	var names := {}
	for k in keys:
		names[k[0]] = k[1]
	for k in cur:
		var key := "%s %s" % [label, names.get(k, k)]
		var e := LineEdit.new()
		e.text = str(cur[k])
		e.custom_minimum_size.x = 70
		var pk: String = k
		var as_int := int_keys.has(pk)
		e.text_changed.connect(func(s):
			s = s.strip_edges()
			if not (s.is_valid_float() or s.is_valid_int()) or (as_int and not s.is_valid_int()):
				json_errors[key] = "숫자가 아님"
				_revalidate()
				return
			json_errors.erase(key)
			set_path(path + [pk], int(s) if as_int else float(s)))
		var n := Label.new()
		n.text = String(names.get(k, k))
		n.tooltip_text = String(k)
		field_labels[key] = n
		box.add_child(n)
		var h := HBoxContainer.new()
		h.add_child(e)
		var x := Button.new()
		x.text = "×"
		x.pressed.connect(func(): erase_path(path + [pk]))
		h.add_child(x)
		box.add_child(h)
	var add := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	add.add_child(l)
	field_labels[label] = l
	var ob := OptionButton.new()
	ob.add_item("추가…")
	ob.set_item_metadata(0, "")
	for k in keys:
		if not (cur as Dictionary).has(k[0]):
			ob.add_item(String(k[1]))
			ob.set_item_metadata(ob.item_count - 1, k[0])
	ob.item_selected.connect(func(i):
		var nk := String(ob.get_item_metadata(i))
		if nk != "":
			set_path(path + [nk], 0 if int_keys.has(nk) else 1.0, true))
	add.add_child(ob)
	if free_key:
		var fk := LineEdit.new()
		fk.placeholder_text = "새 키 (Enter)"
		fk.custom_minimum_size.x = 130
		fk.text_submitted.connect(func(s):
			s = s.strip_edges()
			if s != "" and not (cur as Dictionary).has(s):
				set_path(path + [s], 1.0, true))
		add.add_child(fk)
	parent.add_child(add)


## Keys of rec not shown by the form, as JSON rows (so nothing is hidden or lost).
func extra_keys(parent: Control, path: Array, known: Array) -> void:
	var d: Variant = EdJson.get_at(rec, path, {}) if not path.is_empty() else rec
	if not (d is Dictionary):
		return
	var rest := []
	for k in d:
		if not known.has(k):
			rest.append(k)
	if rest.is_empty():
		return
	var g := section("기타 키 (형식 밖)", parent)
	for k in rest:
		f_json(g, String(k), path + [k])


## Portrait texture for a roster id (assets/portraits/<id>.png), null if none.
func portrait(id: String) -> Texture2D:
	var p := "res://assets/portraits/%s.png" % id
	return load(p) as Texture2D if id != "" and ResourceLoader.exists(p) else null


func art_strip() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	form.add_child(h)
	return h


func pic(parent: Control, tex: Texture2D, size: Vector2, empty_text := "초상 없음") -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.86, 0.82, 0.72)
	sb.border_color = Color(0.5, 0.42, 0.32)
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = size
	if tex:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = size
		p.add_child(t)
	else:
		var l := Label.new()
		l.text = empty_text
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.modulate = DIM
		p.add_child(l)
	parent.add_child(p)
	return p
