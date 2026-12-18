class_name BattleHud
extends Control
## 전투 화면 UI (battle.gd 가 만들고 refresh() 로 갱신한다).
##   왼쪽 위  턴·날씨·승패 조건 + 아군 명부(누르면 그 장수로)      가운데 위  안내 띠, 그 밑에 전투 예측 창
##   왼쪽 아래 고른 장수와 명령(스킬·계책·대기·무르기·취소)        오른쪽 아래 적 의도·메뉴·턴 종료
##   오른쪽 위 마우스를 올린 부대의 카드 (unit_card.gd)
## 연출: opening() 전투 시작 · phase() 차례 전환 · result() 승패 화면

const PAPER_TXT := Color(0.97, 0.93, 0.84)
const BLUE := Color(0.16, 0.3, 0.5)

var b: Node
var turn_l: Label
var side_l: Label
var info_l: Label
var wind_v: WindView
var goal_l: RichTextLabel
var rows: VBoxContainer
var msg_l: Label
var sel: PanelContainer
var sel_face: TextureRect
var sel_name: Label
var sel_sub: Label
var sel_hp: ProgressBar
var sel_hp_l: Label
var sel_stat: Label
var cmd: HFlowContainer              # 스킬·계책·대기 …
var skills_slot: HBoxContainer       # SkillBar 가 들어온다 (battle_ext.gd)
var tact: HBoxContainer
var wait_b: Button
var back_b: Button
var end_b: Button
var tools: HBoxContainer             # 적 의도·메뉴 (battle_ext.gd 가 단추를 보탠다)
var _row := {}
var _msg_t := 0.0
var _sig := ""


func setup(battle: Node) -> void:
	b = battle
	name = "Hud"
	theme = InkUI.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_status()
	_build_msg()
	_build_selected()
	_build_tools()


# ------------------------------------------------------------------ 왼쪽 위

func _build_status() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", InkUI.paper(12, 0.93))
	p.position = Vector2(16, 14)
	p.custom_minimum_size = Vector2(304, 0)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	turn_l = InkUI.label("", 27)
	turn_l.add_theme_font_override("font", InkUI.serif(700))
	turn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(turn_l)
	side_l = InkUI.label("", 17, PAPER_TXT)
	side_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(side_l)
	info_l = InkUI.label("", 15, InkUI.INK_SOFT)
	info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_l.custom_minimum_size = Vector2(278, 0)
	v.add_child(info_l)
	wind_v = WindView.new()
	wind_v.setup(b.land.wind, b._pivot)
	v.add_child(wind_v)
	goal_l = RichTextLabel.new()
	goal_l.bbcode_enabled = true
	goal_l.fit_content = true
	goal_l.scroll_active = false
	goal_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_l.custom_minimum_size = Vector2(278, 0)
	goal_l.add_theme_font_size_override("normal_font_size", 15)
	goal_l.add_theme_font_size_override("bold_font_size", 15)
	refresh_goal()
	v.add_child(goal_l)
	v.add_child(InkUI.rule())
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	v.add_child(rows)


func refresh_goal() -> void:
	goal_l.text = goal_text(String(b.grid.objective))
	goal_l.tooltip_text = goals(String(b.grid.objective))[2]


## "적을 격파하라 / 유비 퇴각 시 패배 — 복병을 조심하라" → [승리, 패배, 귀띔]
static func goals(objective: String) -> Array[String]:
	var out: Array[String] = ["", "", ""]
	var parts := objective.split(" / ", true, 1)
	out[0] = parts[0].strip_edges()
	if parts.size() > 1:
		var i := parts[1].find("시 패배")
		out[1] = (parts[1].left(i) if i >= 0 else parts[1]).strip_edges()
		if i >= 0:
			out[2] = parts[1].substr(i + 4).strip_edges().trim_prefix("—").trim_prefix("(").trim_suffix(")").strip_edges()
	return out


static func goal_text(objective: String) -> String:
	var g := goals(objective)
	var t := "[color=#a3271c][b]승[/b][/color]  " + g[0]
	if g[1] != "":
		t += "\n[color=#5a4a3a][b]패[/b]  %s[/color]" % g[1]
	return t


