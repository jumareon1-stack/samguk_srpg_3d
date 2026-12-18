class_name UnitCard extends RefCounted
## 마우스를 올린 부대의 정보 카드.

const TROOP_NOTE := {
	"spear": "기병에게 강하다", "heavy": "방어가 높고 화살에 강하다", "halberd": "기병에게 특히 강하다",
	"bow": "2칸 밖까지 쏜다. 중보병에게 약하다", "cavalry": "빠르다. 달려가 치면 돌격",
	"horse_bow": "달리며 쏜다", "strategist": "지형 방어를 무시하고 계책을 쓴다", "peasant": "쉽게 무너진다",
}

var unit: BattleUnit
var panel: PanelContainer
var face: TextureRect
var title: Label
var sub: Label
var hp: ProgressBar
var hp_l: Label
var body: RichTextLabel

var battle: Battle


func _init(b: Battle) -> void:
	battle = b


func build(layer: CanvasLayer) -> void:
	panel = PanelContainer.new()
	panel.theme = InkUI.theme()
	panel.add_theme_stylebox_override("panel", InkUI.paper(12, 0.95))
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -390
	panel.offset_right = -16
	panel.offset_top = 14
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	layer.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	vb.add_child(top)
	face = TextureRect.new()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.custom_minimum_size = Vector2(112, 160)
	top.add_child(face)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tv)
	title = InkUI.label("", 28)
	title.add_theme_font_override("font", InkUI.serif(700))
	tv.add_child(title)
	sub = InkUI.label("", 16)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(sub)
	hp_l = InkUI.label("", 17)
	tv.add_child(hp_l)
	hp = ProgressBar.new()
	hp.show_percentage = false
	hp.custom_minimum_size = Vector2(0, 12)
	tv.add_child(hp)
	var ink := InkUI.INK
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.custom_minimum_size = Vector2(350, 0)
	body.add_theme_font_size_override("normal_font_size", 16)
	body.add_theme_font_size_override("bold_font_size", 16)
	body.add_theme_color_override("default_color", ink)
	vb.add_child(body)


