class_name MapAIPanel
extends VBoxContainer
## 전투 맵 편집기의 "AI" 탭: 적군 AI (rules.ai — scripts/enemy_ai.gd, docs/적AI.md).
## 시나리오 고정목표, 군단 태세, 그룹(유닛·명령·표적·경유지·발동 조건·다음 명령). 표적·경유지·발동 영역은
## 캔버스에서 끌어 그린다. 유닛마다의 역할(호위·저격…)은 "선택" 탭의 유닛 칸에서 고친다.
## 값 바꾸기는 편집기(ed)의 edit(fn)을 거쳐 실행취소에 들어간다.

const ORDER_NAME := {"army": "군단 태세 따름", "advance": "전진", "guard": "수비 (영역·칸·장수 둘레)", "ambush": "매복 (조건까지 대기)",
	"flank": "우회 (경유지 거쳐)", "reinforce": "지원 (그룹이 맞으면 합류)", "pursue": "추격 (장수)", "hold": "고수 (제자리)",
	"retreat": "후퇴 (영역으로)", "siege": "공성 (성문 칸)", "delay": "지연 (치고 빠지기)", "block": "봉쇄 (도달 저지)"}
const ROLE_NAME := {"": "(없음)", "leader": "지휘", "skirmisher": "유격", "bodyguard": "호위 (of 곁)", "sniper": "저격 (거리 유지)",
	"healer": "치료", "support": "지원"}
const STANCE_NAME := {"attack": "공격", "defend": "방어", "hold_line": "전선 고수", "delay": "지연", "retreat": "후퇴"}

var ed: Node


func _ready() -> void:
	add_theme_constant_override("separation", 6)


func rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var m: MapModel = ed.model
	if m == null:
		return
	var R := m.rules()
	var A: Dictionary = R.get("ai", {}) if R.get("ai") is Dictionary else {}
	var help := Label.new()
	help.text = "적군 AI. 두 층: ① 시나리오 고정목표(비우면 승리·패배 조건에서 읽음) ② 매 적 차례 다시 세우는 전술 — 아래 그룹 명령은 첫 계획이자 힌트, 플래너가 판세에 맞춰 덮어쓴다(잠금 그룹은 그대로). 그룹에 넣지 않은 적은 전투에서 근처끼리 자동으로 묶인다."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.modulate = Color(1, 1, 1, 0.75)
	add_child(help)
	# 군단
	var g := GridContainer.new()
	g.columns = 2
	add_child(g)
	var army: Dictionary = A.get("army", {}) if A.get("army") is Dictionary else {}
	var so := OptionButton.new()
	so.add_item("(지정 안 함 = 공격)")
	for s in MapModel.AI_STANCES:
		so.add_item("%s  %s" % [STANCE_NAME[s], s])
	so.select(MapModel.AI_STANCES.find(String(army.get("stance", ""))) + 1)
	so.item_selected.connect(func(i: int): _edit_army(func(a: Dictionary):
		if i == 0:
			a.erase("stance")
		else:
			a["stance"] = MapModel.AI_STANCES[i - 1]))
	EdCommon.row(g, "군단 태세", so, "그룹 명령이 '군단 태세 따름'인 그룹이 따른다: 공격=전진, 방어=수비, 전선 고수=고수, 지연, 후퇴")
	var at := LineEdit.new()
	at.text = target_text(army.get("target"))
	at.placeholder_text = "(없음) 유닛 id · c,r · c0,r0,c1,r1"
	MapRulesPanel._commit_on(at, func(t: String): _edit_army(func(a: Dictionary): _put(a, "target", parse_target(t))))
	EdCommon.row(g, "군단 표적", at, "방어·후퇴 태세의 집결지 (지킬 장수 id 또는 영역)")
	var lk := CheckBox.new()
	lk.text = "잠금 (플래너가 태세를 바꾸지 않음)"
	lk.button_pressed = bool(army.get("locked", false))
	lk.toggled.connect(func(on: bool): _edit_army(func(a: Dictionary): _put(a, "locked", true if on else null)))
	EdCommon.row(g, "", lk)
	# 고정목표·군단 규칙 (JSON)
	_json_box("시나리오 고정목표 objective (JSON, 비우면 승리·패배 조건에서): kill·protect·block{ids,rect}·breach·hold·deadline",
		A.get("objective", {}), func(v): _edit_ai(func(a: Dictionary): _put(a, "objective", v if v is Dictionary and not v.is_empty() else null)))
	_json_box("군단 규칙 army.when (JSON 목록): [{\"if\": 조건, \"then\": {\"stance\", \"target\", \"groups\": {id: 명령}}}]",
		army.get("when", []), func(v): _edit_army(func(a: Dictionary): _put(a, "when", v if v is Array and not v.is_empty() else null)))
	# 그룹
	var head := HBoxContainer.new()
	var hl := Label.new()
	hl.text = "그룹"
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	var add := Button.new()
	add.text = "+ 그룹"
	add.tooltip_text = "새 그룹 (선택한 적 유닛이 있으면 넣는다)"
	add.pressed.connect(add_group)
	head.add_child(add)
	add_child(head)
	var gs: Array = A.get("groups", []) if A.get("groups") is Array else []
	if gs.is_empty():
		var e := Label.new()
		e.text = "  (그룹 없음 — 모든 적이 자동 그룹)"
		e.modulate = Color(1, 1, 1, 0.6)
		add_child(e)
	for i in gs.size():
		if gs[i] is Dictionary:
			add_child(_group_box(m, i, gs[i]))