func _make_row(u, slim := false) -> Button:
	var r := Button.new()
	r.focus_mode = Control.FOCUS_NONE
	r.custom_minimum_size = Vector2(278, 28 if slim else 38)
	r.tooltip_text = "%s — 누르면 그곳으로" % u.display_name
	for k in ["normal", "hover", "pressed"]:
		var s := InkUI.box(Color(InkUI.PAPER_DARK.r, InkUI.PAPER_DARK.g, InkUI.PAPER_DARK.b, 0.0 if k == "normal" else 0.75), Color(0, 0, 0, 0), 0, 3, 2)
		r.add_theme_stylebox_override(k, s)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 7)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(h)
	h.add_child(InkUI.face(u.display_name, 25 if slim else 34))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var n := InkUI.label(u.display_name, 13 if slim else 15)
	n.name = "N"
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	top.add_child(n)
	var hp := InkUI.label("", 12 if slim else 14, InkUI.INK_SOFT)
	hp.name = "HP"
	top.add_child(hp)
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 4 if slim else 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bar)
	r.pressed.connect(_go_to.bind(u))
	return r


func _go_to(u) -> void:
	if not is_instance_valid(u) or u.hp <= 0 or b.state == b.State.GAME_OVER:
		return
	create_tween().tween_property(b._pivot, "position", Vector3(u.position.x, b._pivot.position.y, u.position.z), 0.35).set_trans(Tween.TRANS_SINE)
	if b._phase_player and not u.acted and b.state in [b.State.PLAYER_SELECT, b.State.PLAYER_MOVE]:
		b._select(u)


# ------------------------------------------------------------------ 안내 띠

func _build_msg() -> void:
	msg_l = InkUI.label("", 20, PAPER_TXT)
	msg_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg_l.anchor_left = 0.5
	msg_l.anchor_right = 0.5
	msg_l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	msg_l.offset_top = 24
	msg_l.modulate.a = 0.0
	add_child(msg_l)
	InkBand.behind(msg_l, Vector2(64, 9), Color(0.1, 0.08, 0.06, 0.8)).ragged = 56.0


func say(t: String) -> void:
	msg_l.text = t
	var w := msg_l.get_minimum_size().x            # 늘 화면 가운데에
	msg_l.offset_left = -w * 0.5
	msg_l.offset_right = w * 0.5
	_msg_t = 3.0 + t.length() * 0.05


func _process(d: float) -> void:
	_msg_t -= d
	var want := 1.0 if _msg_t > 0.0 and msg_l.text != "" else 0.0
	msg_l.modulate.a = move_toward(msg_l.modulate.a, want, d * 4.0)


# ------------------------------------------------------------------ 고른 장수 + 명령

