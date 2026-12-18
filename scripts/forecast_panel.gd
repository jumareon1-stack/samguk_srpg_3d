class_name ForecastPanel
extends PanelContainer
## 전투 예측 창: 공격할 적 위에 마우스를 올리면(이동 전·이동 후 모두) 기대 피해·필살·반격·처치·포획 확률.
## 수치는 Forecast.preview (순수 계산). BattleExt 가 만들고 hover(b, cell) 로 갱신한다.

var _label: RichTextLabel
var _skill := false                # 스킬 조준 중의 예측을 보이는 중 (평타 예측이 덮지 않는다)


func _ready() -> void:
	var sb := InkUI.paper(12)
	sb.border_color = InkUI.RED
	add_theme_stylebox_override("panel", sb)
	theme = InkUI.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -170
	offset_right = 170
	offset_top = 78
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.custom_minimum_size = Vector2(320, 0)
	_label.add_theme_font_size_override("normal_font_size", 16)
	_label.add_theme_font_size_override("bold_font_size", 17)
	_label.add_theme_color_override("default_color", Color(0.12, 0.08, 0.06))
	add_child(_label)
	visible = false


## The stop the attacker would strike from (as battle._attack_from_here_or_move picks it) and the steps to it.
static func strike_from(b: Node, a: Node, target_cell: Vector2i) -> Array:
	if b.state == BattleExt.ST_ACTION:
		return [a.cell, 0]
	var best := Vector2i(-1, -1)
	var best_cost := 1 << 20
	for s in b.move_cells:
		if b._can_hit(a, s, target_cell) and b.reach.has(s) and int(b.reach[s]["cost"]) < best_cost:
			best = s
			best_cost = int(b.reach[s]["cost"])
	if best.x < 0:
		return []
	return [best, b.grid.path_to(b.reach, best).size()]


## 스킬 조준: 칸 c 에 쓸 때 맞는 적마다 기대 피해와 밀려난 결과(추락·충돌). id "" = 끈다.
func skill(b: Node, u, id: String, c: Vector2i) -> void:
	var ls: Array[String] = []
	if u != null and id != "":
		ls = skill_lines(b, u, id, c)
	if ls.is_empty():
		if _skill:
			visible = false
		_skill = false
		return
	_skill = true
	_label.text = "[b]%s[/b]\n%s" % [SkillDB.name_of(id), "\n".join(ls)]
	visible = true


static func skill_lines(b: Node, u: Node, id: String, c: Vector2i) -> Array[String]:
	var out: Array[String] = []
	for t in SkillFX.touched(b, u, id, c)[0]:
		if Status.skill_proof(t):
			out.append("%s — 스킬 무효" % t.display_name)
			continue
		var dm := 0.0
		var bits: Array[String] = []
		for e in SkillDB.get_s(id).get("effects", []):
			match String(e.get("type", "")):
				"damage":
					dm += SkillFX.est_damage(b, u, t, e)
				"knockback", "pull":
					var p := SkillFX.push_preview(b, u, t, e)
					if p["stands"]:
						bits.append("버팀")
					if int(p["fall"]) > 0:
						bits.append("[color=#b02000]%s +%d[/color]" % ["추락" if float(p["drop"]) >= BattleGrid.CLIMB else "굴러떨어짐", p["fall"]])
					if int(p["collide"]) > 0:
						bits.append("[color=#b02000]충돌 +%d[/color]" % p["collide"])
					if not p["cells"].is_empty():
						bits.append("%d칸 밀림" % p["cells"].size())
		if dm <= 0.0 and bits.is_empty():
			continue
		out.append("%s  피해 약 %d / %d%s" % [t.display_name, roundi(dm), t.hp, "" if bits.is_empty() else "\n   " + " · ".join(bits)])
	return out


func hover(b: Node, c) -> void:
	if _skill:
		return
	var a = b.selected
	if c == null or a == null or not (b.state in [BattleExt.ST_MOVE, BattleExt.ST_ACTION]) or b.tactic != "" \
			or not (c in b.attack_cells):
		visible = false
		return
	var t = b._unit_at(c)
	if t == null or t.side == a.side:
		visible = false
		return
	var fr := strike_from(b, a, c)
	if fr.is_empty():
		visible = false
		return
	show_for(b, a, t, fr[0], fr[1])


func show_for(b: Node, a: Node, t: Node, from: Vector2i, moved := 0) -> void:
	var r := Forecast.preview(b, a, t, from, moved)
	var ls := Forecast.lines(a, t, r)
	var txt := "[b]%s[/b]\n" % ls[0]
	for i in range(1, ls.size()):
		var l: String = ls[i]
		if l.begins_with("처치"):
			l = "[color=#b02000][b]%s[/b][/color]" % l
		elif l.begins_with("포획"):
			l = "[color=#a06000][b]%s[/b][/color]" % l
		elif l.begins_with("선제"):
			l = "[color=#8a2a10]%s[/color]" % l
		txt += l + "\n"
	for l in BattleExt.forecast_notes(b, a, t, from):      # 면역·회피·상태 (고유 특성·스킬)
		txt += l + "\n"
	_label.text = txt.strip_edges()
	visible = true