func add_group() -> void:
	var m: MapModel = ed.model
	var gi := [-1]
	ed.edit(func():
		gi[0] = m.add_ai_group()
		if ed.sel.get("type") == "unit":
			var u: Dictionary = m.units()[int(ed.sel["index"])]
			if u.get("side") == "enemy":
				m.set_unit_group(String(u["id"]), gi[0]))
	ed.ai_changed()


func _group_box(m: MapModel, i: int, gd: Dictionary) -> Control:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.35)
	sb.border_color = MapCanvas.AI_COL
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_content_margin_all(5)
	pc.add_theme_stylebox_override("panel", sb)
	var g := GridContainer.new()
	g.columns = 2
	pc.add_child(g)
	var top := HBoxContainer.new()
	var id := LineEdit.new()
	id.text = String(gd.get("id", ""))
	id.custom_minimum_size = Vector2(70, 0)
	MapRulesPanel._commit_on(id, func(t: String): _edit_group(i, func(x: Dictionary): x["id"] = t.strip_edges()))
	top.add_child(id)
	var nm := LineEdit.new()
	nm.text = String(gd.get("name", ""))
	nm.placeholder_text = "이름 (예: 화웅 선봉)"
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MapRulesPanel._commit_on(nm, func(t: String): _edit_group(i, func(x: Dictionary): _put(x, "name", t if t.strip_edges() != "" else null)))
	top.add_child(nm)
	var del := Button.new()
	del.text = "삭제"
	del.pressed.connect(func():
		ed.edit(func(): m.delete_ai_group(i))
		ed.ai_changed())
	top.add_child(del)
	EdCommon.row(g, "%d." % (i + 1), top)
	# 유닛
	var uh := HBoxContainer.new()
	var ul := Label.new()
	var names := PackedStringArray()
	for uid in (gd.get("units", []) if gd.get("units") is Array else []):
		var ui := m.unit_index(String(uid))
		names.append(String(m.units()[ui].get("name", uid)) + "(%s)" % uid if ui >= 0 else "?%s" % uid)
	ul.text = ", ".join(names) if not names.is_empty() else "(없음)"
	ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ul.custom_minimum_size = Vector2(150, 0)
	ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uh.add_child(ul)
	var put := Button.new()
	put.text = "+선택"
	put.tooltip_text = "캔버스에서 고른 유닛을 이 그룹에 넣는다 (다른 그룹에서 빠진다)"
	put.pressed.connect(func(): _put_selected(i, true))
	uh.add_child(put)
	var out := Button.new()
	out.text = "-선택"
	out.tooltip_text = "고른 유닛을 이 그룹에서 뺀다"
	out.pressed.connect(func(): _put_selected(i, false))
	uh.add_child(out)
	EdCommon.row(g, "유닛", uh)
	# 명령
	var oo := OptionButton.new()
	for o in MapModel.AI_ORDERS:
		oo.add_item(ORDER_NAME[o])
	oo.select(maxi(MapModel.AI_ORDERS.find(String(gd.get("order", "army"))), 0))
	oo.item_selected.connect(func(j: int): _edit_group(i, func(x: Dictionary): x["order"] = MapModel.AI_ORDERS[j]))
	EdCommon.row(g, "명령", oo)
	for k in [["target", "표적", "유닛·그룹 id, c,r 또는 c0,r0,c1,r1 (수비 영역·추격 장수·지원 그룹·공성 성문·후퇴 영역)"],
			["waypoint", "경유지", "우회(flank) 때 먼저 지날 칸·영역"]]:
		var h := HBoxContainer.new()
		var le := LineEdit.new()
		le.text = target_text(gd.get(k[0]))
		le.placeholder_text = "(없음)"
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MapRulesPanel._commit_on(le, func(t: String): _edit_group(i, func(x: Dictionary): _put(x, k[0], parse_target(t))))
		h.add_child(le)
		var draw := Button.new()
		draw.text = "그리기"
		draw.tooltip_text = "캔버스에서 끌어서 영역(한 칸이면 칸)을 정한다"
		draw.pressed.connect(func(): ed.start_ai_area(i, k[0]))
		h.add_child(draw)
		EdCommon.row(g, k[1], h, k[2])
	var rad := SpinBox.new()
	rad.min_value = -1
	rad.max_value = 12
	rad.value = int(gd.get("radius", -1))
	rad.tooltip_text = "-1 = 기본 (장수·칸 2, 영역 1)"
	rad.value_changed.connect(func(v: float): _edit_group(i, func(x: Dictionary): _put(x, "radius", int(v) if int(v) >= 0 else null)))
	EdCommon.row(g, "수비 반경", rad, "-1 = 기본")
	# 발동 조건 (첫 키 하나 — 더 복잡한 조건은 맵 JSON에서)
	var tr := MapModel.ai_trigger(gd)
	var th := HBoxContainer.new()
	var to := OptionButton.new()
	for t in MapModel.AI_TRIGGERS:
		to.add_item(MapModel.AI_TRIGGER_NAME[t])
	var complex: bool = gd.get("trigger") != null and not (gd.get("trigger") is Dictionary and (gd["trigger"] as Dictionary).size() <= 1)
	to.select(maxi(MapModel.AI_TRIGGERS.find(String(tr[0])), 0))
	to.disabled = complex
	th.add_child(to)
	var tv := LineEdit.new()
	tv.text = "(복합 조건 — JSON)" if complex else ("" if tr[1] == null else (target_text(tr[1]) if tr[1] is Array else str(tr[1])))
	tv.editable = not complex
	tv.placeholder_text = "값"
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(tv)
	var apply_tr := func():
		var k: String = MapModel.AI_TRIGGERS[to.selected]
		_edit_group(i, func(x: Dictionary):
			if k == "":
				x.erase("trigger")
			else:
				x["trigger"] = {k: _trigger_value(k, tv.text)})
	to.item_selected.connect(func(_j: int): apply_tr.call())
	MapRulesPanel._commit_on(tv, func(_t: String): apply_tr.call())
	var tdraw := Button.new()
	tdraw.text = "그리기"
	tdraw.tooltip_text = "'아군이 영역에' 조건의 영역을 캔버스에서 끈다"
	tdraw.disabled = complex
	tdraw.pressed.connect(func(): ed.start_ai_area(i, "trigger"))
	th.add_child(tdraw)
	EdCommon.row(g, "발동 조건", th, "이 조건이 되면 '다음 명령'으로 바뀐다 (매복은 조건이 없으면 아군이 3칸 안에 오거나 공격받을 때)")
	var tn := OptionButton.new()
	tn.add_item("(없음 = 전진)")
	for o in MapModel.AI_ORDERS:
		tn.add_item(ORDER_NAME[o])
	var then: Variant = gd.get("then")
	if then is Dictionary:
		tn.add_item("(사용자 정의: %s)" % JSON.stringify(then).left(40))
		tn.select(tn.item_count - 1)
	else:
		tn.select(MapModel.AI_ORDERS.find(String(then)) + 1 if then is String else 0)
	tn.item_selected.connect(func(j: int):
		if j > MapModel.AI_ORDERS.size():
			return
		_edit_group(i, func(x: Dictionary): _put(x, "then", MapModel.AI_ORDERS[j - 1] if j > 0 else null)))
	EdCommon.row(g, "다음 명령", tn)
	var lk := CheckBox.new()
	lk.text = "잠금 (플래너가 덮어쓰지 않음)"
	lk.button_pressed = bool(gd.get("locked", false))
	lk.toggled.connect(func(on: bool): _edit_group(i, func(x: Dictionary): _put(x, "locked", true if on else null)))
	EdCommon.row(g, "", lk)
	# 지형 전술 (scripts/ai_ground.gd): 기본은 켜짐, 끌 때만 false 를 적는다
	for t in [["lure", "도하 유인·합공을 쓴다"], ["sortie", "성문 출격을 쓴다"]]:
		var cb := CheckBox.new()
		cb.text = t[1]
		cb.button_pressed = bool(gd.get(t[0], true))
		cb.toggled.connect(func(on: bool): _edit_group(i, func(x: Dictionary): _put(x, t[0], null if on else false)))
		EdCommon.row(g, "", cb)
	return pc