func _build_selected() -> void:
	sel = PanelContainer.new()
	sel.add_theme_stylebox_override("panel", InkUI.paper(12, 0.96))
	sel.anchor_top = 1.0
	sel.anchor_bottom = 1.0
	sel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sel.offset_left = 16
	sel.offset_bottom = -16
	sel.offset_top = -16
	sel.custom_minimum_size = Vector2(640, 0)
	sel.visible = false
	add_child(sel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	sel.add_child(h)
	sel_face = TextureRect.new()
	sel_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sel_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sel_face.custom_minimum_size = Vector2(112, 164)
	sel_face.clip_contents = true
	h.add_child(sel_face)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	sel_name = InkUI.label("", 28)
	sel_name.add_theme_font_override("font", InkUI.serif(700))
	top.add_child(sel_name)
	sel_sub = InkUI.label("", 16, InkUI.INK_SOFT)
	sel_sub.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(sel_sub)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	v.add_child(hb)
	sel_hp = ProgressBar.new()
	sel_hp.show_percentage = false
	sel_hp.custom_minimum_size = Vector2(220, 12)
	sel_hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(sel_hp)
	sel_hp_l = InkUI.label("", 16)
	hb.add_child(sel_hp_l)
	sel_stat = InkUI.label("", 16, InkUI.INK_SOFT)
	hb.add_child(sel_stat)
	v.add_child(InkUI.rule())
	cmd = HFlowContainer.new()
	cmd.add_theme_constant_override("h_separation", 6)
	cmd.add_theme_constant_override("v_separation", 6)
	cmd.custom_minimum_size = Vector2(490, 0)
	v.add_child(cmd)
	skills_slot = HBoxContainer.new()
	cmd.add_child(skills_slot)
	tact = HBoxContainer.new()
	tact.add_theme_constant_override("separation", 6)
	cmd.add_child(tact)
	wait_b = button("대기", func(): b._on_wait())
	wait_b.tooltip_text = "이 자리에서 차례를 마친다"
	cmd.add_child(wait_b)
	back_b = button("취소 (우클릭)", func(): b._cancel())
	cmd.add_child(back_b)


static func button(text: String, cb: Callable, w := 0) -> Button:
	var x := Button.new()
	x.text = text
	x.focus_mode = Control.FOCUS_NONE
	x.custom_minimum_size = Vector2(w, 40)
	x.add_theme_font_size_override("font_size", 17)
	if cb.is_valid():
		x.pressed.connect(cb)
	return x


func _tactic_buttons(u) -> void:
	for c in tact.get_children():
		c.queue_free()
	for k in u.tactics:
		var kind := String(k)
		var used: bool = kind in b.ONCE and u.has_meta("used_" + kind)
		var x := button(String(b.TACTIC_NAME.get(kind, kind)) + (" (씀)" if used else ""), func(): b._aim_tactic(kind))
		var col: Color = b.TACTIC_COL.get(kind, InkUI.INK)
		x.add_theme_color_override("font_color", Color(col.r, col.g, col.b).darkened(0.35))
		x.tooltip_text = "계책 (숫자키 %d)" % (b.TACTICS.find(kind) + 1)
		x.disabled = used
		tact.add_child(x)
	tact.visible = not u.tactics.is_empty()


# ------------------------------------------------------------------ 오른쪽 아래

func _build_tools() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.anchor_left = 1.0
	v.anchor_right = 1.0
	v.anchor_top = 1.0
	v.anchor_bottom = 1.0
	v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_right = -16
	v.offset_bottom = -16
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	tools = HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_END
	tools.add_theme_constant_override("separation", 6)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tools)
	tools.add_child(button("메뉴 (Esc)", func(): open_menu()))
	end_b = button("턴 종료", func(): b._end_player_turn(), 250)
	end_b.custom_minimum_size.y = 60
	end_b.add_theme_font_size_override("font_size", 25)
	InkUI.seal(end_b)
	v.add_child(end_b)


func open_menu() -> void:
	if b.state == b.State.GAME_OVER:
		return
	var cpn := b.get_node_or_null("/root/Campaign")
	var in_c: bool = cpn != null and cpn.active
	var items: Array = [["계속하기", Callable(), false],
		["전투 다시 시작", func(): InkWipe.go(get_tree(), b.scene_file_path, b.grid.map_name), true]]
	if in_c:
		items.append(["지도로 물러나기", func():
			cpn.battle_map = ""
			InkWipe.go(get_tree(), cpn.WORLD_SCENE), true])
	items.append(["타이틀로", func():
		if cpn:
			cpn.leave()
		InkWipe.go(get_tree(), "res://scenes/title.tscn"), true])
	GameMenu.open(b, "전투 · %s" % Difficulty.label(), items, [
		["왼쪽 클릭", "장수 고르기 · 이동 · 공격"], ["오른쪽 클릭", "취소"], ["Q · E", "시점 돌리기"],
		["휠", "확대 · 축소"], ["W A S D", "화면 옮기기"], ["Shift + 1~3", "스킬"], ["1 ~ 8", "계책 (책사)"],
		["Z", "이동 무르기"], ["I", "적 의도 보기"], ["T", "성벽 투시"]])


# ------------------------------------------------------------------ 갱신

