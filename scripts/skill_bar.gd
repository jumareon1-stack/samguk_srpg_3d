class_name SkillBar
extends HBoxContainer
## 전투 화면의 스킬 막대 (계책 숫자키 옆): 고른 아군 장수가 장착한 액티브 스킬 단추. 누르거나 Shift+1~3 →
## 고를 수 있는 칸(주황)이 보이고, 마우스를 올린 칸의 효과 범위(빨강)가 미리 보인다. 칸을 누르면 SkillFX.cast,
## 우클릭·Esc 취소. 재사용 대기·남은 횟수는 단추에 적힌다. 쓰고 나면 그 장수의 차례가 끝난다.

const COL_TARGET := Color(1.0, 0.62, 0.2, 0.55)
const COL_AREA := Color(0.95, 0.2, 0.15, 0.6)
const ST_MOVE := 1
const ST_ACTION := 2
const ST_BUSY := 3

var b: Node
var aiming := ""
var cells: Array[Vector2i] = []
var _shown_for = null
var _sig := ""
var _hover := Vector2i(-99, -99)


func setup(battle: Node) -> void:
	b = battle
	name = "SkillBar"
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unit():
	var u = b.get("selected")
	if u == null or u.side != "player" or not (b.state in [ST_MOVE, ST_ACTION]):
		return null
	return u


func _process(_d: float) -> void:
	if b == null:
		return
	var u = _unit()
	var acts: Array = SkillDB.actives_of(u) if u != null else []
	var sig := ""
	if u != null:
		sig = "%s|%d|%s|%s" % [u.id, int(b.turn), str(u.get_meta("skill_cd", {})), str(u.get_meta("skill_used", {}))]
	if sig == _sig and u == _shown_for:
		return
	_sig = sig
	_shown_for = u
	for c in get_children():
		c.queue_free()
	if u == null:
		if aiming != "":
			cancel()
		return
	if acts.is_empty():
		return
	var i := 0
	for id in acts:
		i += 1
		var bt := Button.new()
		bt.name = "Skill_" + String(id)
		var rdy := SkillDB.ready_in(u, id, int(b.turn))
		var left := SkillDB.uses_left(u, id)
		var tag := ""
		if left == 0:
			tag = " (다 씀)"
		elif rdy > 0:
			tag = " (%d턴)" % rdy
		elif left > 0:
			tag = " ×%d" % left
		bt.text = "%d %s%s" % [i, SkillDB.name_of(id), tag]
		bt.tooltip_text = SkillDB.line(id) + "\n(Shift+%d)" % i
		bt.disabled = not SkillDB.can_use(u, id, int(b.turn))
		bt.custom_minimum_size = Vector2(104, 40)
		bt.add_theme_font_size_override("font_size", 17)
		bt.add_theme_stylebox_override("normal", InkUI.box(Color(0.98, 0.9, 0.78), InkUI.RED, 2, 4, 8))
		bt.focus_mode = Control.FOCUS_NONE
		bt.pressed.connect(aim.bind(String(id)))
		add_child(bt)
	_preview_aim.call_deferred()


## Screenshot preview: -- --shot=x.png --select=<장수> --skillaim=<skill id>[@x,y] aims it (and hovers x,y).
func _preview_aim() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--skillaim=") and not has_meta("previewed"):
			set_meta("previewed", true)
			var v := a.get_slice("=", 1)
			aim(v.get_slice("@", 0))
			if v.contains("@") and aiming != "":
				var xy := v.get_slice("@", 1).split(",")
				_paint(Vector2i(int(xy[0]), int(xy[1])))


## Start aiming skill id for the selected unit.
func aim(id: String) -> void:
	var u = _unit()
	if u == null or not SkillDB.can_use(u, id, int(b.turn)):
		return
	cells = SkillFX.targets(b, u, id)
	if cells.is_empty():
		b._set_msg("%s — 쓸 곳이 없다" % SkillDB.name_of(id))
		return
	aiming = id
	b.tactic = ""
	_paint(Vector2i(-99, -99))
	b._set_msg("%s — 칸을 고르면 실행 (우클릭 취소)  · %s" % [SkillDB.name_of(id), String(SkillDB.get_s(id).get("description", ""))])


func _paint(hover: Vector2i) -> void:
	var u = _unit()
	if u == null:
		return
	b._clear_highlights()
	b._show_cells(cells, COL_TARGET)
	var panel: ForecastPanel = b.ext.forecast if b.get("ext") != null else null
	if hover in cells:
		b._show_cells(SkillFX.area(b, u, aiming, hover), COL_AREA)
	if panel:
		panel.skill(b, u, aiming if hover in cells else "", hover)


func cancel() -> void:
	aiming = ""
	if b and b.get("ext") != null and b.ext.forecast:
		b.ext.forecast.skill(b, null, "", Vector2i.ZERO)
	cells = []
	if b and b.has_method("_restore_highlights"):
		b._restore_highlights()


func _unhandled_input(e: InputEvent) -> void:
	if b == null:
		return
	if e is InputEventKey and e.pressed and not e.echo and e.shift_pressed and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_3:
		var u = _unit()
		if u != null:
			var acts := SkillDB.actives_of(u)
			var k: int = e.physical_keycode - KEY_1
			if k < acts.size():
				aim(String(acts[k]))
				get_viewport().set_input_as_handled()
		return
	if aiming == "":
		return
	if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
		cancel()
		b._set_msg("스킬 취소")
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion:
		var c = b._pick(e.position)
		var cc: Vector2i = c if c != null else Vector2i(-99, -99)
		if cc != _hover:
			_hover = cc
			_paint(cc)
	elif e is InputEventMouseButton and e.pressed:
		get_viewport().set_input_as_handled()
		if e.button_index == MOUSE_BUTTON_RIGHT:
			cancel()
			b._set_msg("스킬 취소")
		elif e.button_index == MOUSE_BUTTON_LEFT:
			var c = b._pick(e.position)
			if c != null and c in cells:
				fire(c)


## Cast the aimed skill at c and end the unit's turn.
func fire(c: Vector2i) -> void:
	var u = _unit()
	var id := aiming
	aiming = ""
	if b.get("ext") != null and b.ext.forecast:
		b.ext.forecast.skill(b, null, "", Vector2i.ZERO)
	cells = []
	if u == null:
		return
	b.state = ST_BUSY
	b._clear_highlights()
	await SkillFX.cast(b, u, id, c)
	_sig = ""
	if b._check_end():
		return
	b._finish_unit(u)