func _put_selected(gi: int, on: bool) -> void:
	if ed.sel.get("type") != "unit":
		ed.flash("먼저 캔버스에서 적 유닛을 고른다", true)
		return
	var m: MapModel = ed.model
	var u: Dictionary = m.units()[int(ed.sel["index"])]
	var id := String(u.get("id", ""))
	if on and u.get("side") != "enemy":
		ed.flash("적군 유닛만 그룹에 넣는다", true)
		return
	ed.edit(func():
		if on:
			m.set_unit_group(id, gi)
		elif m.group_of_unit(id) == gi:
			m.set_unit_group(id, -1))
	ed.ai_changed()


func _json_box(title: String, v: Variant, fn: Callable) -> void:
	var l := Label.new()
	l.text = title
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(l)
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(0, 54)
	te.text = JSON.stringify(v) if not (v is Dictionary and v.is_empty()) and not (v is Array and v.is_empty()) else ""
	te.placeholder_text = "(비어 있음)"
	add_child(te)
	var ap := Button.new()
	ap.text = "적용"
	ap.pressed.connect(func():
		if te.text.strip_edges() == "":
			fn.call(null)
			return
		var j := JSON.new()
		if j.parse(te.text) != OK:
			ed.flash("JSON 오류 (%d행) %s" % [j.get_error_line(), j.get_error_message()], true)
			return
		fn.call(MapModel.normalize(j.data)))
	add_child(ap)