func refresh() -> void:
	var mine: bool = b.state != b.State.BUSY or b._phase_player
	turn_l.text = "제 %d 턴" % b.turn
	side_l.text = "아군 차례" if mine else "적군 차례"
	side_l.add_theme_stylebox_override("normal", InkUI.box(BLUE if mine else InkUI.RED, Color(0, 0, 0, 0), 0, 3, 5))
	var bits: Array[String] = []
	if b.turn_limit > 0:
		bits.append("남은 턴 %d" % maxi(b.turn_limit - b.turn + 1, 0))
	if b._nature:
		bits.append(String(b._nature.label()))
	var wt := int(b.grid.rules.get("wind_turn", 0))
	if wt > 0:
		if not b.land.wind_on:
			bits.append("동남풍 %d턴에" % wt)
	wind_v.refresh()
	info_l.text = " · ".join(bits)
	info_l.visible = not bits.is_empty()
	info_l.add_theme_color_override("font_color", InkUI.RED if b.turn_limit > 0 and b.turn_limit - b.turn < 3 else InkUI.INK_SOFT)
	var left := 0
	for u in b.units:
		if u.side != "player":
			continue
		if not _row.has(u):
			_row[u] = _make_row(u, b.units.filter(func(x): return x.side == "player").size() > 9)
			rows.add_child(_row[u])
		var r: Button = _row[u]
		(r.find_child("HP", true, false) as Label).text = "%d" % u.hp if u.hp > 0 else "퇴각"
		var bar := r.find_child("Bar", true, false) as ProgressBar
		bar.max_value = u.max_hp
		bar.value = u.hp
		bar.add_theme_stylebox_override("fill", InkUI.box(hp_color(u), Color(0, 0, 0, 0), 0, 2, 0))
		r.modulate = Color(1, 1, 1, 0.38) if u.hp <= 0 else (Color(1, 1, 1, 0.6) if u.acted else Color.WHITE)
		if u.hp > 0 and not u.acted:
			left += 1
	end_b.disabled = b.state != b.State.PLAYER_SELECT
	end_b.text = "턴 종료" + ("  (남은 부대 %d)" % left if left > 0 and mine else "")
	_refresh_selected()


static func hp_color(u) -> Color:
	var f := float(u.hp) / maxf(1.0, float(u.max_hp))
	return Color(0.7, 0.16, 0.1) if f < 0.3 else (Color(0.74, 0.5, 0.14) if f < 0.6 else Color(0.27, 0.45, 0.27))


func _refresh_selected() -> void:
	var u = b.selected
	sel.visible = u != null and b.state in [b.State.PLAYER_MOVE, b.State.PLAYER_ACTION]
	if not sel.visible:
		return
	var t: Texture2D = Portraits.for_name(u.display_name)
	sel_face.texture = t
	sel_face.visible = t != null
	sel_name.text = u.display_name
	sel_sub.text = ("장수 Lv %d · " % int(u.get_meta("glv", 1)) if u.general else "") + String(TroopRules.level_info(u.troop, TroopRules.level_of(u)).get("name", ""))
	sel_hp.max_value = u.max_hp
	sel_hp.value = u.hp
	sel_hp.add_theme_stylebox_override("fill", InkUI.box(hp_color(u), Color(0, 0, 0, 0), 0, 2, 0))
	sel_hp_l.text = "%d / %d" % [u.hp, u.max_hp]
	sel_stat.text = "   공격 %d · 이동 %d · 사거리 %d" % [u.atk, b._move_of(u), b._range_of(u, u.cell)]
	wait_b.visible = b.state == b.State.PLAYER_ACTION
	var sig := "%s|%s" % [u.id, u.tactics.map(func(k): return u.has_meta("used_" + String(k)))]
	if sig != _sig:
		_sig = sig
		_tactic_buttons(u)
	sel.reset_size()


# ------------------------------------------------------------------ 연출

static func fancy() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	for a in OS.get_cmdline_user_args():
		if a.trim_prefix("--").get_slice("=", 0) in InkWipe.DIRECT + ["tactic", "sim", "disaster", "burn", "event"]:
			return false
	return true


func _overlay(dim: float, stop := false) -> Control:
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP if stop else Control.MOUSE_FILTER_IGNORE
	var d := ColorRect.new()
	d.color = Color(0.07, 0.055, 0.045, dim)
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(d)
	add_child(o)
	return o