func show(u: BattleUnit) -> void:
	if panel == null:
		return
	if u == null or u.hp <= 0:
		panel.visible = false
		unit = null
		return
	unit = u
	panel.visible = true
	var tex: Texture2D = Portraits.for_name(u.display_name)
	face.visible = tex != null
	face.texture = tex
	var army := "아군" if u.side == "player" else "적군"
	var tinfo: Dictionary = TroopBlock.TROOPS.get(u.troop, {})
	title.text = u.display_name
	var fac := Portraits.faction_name(u.display_name)
	sub.text = "%s%s · %s%s%s" % [army, (" · " + fac) if fac != "" else "", String(tinfo.get("name", u.troop)), " 장수" if u.general else " 부대", "  [두목]" if u.is_boss else ""]
	sub.add_theme_color_override("font_color", TroopBlock.ARMY[u.side].darkened(0.1))
	hp.max_value = u.max_hp
	hp.value = u.hp
	hp.add_theme_stylebox_override("fill", InkUI.box(BattleHud.hp_color(u), Color(0, 0, 0, 0), 0, 2, 0))
	hp_l.text = "병력 %d / %d" % [u.hp, u.max_hp]
	var t: Dictionary = battle.grid.tile(u.cell)
	var tt: Dictionary = battle.grid.terrain_types.get(String(t.get("type", "")), {})
	var rb := battle.grid.range_bonus(u.cell)
	var atk_txt := str(u.atk)
	if u.has_meta("rally"):
		atk_txt += " [color=#a06000](고무 +25%%)[/color]"
	var lines: Array[String] = []
	var gi := Portraits.info(u.display_name)
	if gi.get("lead") != null:
		var cells: Array[String] = []
		for pair in [["통솔", "lead"], ["무력", "war"], ["지력", "int"], ["정치", "pol"], ["매력", "cha"]]:
			var v := int(gi[pair[1]])
			var hue := "#b03010" if v >= 90 else ("#a06000" if v >= 75 else ("#333" if v >= 50 else "#888"))
			cells.append("%s [color=%s][b]%d[/b][/color]" % [pair[0], hue, v])
		lines.append("  ".join(cells))
		if String(gi.get("traits", "")) != "":
			lines.append("[color=#5a4a3a][i]%s[/i][/color]" % String(gi["traits"]))
	lines.append("[b]공격[/b] %s    [b]이동[/b] %d    [b]사거리[/b] %d%s" % [atk_txt, u.move, u.attack_range, (" [color=#2a6a2a]+%d[/color]" % rb) if rb > 0 else ""])
	lines.append("[b]지형[/b] %s · 방어 %d%%" % [String(tt.get("name", t.get("type", "?"))), int(round(battle.grid.defense(u.cell) * 100))])
	lines.append(Morale.card_line(u))
	var ttype := TroopRules.troop(u.troop)
	var lvi := TroopRules.level_info(u.troop, TroopRules.level_of(u))
	lines.append("[b]병종[/b] %s(%s) · %d단계 %s (%s) — %s" % [String(ttype.get("name", tinfo.get("name", ""))), String(ttype.get("hanja", "")),
		TroopRules.level_of(u), String(lvi.get("name", "")), TroopRules.exp_text(u), String(TROOP_NOTE.get(u.troop, ttype.get("note", "")))])
	var gid := String(u.get_meta("gid", ""))
	if gid != "":
		var tn := []
		for tr_id in TroopRules.unit_traits(u):
			tn.append(String(TroopRules.traits.get(tr_id, {}).get("name", tr_id)))
		var stt: Dictionary = u.get_meta("stats", {})
		lines.append("[b]능력[/b] Lv%d · 통%d 무%d 지%d · 적성 %s" % [int(u.get_meta("glv", 1)), int(stt.get("lead", 0)), int(stt.get("war", 0)), int(stt.get("int", 0)), String(u.get_meta("apt", "B"))])
		if not tn.is_empty():
			lines.append("[b]특성[/b] " + " · ".join(tn))
	var extra: Array[String] = []
	if u.fire_attack:
		extra.append("화공(배에 불)")
	if u.siege > 1.0:
		extra.append("공성 ×%.1f" % u.siege)
	if not extra.is_empty():
		lines.append("[b]특기[/b] " + ", ".join(extra))
	var st: Array[String] = []
	if u.side == "player":
		st.append("[color=#777]행동 완료[/color]" if u.acted else "[color=#2a6a2a]행동 가능[/color]")
	if u.has_meta("rally"):
		st.append("[color=#a06000]고무 — 다음 공격 +25%%, 필살 22%%[/color]")
	if battle.land.fire.has(u.cell):
		st.append("[color=#b02000]%s — 매 턴 피해[/color]" % ("큰불 속" if battle.land.is_big(u.cell) else "잦아드는 불 속"))
	if battle.land.flood.has(u.cell):
		st.append("[color=#1a5a8a]물바다 — 낙뢰에 감전[/color]")
	elif battle.land.mud.has(u.cell):
		st.append("[color=#6a4a20]진흙탕 — 낙뢰에 감전[/color]")
	elif battle.land.is_wet(u.cell):
		st.append("[color=#1a5a8a]물가 — 낙뢰에 감전[/color]")
	if battle._nature:
		st.append_array(battle._nature.status_lines(u))
	if u.hold and u.side == "enemy":
		st.append("수비 — 가까이 와야 움직임")
	if not st.is_empty():
		lines.append("[b]상태[/b] " + " · ".join(st))
	if not u.tactics.is_empty():
		var tl: Array[String] = []
		for k in u.tactics:
			var nm := String(battle.TACTIC_NAME.get(k, k))
			if k in battle.ONCE:
				nm += "[color=#888](사용함)[/color]" if u.has_meta("used_" + k) else "[color=#888](1회)[/color]"
			tl.append(nm)
		lines.append("[b]계책[/b] " + ", ".join(tl))
	lines.append_array(BattleExt.card_lines(battle, u))  # 장비·스킬·상태 (scripts/battle_ext.gd)
	body.text = "\n".join(lines)
	panel.reset_size.call_deferred()                   # 앞 부대 카드보다 짧으면 줄어든다
