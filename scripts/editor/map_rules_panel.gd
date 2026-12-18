class_name MapRulesPanel
extends VBoxContainer
## 전투 맵 편집기의 "규칙" 탭: 목표 문구, 제한 턴, 날씨·시간, 승리/패배 조건 목록, 그 밖의 규칙(JSON).
## 값 바꾸기는 편집기(ed)의 edit(fn)을 거쳐 실행취소에 들어간다. 조건의 영역(rect)은 캔버스에서 그리거나 끌어 바꾼다.

const TIME_NAME := {"dawn": "새벽", "day": "낮", "dusk": "황혼", "night": "밤"}
const KNOWN := ["win", "lose", "turn_limit", "weather", "time", "timeout_text", "win_text", "commander", "enemy_gear"]

var ed: Node
var _extra: TextEdit
var _box: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 6)


## 맵이 바뀌거나 실행취소 뒤 전체를 다시 만든다
func rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var m: MapModel = ed.model
	if m == null:
		return
	var R := m.rules()
	var g := GridContainer.new()
	g.columns = 2
	add_child(g)
	# 목표 문구 (맵 최상위 "objective")
	var obj := LineEdit.new()
	obj.text = String(m.data.get("objective", ""))
	obj.placeholder_text = "전투 시작 때 보이는 목표 문구"
	_commit_on(obj, func(t: String): ed.edit(func(): m.data["objective"] = t))
	EdCommon.row(g, "목표", obj)
	var tl := SpinBox.new()
	tl.max_value = 99
	tl.value = int(R.get("turn_limit", 0))
	tl.tooltip_text = "0 = 제한 없음"
	tl.value_changed.connect(func(v: float): ed.edit(func():
		if int(v) == 0 and not R.has("turn_limit"):
			return
		R["turn_limit"] = int(v)))
	EdCommon.row(g, "제한 턴", tl, "0 = 제한 없음")
	var eg := OptionButton.new()
	for t in ["(난이도대로)", "0 장비 없음", "1 일반", "2 양품", "3 명품"]:
		eg.add_item(t)
	eg.select(clampi(int(R.get("enemy_gear", -1)) + 1, 0, 4))
	eg.item_selected.connect(func(i: int): ed.edit(func():
		if i == 0:
			R.erase("enemy_gear")
		else:
			R["enemy_gear"] = i - 1))
	EdCommon.row(g, "적 장비", eg, "적 장수가 드는 범용 장비 등급. 두목은 하나 위, 이름 없는 부대는 하나 아래(무기·방어구만). 입문 −1, 명장 +1")
	var to := LineEdit.new()
	to.text = String(R.get("timeout_text", ""))
	to.placeholder_text = "(기본: 시간 초과 — 적 원군이 도착해 작전 실패)"
	_commit_on(to, func(t: String): ed.edit(func(): _set_or_erase(R, "timeout_text", t)))
	EdCommon.row(g, "시간 초과 문구", to)
	var wo := OptionButton.new()
	wo.add_item("(지정 안 함 = 맑음)")
	for w in MapModel.WEATHERS:
		wo.add_item("%s  %s" % [Nature.WEATHER_NAME.get(w, w), w])
	var wi := MapModel.WEATHERS.find(String(R.get("weather", "")))
	wo.select(wi + 1 if R.has("weather") and wi >= 0 else 0)
	wo.item_selected.connect(func(i: int): ed.edit(func():
		if i == 0:
			R.erase("weather")
		else:
			R["weather"] = MapModel.WEATHERS[i - 1]))
	EdCommon.row(g, "날씨", wo)
	# 시간 {start, cycle, per_phase}
	var T: Dictionary = R.get("time", {}) if R.get("time") is Dictionary else {}
	var th := HBoxContainer.new()
	var ts := OptionButton.new()
	ts.add_item("(없음 = 낮)")
	for p in MapModel.PHASES:
		ts.add_item(TIME_NAME[p])
	var pi := MapModel.PHASES.find(String(T.get("start", "")))
	ts.select(pi + 1 if pi >= 0 else 0)
	var cyc := CheckBox.new()
	cyc.text = "흐름"
	cyc.tooltip_text = "N턴마다 다음 때로 (새벽→낮→황혼→밤)"
	cyc.button_pressed = bool(T.get("cycle", false))
	var pp := SpinBox.new()
	pp.min_value = 1
	pp.max_value = 12
	pp.value = int(T.get("per_phase", 2))
	pp.tooltip_text = "한 때가 이어지는 턴 수"
	th.add_child(ts)
	th.add_child(cyc)
	th.add_child(pp)
	var apply_time := func():
		ed.edit(func():
			if ts.selected == 0 and not cyc.button_pressed:
				R.erase("time")
				return
			var t2: Dictionary = R.get("time", {}) if R.get("time") is Dictionary else {}
			if ts.selected > 0:
				t2["start"] = MapModel.PHASES[ts.selected - 1]
			else:
				t2.erase("start")
			t2["cycle"] = cyc.button_pressed
			if cyc.button_pressed or t2.has("per_phase"):
				t2["per_phase"] = int(pp.value)
			R["time"] = t2)
	ts.item_selected.connect(func(_i: int): apply_time.call())
	cyc.toggled.connect(func(_b: bool): apply_time.call())
	pp.value_changed.connect(func(_v: float): apply_time.call())
	EdCommon.row(g, "시작 때", th)
	_list_section(m, "win", "승리 조건 (하나라도 이루면 승리)", "비어 있으면 기본: 두목 격파 또는 적 전멸")
	_list_section(m, "lose", "패배 조건 (하나라도 걸리면 패배)", "비어 있으면 기본: commander(%s) 사망" % R.get("commander", "caocao"))
	# 그 밖의 규칙 (disasters, weather_plan …) — JSON으로
	var hl := Label.new()
	hl.text = "그 밖의 규칙 (JSON: disasters, weather_plan, weather_random, gate_bonus, wind, wind_turn …)"
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hl)
	_extra = TextEdit.new()
	_extra.custom_minimum_size = Vector2(0, 150)
	var extra := {}
	for k in R:
		if not k in KNOWN:
			extra[k] = R[k]
	_extra.text = JSON.stringify(extra, "  ", false) if not extra.is_empty() else "{}"
	add_child(_extra)
	var ap := Button.new()
	ap.text = "그 밖의 규칙 적용"
	ap.pressed.connect(_apply_extra)
	add_child(ap)