func _big(o: Control, text: String, px: int, y: float, col := PAPER_TXT, weight := 800) -> Label:
	var l := InkUI.label(text, px, col)
	l.add_theme_font_override("font", InkUI.serif(weight))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.grow_vertical = Control.GROW_DIRECTION_BOTH
	o.add_child(l)
	return l


## 전투 시작: 전장 이름과 승패 조건. 누르면 바로 걷힌다.
func opening() -> void:
	if not fancy():
		return
	Sfx.play("opening")
	var o := _overlay(0.5, true)
	var t := _big(o, String(b.grid.map_name), 76, 0.4)
	InkBand.behind(t, Vector2(-160, 26)).ragged = 220.0
	var gs := goals(String(b.grid.objective))
	var g := _big(o, gs[0], 27, 0.56, PAPER_TXT, 600)
	InkBand.behind(g, Vector2(-330, 14), Color(0.1, 0.08, 0.06, 0.78)).ragged = 160.0
	if gs[1] != "":
		var lose := _big(o, "패배 조건 — " + gs[1], 20, 0.63, Color(0.93, 0.7, 0.6), 500)
		InkBand.behind(lose, Vector2(-430, 9), Color(0.1, 0.08, 0.06, 0.72)).ragged = 120.0
	if gs[2] != "":
		_big(o, gs[2], 19, 0.695, Color(0.9, 0.84, 0.7), 600)
	var plan := String(b.get_meta("plan", ""))          # 전역도에서 고른 계책
	if plan != "":
		InkBand.behind(_big(o, "계책 — " + plan, 22, 0.76, Color(0.98, 0.85, 0.5), 700), Vector2(-420, 10), Color(0.1, 0.08, 0.06, 0.72)).ragged = 120.0
	t.modulate.a = 0.0
	g.modulate.a = 0.0
	_frame_army()
	var tw := o.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, 0.35)
	tw.tween_property(g, "modulate:a", 1.0, 0.3)
	tw.tween_interval(2.2)
	tw.tween_property(o, "modulate:a", 0.0, 0.4)
	tw.tween_callback(o.queue_free)
	o.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			o.queue_free())


## 아군 장수 절반 넘게 화면 밖이면 아군 쪽으로 시점을 옮긴다.
func _frame_army() -> void:
	var view := get_viewport().get_visible_rect().grow(-60.0)
	var mine: Array = b.units.filter(func(u): return u.side == "player" and u.hp > 0)
	var mid := Vector3.ZERO
	var seen := 0
	for u in mine:
		mid += u.position
		if not b._cam.is_position_behind(u.position) and view.has_point(b._cam.unproject_position(u.position)):
			seen += 1
	if mine.is_empty() or seen * 2 > mine.size():
		return
	mid /= mine.size()
	var near = mine[0]                                # 흩어진 편성이면 가운데에 가장 가까운 부대로
	for u in mine:
		if u.position.distance_to(mid) < near.position.distance_to(mid):
			near = u
	create_tween().tween_property(b._pivot, "position", Vector3(near.position.x, b._pivot.position.y, near.position.z), 1.2).set_delay(0.6).set_trans(Tween.TRANS_SINE)


## 차례 전환 띠 (기다리지 않는다).
func phase(text: String, sub: String, player: bool) -> void:
	if not fancy():
		return
	Sfx.play("turn_player" if player else "turn_enemy")
	var o := _overlay(0.0)
	var l := _big(o, text, 52, 0.42)
	InkBand.behind(l, Vector2(-90, 16), Color(0.1, 0.16, 0.26, 0.86) if player else Color(0.36, 0.09, 0.06, 0.88)).ragged = 260.0
	if sub != "":
		_big(o, sub, 19, 0.497, InkUI.INK, 700)
	o.modulate.a = 0.0
	o.position.x = -70 if player else 70
	var tw := o.create_tween()
	tw.tween_property(o, "modulate:a", 1.0, 0.16)
	tw.parallel().tween_property(o, "position:x", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.5)
	tw.tween_property(o, "modulate:a", 0.0, 0.25)
	tw.tween_callback(o.queue_free)


