class_name StorySkip
extends CanvasLayer
## 이야기 건너뛰기 단추 (오른쪽 위, 만화·삽화보다 위). 만화 뷰어들은 _input 에서 클릭을 먼저 먹으므로
## over(e) 로 이 단추 위의 클릭인지 보고 비켜 준다.
## 쓰는 법: var s := StorySkip.open(host, "이야기 건너뛰기 ≫ (S)", func(): …) … s.queue_free()

static var current: StorySkip = null
var button: Button


static func open(host: Node, text: String, on_skip: Callable) -> StorySkip:
	var s := StorySkip.new()
	s.layer = 60
	var b := Button.new()
	b.name = "Skip"
	b.text = text
	b.theme = InkUI.theme()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_stylebox_override("normal", InkUI.box(Color(0.93, 0.89, 0.8, 0.9), InkUI.INK_SOFT, 2, 4, 8))
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.offset_right = -20
	b.offset_top = 62
	b.pressed.connect(on_skip)
	s.button = b
	s.add_child(b)
	host.add_child(s)
	current = s
	return s


static func active() -> bool:
	return is_instance_valid(current) and current.is_inside_tree() and not current.is_queued_for_deletion()


## S 글쇠: 단추를 누른 것과 같다.
static func press() -> void:
	if active():
		current.button.pressed.emit()


## 마우스 사건이 단추 위인가.
static func over(e: InputEvent) -> bool:
	return active() and current.visible and e is InputEventMouse and current.button.get_global_rect().has_point((e as InputEventMouse).position)