func _list_section(m: MapModel, key: String, title: String, hint: String) -> void:
	var R := m.rules()
	var head := HBoxContainer.new()
	var hl := Label.new()
	hl.text = title
	hl.add_theme_color_override("font_color", MapCanvas.WIN_COL.darkened(0.3) if key == "win" else MapCanvas.LOSE_COL.darkened(0.2))
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	var add := MenuButton.new()
	add.text = "+ 추가"
	add.flat = false
	var types: Array = MapModel.WIN_TYPES if key == "win" else MapModel.LOSE_TYPES
	for t in types:
		add.get_popup().add_item(MapModel.COND_NAME[t])
	add.get_popup().index_pressed.connect(func(i: int):
		ed.edit(func():
			var cond := {}
			m.set_condition_type(cond, types[i])
			m.conditions(key).append(cond))
		ed.rules_changed())
	head.add_child(add)
	add_child(head)
	var list: Array = R.get(key, []) if R.get(key) is Array else []
	if list.is_empty():
		var e := Label.new()
		e.text = "  " + hint
		e.modulate = Color(1, 1, 1, 0.6)
		add_child(e)
	for i in list.size():
		if list[i] is Dictionary:
			add_child(_cond_box(m, key, i, list[i], types))


func _cond_box(m: MapModel, key: String, i: int, cond: Dictionary, types: Array) -> Control:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.35)
	sb.border_color = MapCanvas.WIN_COL if key == "win" else MapCanvas.LOSE_COL
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_content_margin_all(5)
	if ed.sel.get("type") == "rule" and ed.sel.get("key") == key and int(ed.sel.get("index", -1)) == i:
		sb.bg_color = Color(1, 0.92, 0.5, 0.5)
	pc.add_theme_stylebox_override("panel", sb)
	var g := GridContainer.new()
	g.columns = 2
	pc.add_child(g)
	var t := String(cond.get("type", ""))
	var top := HBoxContainer.new()
	var to := OptionButton.new()
	for tt in types:
		to.add_item(MapModel.COND_NAME[tt])
	to.select(maxi(types.find(t), 0))
	to.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to.item_selected.connect(func(j: int):
		ed.edit(func(): m.set_condition_type(cond, types[j]))
		ed.rules_changed())
	top.add_child(to)
	var del := Button.new()
	del.text = "삭제"
	del.pressed.connect(func():
		ed.edit(func():
			m.conditions(key).remove_at(i)
			if m.conditions(key).is_empty():
				m.rules().erase(key))
		ed.select({})
		ed.rules_changed())
	top.add_child(del)
	EdCommon.row(g, "%d." % (i + 1), top)
	if t in ["defeat", "reach", "dead"]:
		var ids := LineEdit.new()
		ids.text = ", ".join(PackedStringArray(cond.get("ids", [])))
		ids.placeholder_text = "유닛 id, 쉼표로 (reach는 비우면 아군 누구나)"
		_commit_on(ids, func(s: String): ed.edit(func():
			var a: Array = []
			for p in s.split(",", false):
				if p.strip_edges() != "":
					a.append(p.strip_edges())
			cond["ids"] = a))
		EdCommon.row(g, "장수 id", ids, _ids_hint(m))
	if t in ["reach", "enemy_reach"]:
		var h := HBoxContainer.new()
		var rl := Label.new()
		var r: Array = cond.get("rect", [0, 0, 0, 0])
		rl.text = "(%d,%d)–(%d,%d)" % [int(r[0]), int(r[1]), int(r[2]), int(r[3])]
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(rl)
		var sel := Button.new()
		sel.text = "선택"
		sel.tooltip_text = "캔버스에서 이 영역을 골라 끌어 옮기거나 모서리로 크기 바꾸기"
		sel.pressed.connect(func(): ed.select({"type": "rule", "key": key, "index": i}))
		h.add_child(sel)
		var draw := Button.new()
		draw.text = "다시 그리기"
		draw.tooltip_text = "캔버스에서 끌어서 새 영역 지정"
		draw.pressed.connect(func(): ed.start_area(key, i))
		h.add_child(draw)
		EdCommon.row(g, "영역", h)
	if t == "survive":
		var sp := SpinBox.new()
		sp.min_value = 1
		sp.max_value = 99
		sp.value = int(cond.get("turns", 8))
		sp.value_changed.connect(func(v: float): ed.edit(func(): cond["turns"] = int(v)))
		EdCommon.row(g, "버틸 턴", sp)
	var tx := LineEdit.new()
	tx.text = String(cond.get("text", ""))
	tx.placeholder_text = "결과 문구 (비우면 기본)"
	_commit_on(tx, func(s: String): ed.edit(func(): _set_or_erase(cond, "text", s)))
	EdCommon.row(g, "문구", tx)
	return pc


