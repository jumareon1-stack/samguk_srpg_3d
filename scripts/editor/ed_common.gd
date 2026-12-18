class_name EdCommon
extends RefCounted
## Shared helpers for the editors (scenes/editor/*): JSON load / atomic save with a .bak, a
## snapshot undo stack and a common look. 편집기는 res://data 를 읽고, 저장은
## ModStore.write_path 가 정한 곳에 한다 (소스 = 프로젝트 파일, 빌드 = 열린 모드 폴더).


static func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		push_error("%s:%d %s" % [path, j.get_error_line(), j.get_error_message()])
		return null
	return j.data


## Write via a temp file and rename; the previous version is kept as <file>.bak.
## Returns "" on success or an error text.
static func write_json(path: String, data: Variant, indent := " ") -> String:
	var text := JSON.stringify(data, indent, false)
	var abs_path := ModStore.write_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var tmp := abs_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "쓰기 실패: %s" % error_string(FileAccess.get_open_error())
	f.store_string(text + "\n")
	f.close()
	if FileAccess.file_exists(abs_path):
		DirAccess.copy_absolute(abs_path, abs_path + ".bak")
		DirAccess.remove_absolute(abs_path)
	var e := DirAccess.rename_absolute(tmp, abs_path)
	if e != OK:
		return "이름 바꾸기 실패: %s" % error_string(e)
	if path.begins_with("res://"):
		ModStore.saved([path])
	return ""


## Deep-copy snapshot undo: push(state) before each change; undo()/redo() return the state to restore.
class History:
	var _past: Array = []
	var _future: Array = []
	var limit := 64

	func push(state: Variant) -> void:
		_past.append(state.duplicate(true) if state is Dictionary or state is Array else state)
		if _past.size() > limit:
			_past.pop_front()
		_future.clear()

	func can_undo() -> bool:
		return not _past.is_empty()

	func can_redo() -> bool:
		return not _future.is_empty()

	func undo(current: Variant) -> Variant:
		if _past.is_empty():
			return null
		_future.append(current.duplicate(true) if current is Dictionary or current is Array else current)
		return _past.pop_back()

	func redo(current: Variant) -> Variant:
		if _future.is_empty():
			return null
		_past.append(current.duplicate(true) if current is Dictionary or current is Array else current)
		return _future.pop_back()

	func clear() -> void:
		_past.clear()
		_future.clear()


const PAPER := Color(0.93, 0.9, 0.82)
const INK := Color(0.16, 0.13, 0.1)
const RED := Color(0.62, 0.2, 0.14)


## Ink-on-paper theme for editor windows (Korean-capable system font).
static func theme() -> Theme:
	var t := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Malgun Gothic", "맑은 고딕", "Noto Sans CJK KR", "sans-serif"])
	t.default_font = f
	t.default_font_size = 15
	var panel := StyleBoxFlat.new()
	panel.bg_color = PAPER
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "PanelContainer", panel)
	for cls in ["Label", "Button", "LineEdit", "OptionButton", "CheckBox", "ItemList", "Tree", "TextEdit", "SpinBox"]:
		t.set_color("font_color", cls, INK)
	return t


## A titled row: [label | control] for form grids.
static func row(grid: GridContainer, label: String, c: Control, tip := "") -> Control:
	var l := Label.new()
	l.text = label
	l.tooltip_text = tip
	grid.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.tooltip_text = tip
	grid.add_child(c)
	return c


## Short message at the bottom bar of an editor (each editor owns one Label for it).
static func flash(status: Label, text: String, err := false) -> void:
	status.text = text
	status.modulate = Color(0.75, 0.15, 0.1) if err else Color(1, 1, 1)