func _edit_ai(fn: Callable) -> void:
	var m: MapModel = ed.model
	ed.edit(func():
		fn.call(m.ai())
		if m.ai().is_empty():
			m.rules().erase("ai"))
	ed.ai_changed()


func _edit_army(fn: Callable) -> void:
	_edit_ai(func(a: Dictionary):
		if not a.get("army") is Dictionary:
			a["army"] = {}
		fn.call(a["army"])
		if a["army"].is_empty():
			a.erase("army"))


func _edit_group(i: int, fn: Callable) -> void:
	var m: MapModel = ed.model
	ed.edit(func():
		if i < m.ai_groups().size():
			fn.call(m.ai_groups()[i]))
	ed.ai_changed()


static func _put(d: Dictionary, k: String, v: Variant) -> void:
	if v == null:
		d.erase(k)
	else:
		d[k] = v


static func _trigger_value(k: String, t: String) -> Variant:
	t = t.strip_edges()
	match k:
		"turn", "player_near":
			return maxi(int(t), 1) if t.is_valid_int() else 3
		"group_hp_below", "army_hp_below":
			return clampf(float(t), 0.05, 1.0) if t.is_valid_float() else 0.5
		"attacked", "wind":
			return true
		"player_in_rect", "gate_broken":
			var v: Variant = parse_target(t)
			return v if v is Array else ([0, 0, 2, 2] if k == "player_in_rect" else [0, 0])
		"unit_dead":
			return t
	return t


## "" → null, "c,r" → [c, r], "c0,r0,c1,r1" → [..], 그 밖 → 유닛·그룹 id
static func parse_target(t: String) -> Variant:
	t = t.strip_edges()
	if t == "":
		return null
	var p := t.replace(" ", "").split(",")
	if p.size() in [2, 4] and Array(p).all(func(x): return String(x).is_valid_int()):
		return Array(p).map(func(x): return int(x))
	return t


static func target_text(v: Variant) -> String:
	if v == null:
		return ""
	if v is Array:
		return ",".join(PackedStringArray(v.map(func(x): return str(int(x)))))
	return String(v)