## 승패 화면: 결과·전공·성장. 단추를 누르면 on_next(지면 retry 로 다시 도전도).
func result(won: bool, text: String, score, on_next: Callable, on_retry := Callable()) -> void:
	sel.visible = false
	var o := _overlay(0.6, true)
	Sfx.quiet()
	Sfx.sting("victory" if won else "defeat")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size = Vector2(900, 0)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(cc)
	cc.add_child(v)
	var t := InkUI.label("승  리" if won else "패  배", 92, PAPER_TXT)
	t.add_theme_font_override("font", InkUI.serif(900))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkBand.behind(t, Vector2(0, -8), Color(0.58, 0.15, 0.1, 0.95) if won else Color(0.16, 0.16, 0.18, 0.95)).ragged = 200.0
	v.add_child(t)
	var lines := Array(text.split("  ·  "))
	var head := InkUI.label(String(lines.pop_front()).trim_prefix("승리! ").trim_prefix("패배 — "), 24, PAPER_TXT)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(head)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", InkUI.paper(18))
	v.add_child(p)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	p.add_child(pv)
	if score != null:
		pv.add_child(_score_table(score, won))
	for l in lines:
		var el := InkUI.label(String(l).strip_edges(), 18, InkUI.RED)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pv.add_child(el)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	v.add_child(hb)
	if not won and on_retry.is_valid():
		var rb := button("다시 도전", on_retry, 220)
		rb.custom_minimum_size.y = 58
		rb.add_theme_font_size_override("font_size", 23)
		InkUI.seal(rb)
		hb.add_child(rb)
	var nb := button("계속" if won or not on_retry.is_valid() else "지도로", on_next, 220)
	nb.custom_minimum_size.y = 58
	nb.add_theme_font_size_override("font_size", 23)
	if won:
		InkUI.seal(nb)
	hb.add_child(nb)
	o.modulate.a = 0.0
	o.create_tween().tween_property(o, "modulate:a", 1.0, 0.45)


func _score_table(score, won: bool) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	var top: Array = score.board("player" if won else "enemy")      # 이긴 쪽에서 으뜸
	var m: Dictionary = top[0] if not top.is_empty() else score.mvp()
	if not m.is_empty():
		var mv := VBoxContainer.new()
		mv.custom_minimum_size = Vector2(170, 0)
		mv.add_theme_constant_override("separation", 3)
		h.add_child(mv)
		var cap := InkUI.label("으뜸 전공", 17, InkUI.RED)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mv.add_child(cap)
		var t: Texture2D = Portraits.for_name(String(m["name"]))
		if t:
			var f := TextureRect.new()
			f.texture = t
			f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			f.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			f.custom_minimum_size = Vector2(150, 196)
			mv.add_child(f)
		var n := InkUI.label(String(m["name"]), 24)
		n.add_theme_font_override("font", InkUI.serif(700))
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mv.add_child(n)
		var s := InkUI.label("%s · %d점" % ["아군" if m["side"] == "player" else "적군", int(score.total(m))], 15, InkUI.INK_SOFT)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mv.add_child(s)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 7)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(g)
	for side in ["player", "enemy"]:
		var list: Array = score.board(side).slice(0, 5 if side == "player" else 3)
		if list.is_empty():
			continue
		var i := 0
		for c in ["아군" if side == "player" else "적군", "격파", "도움", "준 피해", "계책", "전공"]:
			var hl := InkUI.label(c, 15, (BLUE if side == "player" else InkUI.RED) if i == 0 else InkUI.INK_SOFT)
			hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			g.add_child(hl)
			i += 1
		for r in list:
			var nh := HBoxContainer.new()
			nh.add_theme_constant_override("separation", 8)
			nh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nh.add_child(InkUI.face(String(r["name"]), 30))
			nh.add_child(InkUI.label(String(r["name"]), 18))
			g.add_child(nh)
			for x in [r["k"], r["a"], int(r["dealt"]), int(r["tac"]), int(score.total(r))]:
				var xl := InkUI.label(str(x), 18)
				xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				g.add_child(xl)
	return h