func _ids_hint(m: MapModel) -> String:
	var a := PackedStringArray()
	for u in m.units():
		if u is Dictionary and a.size() < 60:
			a.append("%s=%s" % [u.get("id", ""), u.get("name", "")])
	return "유닛: " + ", ".join(a)


func _apply_extra() -> void:
	var j := JSON.new()
	if j.parse(_extra.text) != OK or not j.data is Dictionary:
		ed.flash("그 밖의 규칙: JSON 오류 (%d행) %s" % [j.get_error_line(), j.get_error_message()], true)
		return
	var nd: Dictionary = MapModel.normalize(j.data)
	for k in nd:
		if k in KNOWN:
			ed.flash("그 밖의 규칙: '%s'는 위 칸에서 바꾼다" % k, true)
			return
	var m: MapModel = ed.model
	ed.edit(func():
		var R := m.rules()
		for k in R.keys():
			if not k in KNOWN and not nd.has(k):
				R.erase(k)
		for k in nd:
			R[k] = nd[k])
	ed.flash("그 밖의 규칙 적용")


static func _set_or_erase(d: Dictionary, k: String, v: String) -> void:
	if v.strip_edges() == "":
		d.erase(k)
	else:
		d[k] = v


## LineEdit: Enter 또는 포커스를 잃을 때 한 번 적용 (값이 그대로면 아무것도 안 함)
static func _commit_on(le: LineEdit, fn: Callable) -> void:
	le.set_meta("orig", le.text)
	var go := func():
		if le.text != String(le.get_meta("orig")):
			le.set_meta("orig", le.text)
			fn.call(le.text)
	le.text_submitted.connect(func(_t: String): go.call())
	le.focus_exited.connect(go)
