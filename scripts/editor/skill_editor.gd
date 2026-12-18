extends EdRecordEditor
## 스킬·특성·장비 에디터: 특성(traits.json — 범용/고유/장비 특성) / 병종 능력(troop_types.json _abilities) /
## 전술(tactics.json) / 장비(items.json — 칸·품질·맞는 병과·값) / 스킬(skills.json — 패시브·액티브·배우기 조건).
## 데이터·검사·사용처는 SkillModel (scripts/editor/skill_model.gd). 특성 효과 칸은 traits.json 의 _schema 로 만든다.

var m := SkillModel.new()


func _title() -> String:
	return "스킬·특성·장비 에디터"


func _ready() -> void:
	if not m.load_all():
		push_error(m.load_error)
	super._ready()
	if m.load_error != "":
		EdCommon.flash(status, m.load_error, true)


func _categories() -> Array:
	var out := []
	for k in SkillModel.KINDS:
		out.append([k, SkillModel.KIND_NAME[k]])
	return out


func _entries(c: String) -> Array:
	var out := []
	var cnt := m.trait_usage_counts() if c == "trait" else {}
	for id in m.ids(c):
		var r := m.get_rec(c, id)
		var tail := ""
		match c:
			"trait":
				tail = "  [%s%s] ·%d" % [{"unique": "고유 ", "item": "장비 "}.get(String(r.get("kind", "")), ""), r.get("category", ""), int(cnt.get(id, 0))]
			"ability":
				tail = "  ·%d" % m.usage("ability", id).size()
			"tactic":
				tail = "  %s" % r.get("hanja", "")
			"item":
				tail = "  [%s%s]" % [SkillModel.ITEM_SLOTS.get(String(r.get("slot", "")), "").get_slice(" ", 0), (" " + String(r["grade"])) if r.has("grade") else " 명품"]
			"skill":
				tail = "  [%s%s]" % ["패시브" if String(r.get("type", "")) == "passive" else ("계책" if r.has("tactic") else "액티브"),
					(" 고유 " + String(m.gen_names.get(String(r["owner"]), r["owner"]))) if String(r.get("owner", "")) != "" else ""]
		out.append([id, "%s  %s%s" % [id, r.get("name", ""), tail]])
	return out


func _search_text(c: String, id: String) -> String:
	var r := m.get_rec(c, id)
	return "%s %s %s %s" % [id, r.get("name", ""), r.get("hanja", ""), r.get("description", r.get("desc", ""))]


func _fetch(c: String, id: String) -> Dictionary:
	return m.get_rec(c, id)


func _check(c: String, id: String) -> Array:
	return m.validate(c, rec, id)


func _warn(c: String, id: String) -> Array:
	var w := []
	if c == "trait":
		w.append_array(m.lint_trait(rec))
	if c in ["trait", "ability"] and m.usage(c, id).is_empty():
		w.append(["사용", "아무도 쓰지 않음"])
	return w


func _commit(c: String, id: String) -> String:
	m.set_rec(c, id, rec)
	return String(rec.get("id", id))


func _revert_rec(c: String, id: String) -> Dictionary:
	return m.revert(c, id)


func _model_undo() -> Dictionary:
	var r := m.undo()
	return {} if r.is_empty() else {"cat": r["kind"], "id": r["id"]}


func _model_can_undo() -> bool:
	return m.history.can_undo()


func _model_dirty() -> bool:
	return m.is_dirty()


func _save_all() -> String:
	return m.save()


func _can_add(_c: String) -> bool:
	return true


func _add(c: String, base: String) -> String:
	return m.add(c, base)


func _usage(c: String, id: String) -> Array:
	return m.usage(c, id)


func _delete(c: String, id: String) -> void:
	m.delete(c, id)


func _check_everything() -> Dictionary:
	return m.validate_all()


# ------------------------------------------------------------------ 화면

func _opts(d: Dictionary) -> Array:
	var out := []
	for k in d:
		out.append([k, "%s  %s" % [d[k], k] if String(k) != "" else String(d[k])])
	return out


func _build(c: String, id: String) -> void:
	match c:
		"trait":
			_build_trait(id)
		"ability":
			_build_ability(id)
		"tactic":
			_build_tactic(id)
		"item":
			_build_item(id)
		"skill":
			_build_skill(id)


func _usage_note(parent: Control, c: String, id: String) -> void:
	var u := m.usage(c, id)
	note(parent, "사용 %d곳%s" % [u.size(), (": " + ", ".join(PackedStringArray(u.slice(0, 14))) + (" …" if u.size() > 14 else "")) if not u.is_empty() else " — 지워도 깨지는 참조 없음"])


func _ink_seal(parent: Control, text: String, col: Color) -> void:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(6)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(110, 110)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 30 if text.length() <= 2 else 22)
	l.add_theme_color_override("font_color", Color(1, 0.97, 0.9))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	p.add_child(l)
	parent.add_child(p)


func _info_box(strip: HBoxContainer) -> VBoxContainer:
	var iv := VBoxContainer.new()
	iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(iv)
	return iv


# --- 특성

func _build_trait(id: String) -> void:
	var S := m.schema()
	header("%s  %s" % [rec.get("name", ""), rec.get("hanja", "")], "특성 · id %s · %s" % [id, rec.get("category", "")])
	var strip := art_strip()
	_ink_seal(strip, String(rec.get("hanja", rec.get("name", ""))), EdCommon.RED)
	var iv := _info_box(strip)
	note(iv, String(rec.get("description", "")), false)
	_usage_note(iv, "trait", id)
	var g := section("기본")
	f_text(g, "ID", ["id"], "영문 소문자 id — 쓰는 곳이 있으면 바꿀 수 없음")
	f_text(g, "이름", ["name"])
	f_text(g, "한자", ["hanja"])
	f_opt(g, "종류", ["kind"], _opts(SkillModel.TRAIT_KINDS), "범용은 장수마다 등급(하×0.5 중×0.75 상×1.0 극×1.25)으로, 고유는 상위 장수 하나")
	if String(rec.get("kind", "")) == "unique":
		f_text(g, "주인", ["owner"], "고유 특성을 가진 장수 id")
	var cats := []
	for c in SkillModel.TRAIT_CATS:
		cats.append([c, c])
	f_opt(g, "분류", ["category"], cats)
	f_opt(g, "근거", ["basis"], _opts(SkillModel.BASIS))
	f_json(g, "예시 장수", ["examples"], "장수 id 목록")
	var ex := PackedStringArray()
	for gid in rec.get("examples", []):
		ex.append(String(m.gen_names.get(String(gid), "?" + str(gid))))
	if not ex.is_empty():
		pad_row(g)
		g.add_child(Label.new())
		g.add_child(Label.new())
		g.add_child(Label.new())
		var v := Label.new()
		v.text = "= " + ", ".join(ex)
		v.modulate = DIM
		g.add_child(v)
	var db := section_box("설명")
	f_area(db, "설명", ["description"], 48)
	# 효과 — _schema 로 만든다
	var eb := section_box("효과  (stat · op · value · when 조건 — 선택지는 traits.json _schema)")
	var stat_opts := []
	for k in S.get("stats", {}):
		stat_opts.append([k, "%s — %s" % [k, S["stats"][k]]])
	for k in S.get("flags", {}):
		stat_opts.append([k, "[flag] %s — %s" % [k, S["flags"][k]]])
	var op_opts := []
	for o in SkillModel.OPS:
		op_opts.append([o, SkillModel.OP_NAME[o]])
	var effs: Array = rec.get("effect", [])
	for i in effs.size():
		_effect_box(eb, i, effs[i], S, stat_opts, op_opts)
	var add := Button.new()
	add.text = "+ 효과 추가"
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add.pressed.connect(func(): edit("", func():
		if not rec.has("effect"):
			rec["effect"] = []
		(rec["effect"] as Array).append({"stat": "atk", "op": "mul", "value": 1.05}), true))
	eb.add_child(add)
	if String(rec.get("kind", "")) == "unique" or rec.has("awaken"):
		var ab := section_box("각성 (장수 Lv15 — growth.json unique_awaken)")
		var ag := section("", ab)
		f_json(ag, "각성 효과", ["awaken"], "효과 목록 [{stat, op, value, when, params}] — 위와 같은 형식")
		f_area(ab, "각성 설명", ["awaken_desc"], 40)
	var st := section_box("참고: 상태 (_schema.statuses)")
	var ss := PackedStringArray()
	for k in S.get("statuses", {}):
		ss.append("%s = %s" % [k, S["statuses"][k]])
	note(st, " · ".join(ss))
	extra_keys(form, [], ["id", "name", "hanja", "kind", "owner", "category", "basis", "description", "effect", "examples", "awaken", "awaken_desc"])


func _effect_box(eb: VBoxContainer, i: int, ef: Dictionary, S: Dictionary, stat_opts: Array, op_opts: Array) -> void:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.9, 0.86, 0.77)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	box.add_theme_stylebox_override("panel", sb)
	eb.add_child(box)
	var v := VBoxContainer.new()
	box.add_child(v)
	var eg := HBoxContainer.new()
	eg.add_theme_constant_override("separation", 8)
	v.add_child(eg)
	var nm := "효과 %d" % (i + 1)
	var stat := String(ef.get("stat", ""))
	var so := make_opt(stat_opts, stat)
	so.custom_minimum_size.x = 380
	var ii := i
	so.item_selected.connect(func(x):
		var st := String(so.get_item_metadata(x))
		edit("", func():
			rec["effect"][ii]["stat"] = st
			if S.get("flags", {}).has(st):
				rec["effect"][ii]["op"] = "flag"
				rec["effect"][ii]["value"] = true, true))
	_row(eg, nm, so)
	var oo := make_opt(op_opts, ef.get("op"))
	oo.custom_minimum_size.x = 130
	oo.item_selected.connect(func(x): set_path(["effect", ii, "op"], oo.get_item_metadata(x)))
	eg.add_child(oo)
	var vl := Label.new()
	vl.text = "값"
	eg.add_child(vl)
	var ve := LineEdit.new()
	ve.text = EdJson.short(ef.get("value"))
	ve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ve.tooltip_text = "값 (숫자, true/false, [\"snow\"], {…})"
	ve.text_changed.connect(func(t):
		var r := EdJson.try_parse(t)
		if not r[0]:
			json_errors[nm + " 값"] = "JSON 형식이 아님"
			_revalidate()
			return
		json_errors.erase(nm + " 값")
		set_path(["effect", ii, "value"], r[1]))
	eg.add_child(ve)
	var x := Button.new()
	x.text = "효과 빼기"
	x.pressed.connect(func(): erase_path(["effect", ii]))
	eg.add_child(x)
	var desc := String(S.get("stats", {}).get(stat, S.get("flags", {}).get(stat, "")))
	if stat.begins_with("campaign_"):
		desc = String(S.get("stats", {}).get("campaign_*", ""))
	if desc == "":
		desc = "알 수 없는 stat"
	var dl := note(v, "    %s · op %s" % [desc, ef.get("op", "")])
	dl.add_theme_font_size_override("font_size", 13)
	# when 조건
	var w: Dictionary = ef.get("when", {})
	var wg := GridContainer.new()
	wg.columns = 4
	wg.add_theme_constant_override("h_separation", 8)
	v.add_child(wg)
	for wk in w:
		var pwk: String = wk
		var key := "%s 조건 %s" % [nm, wk]
		var wl := Label.new()
		wl.text = "    조건 %s" % wk
		wl.custom_minimum_size.x = 180
		wl.tooltip_text = String(S.get("when", {}).get(wk, "알 수 없는 조건"))
		if not S.get("when", {}).has(wk):
			wl.add_theme_color_override("font_color", ERR_COL)
		wg.add_child(wl)
		field_labels[key] = wl
		var we := LineEdit.new()
		we.text = EdJson.short(w[wk])
		we.custom_minimum_size.x = 260
		we.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		we.text_changed.connect(func(t):
			var r := EdJson.try_parse(t)
			if not r[0]:
				json_errors[key] = "JSON 형식이 아님"
				_revalidate()
				return
			json_errors.erase(key)
			set_path(["effect", ii, "when", pwk], r[1]))
		wg.add_child(we)
		var wd := Label.new()
		wd.text = String(S.get("when", {}).get(wk, ""))
		wd.modulate = DIM
		wd.custom_minimum_size.x = 220
		wg.add_child(wd)
		var wx := Button.new()
		wx.text = "×"
		wx.pressed.connect(func(): edit("", func():
			(rec["effect"][ii]["when"] as Dictionary).erase(pwk)
			if (rec["effect"][ii]["when"] as Dictionary).is_empty():
				(rec["effect"][ii] as Dictionary).erase("when"), true))
		wg.add_child(wx)
	var wo := OptionButton.new()
	wo.add_item("+ 조건 추가…")
	wo.set_item_metadata(0, "")
	for wk in S.get("when", {}):
		if not w.has(wk):
			wo.add_item("%s — %s" % [wk, S["when"][wk]])
			wo.set_item_metadata(wo.item_count - 1, wk)
	wo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	wo.item_selected.connect(func(xi):
		var k := String(wo.get_item_metadata(xi))
		if k == "":
			return
		var dv: Variant = {"troop_class": ["infantry"], "target_class": ["cavalry"], "terrain": ["forest"], "target_terrain": ["forest"],
			"weather": ["rain"], "phase": ["night"], "hp_below": 0.5, "ally_adjacent_hp_below": 0.5, "moved_min": 2, "turn_max": 2,
			"radius": 1, "status": "fear", "tactic": ["fire"], "troop_id": [], "protect": "lord"}.get(k, true)
		edit("", func():
			if not (rec["effect"][ii] as Dictionary).has("when"):
				rec["effect"][ii]["when"] = {}
			rec["effect"][ii]["when"][k] = dv, true))
	v.add_child(wo)


# --- 병종 능력

func _build_ability(id: String) -> void:
	header("%s  (%s)" % [rec.get("name", ""), id], "병종 능력 · troop_types.json _abilities")
	var strip := art_strip()
	_ink_seal(strip, String(rec.get("name", "")), Color(0.3, 0.27, 0.22))
	var iv := _info_box(strip)
	note(iv, String(rec.get("desc", "")), false)
	_usage_note(iv, "ability", id)
	var g := section("기본")
	f_text(g, "ID", ["id"], "병종이 쓰는 id 는 바꿀 수 없음")
	f_text(g, "이름", ["name"])
	var db := section_box("설명")
	f_area(db, "설명", ["desc"], 60)
	var pb := section_box("파라미터  (이름 → 형식 \"float\"/\"int\"/\"list\"/\"dict\"/\"str\" 또는 기본값 목록 JSON)")
	var pg := GridContainer.new()
	pg.columns = 4
	pg.add_theme_constant_override("h_separation", 8)
	pb.add_child(pg)
	var params: Dictionary = rec.get("params", {})
	for pk in params:
		var ppk: String = pk
		var lab := "파라미터 " + ppk
		var tl := Label.new()
		tl.text = "파라미터"
		field_labels[lab] = tl
		pg.add_child(tl)
		var ne := LineEdit.new()
		ne.text = pk
		ne.custom_minimum_size.x = 170
		ne.tooltip_text = "이름 바꾸기: 고치고 Enter (병종 데이터의 파라미터 이름은 병종 화면에서 따로 고쳐야 함)"
		ne.text_submitted.connect(func(t):
			t = t.strip_edges()
			if t == "" or t == ppk or params.has(t):
				return
			edit("", func():
				var copy: Dictionary = (rec["params"] as Dictionary).duplicate(true)
				(rec["params"] as Dictionary).clear()
				for k in copy:
					rec["params"][t if k == ppk else k] = copy[k], true))
		pg.add_child(ne)
		var te := LineEdit.new()
		te.text = EdJson.short(params[pk])
		te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		te.text_changed.connect(func(t):
			var r := EdJson.try_parse(t)
			if not r[0]:
				json_errors[lab] = "JSON 형식이 아님"
				_revalidate()
				return
			json_errors.erase(lab)
			set_path(["params", ppk], r[1]))
		pg.add_child(te)
		var x := Button.new()
		x.text = "×"
		x.pressed.connect(func(): erase_path(["params", ppk]))
		pg.add_child(x)
	var nl := LineEdit.new()
	nl.placeholder_text = "새 파라미터 이름 (Enter)"
	nl.custom_minimum_size.x = 240
	nl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	nl.text_submitted.connect(func(t):
		t = t.strip_edges()
		if t != "" and not params.has(t):
			set_path(["params", t], "float", true))
	pb.add_child(nl)
	var ub := section_box("병종별 값  (troop_types.json — 유닛 에디터 병종 화면에서 고친다)")
	for tid in m.troop_ids():
		var t: Dictionary = m.files["ability"][tid]
		if t.get("abilities", {}).has(id):
			note(ub, "%s %s: %s" % [t.get("name", tid), tid, EdJson.short(t["abilities"][id])])
		var lv := 0
		for L in t.get("levels", []):
			lv += 1
			if lv > 1 and L.get("abilities", {}).has(id):
				note(ub, "%s %d단계 %s: %s" % [t.get("name", tid), lv, L.get("name", ""), EdJson.short(L["abilities"][id])])
	extra_keys(form, [], ["id", "name", "desc", "params"])


# --- 전술

func _build_tactic(id: String) -> void:
	header("%s  %s" % [rec.get("name", ""), rec.get("hanja", "")], "전술 · id %s · data/tactics.json (TacticDB — 스킬 t_%s 로 장착)" % [id, id])
	var strip := art_strip()
	var cs := String(rec.get("color", ""))
	var col := Color.html(cs) if Color.html_is_valid(cs) else Color(0.5, 0.5, 0.5)
	_ink_seal(strip, String(rec.get("hanja", rec.get("name", ""))), Color(col, 1.0).darkened(0.15))
	var iv := _info_box(strip)
	note(iv, String(rec.get("description", "")), false)
	var pw: Dictionary = rec.get("power", {})
	var pws := PackedStringArray()
	for k in pw:
		pws.append("%s ×%s" % [k, pw[k]])
	var uses := int(rec.get("uses_per_battle", 0))
	note(iv, "피해 = max(%s, atk × 배율) · 배율 %s · 사거리 %s · %s" % [rec.get("min_damage", 0), ", ".join(pws) if not pws.is_empty() else "없음",
		EdJson.short(rec.get("range", [])), ("전투당 %d회" % uses) if uses > 0 else "횟수 제한 없음"])
	var g := section("기본")
	f_text(g, "ID", ["id"], "battle.gd 의 kind")
	f_text(g, "이름", ["name"])
	f_text(g, "한자", ["hanja"])
	f_int(g, "단축키", ["hotkey"], 0, 9, "전투 중 숫자키 (0 = 없음)")
	f_opt(g, "속성", ["element"], _opts(SkillModel.ELEMENTS))
	f_opt(g, "대상", ["target"], _opts(SkillModel.TARGETS))
	f_opt(g, "범위", ["area"], _opts(SkillModel.AREAS))
	f_opt(g, "남김", ["leaves"], _opts(SkillModel.LEAVES))
	f_int(g, "사거리 최소", ["range", 0], 0, 10)
	f_int(g, "사거리 최대", ["range", 1], 0, 10)
	f_bool(g, "높은 곳 보너스", ["high_ground"], "언덕 위에서 사거리 +")
	f_bool(g, "아군 피해", ["hits_allies"], "피아 구분 없이 맞음")
	f_int(g, "최소 피해", ["min_damage"], 0, 999)
	f_int(g, "전투당 횟수", ["uses_per_battle"], 0, 9, "0 = 무제한")
	f_int(g, "비용", ["cost"], 0, 999, "아직 비용 체계 없음")
	var ce := f_text(g, "색", ["color"], "#rrggbbaa (조준 칸 색)")
	ce.add_theme_color_override("font_color", col.darkened(0.35))
	var pb := section_box("위력 배율  (칸 종류 → atk 에 곱함)")
	num_rows(pb, "위력", ["power"], [["center", "center 중심"], ["ring1", "ring1 1칸"], ["ring2", "ring2 2칸"], ["side", "side 옆"],
		["line", "line 직선"], ["row", "row 줄"], ["all", "all 전체"], ["chain", "chain 연쇄"]], [], true)
	var wb := section_box("날씨 배율  (Nature.tactic_mult)")
	var wk := []
	for w in SkillModel.WEATHERS:
		wk.append([w, w])
	num_rows(wb, "날씨", ["weather"], wk)
	var rb := section_box("조건·설명")
	f_area(rb, "목표 조건", ["requires"], 40)
	f_area(rb, "설명", ["description"], 80)
	extra_keys(form, [], ["id", "name", "hanja", "hotkey", "element", "target", "range", "high_ground", "area", "power", "min_damage",
		"uses_per_battle", "cost", "hits_allies", "weather", "leaves", "requires", "color", "description"])


# --- 아이템

func _build_item(id: String) -> void:
	var owner := String(rec.get("owner", ""))
	header("%s  %s" % [rec.get("name", ""), rec.get("hanja", "")], "장비 · id %s · %s · %s · %s · data/items.json" % [id,
		SkillModel.ITEM_SLOTS.get(String(rec.get("slot", "")), rec.get("slot", "")), SkillModel.ITEM_KINDS.get(String(rec.get("kind", "")), rec.get("kind", "")),
		String(rec.get("grade", "명품 고유")) if rec.has("grade") else SkillModel.RARITY.get(String(rec.get("rarity", "")), rec.get("rarity", ""))])
	var strip := art_strip()
	var rc := {"common": Color(0.45, 0.42, 0.36), "rare": Color(0.2, 0.38, 0.6), "epic": Color(0.45, 0.25, 0.55), "legendary": Color(0.7, 0.45, 0.1)}
	_ink_seal(strip, String(rec.get("hanja", rec.get("name", ""))), rc.get(String(rec.get("rarity", "")), Color(0.4, 0.4, 0.4)))
	pic(strip, portrait(owner), Vector2(110, 138), "주인\n초상 없음")
	var iv := _info_box(strip)
	note(iv, String(rec.get("description", "")), false)
	var b: Dictionary = rec.get("bonus", {})
	var bs := PackedStringArray()
	for k in b:
		bs.append("%s %s%s" % [SkillModel.ITEM_BONUS.get(k, [k])[0], "+" if float(b[k]) >= 0 else "", b[k]])
	note(iv, "주인: %s · 보너스: %s" % [("%s(%s)" % [m.gen_names.get(owner, "?"), owner]) if owner != "" else "없음", ", ".join(bs) if not bs.is_empty() else "없음"])
	var g := section("기본")
	f_text(g, "ID", ["id"])
	f_text(g, "이름", ["name"])
	f_text(g, "한자", ["hanja"])
	f_opt(g, "칸", ["slot"], _opts(SkillModel.ITEM_SLOTS), "장수마다 무기·방어구·보물 한 칸씩")
	f_opt(g, "종류", ["kind"], _opts(SkillModel.ITEM_KINDS))
	f_opt(g, "등급", ["rarity"], _opts(SkillModel.RARITY))
	f_opt(g, "품질", ["grade"], _opts(SkillModel.ITEM_GRADES), "범용 장비: 일반/양품/명품 (상점·적 자동 장비). 빈칸 = 이름 있는 명품")
	f_json(g, "맞는 병과", ["fits"], "병과 목록 — 맞지 않는 병종이 들면 효과 절반. [] = 누구나")
	f_int(g, "값", ["price"], 0, 99999, "상점 가격 (금). 0 = 팔지 않음")
	f_opt(g, "근거", ["basis"], _opts(SkillModel.BASIS))
	f_text(g, "주인", ["owner"], "원래 주인 장수 id (힌트) — 빈칸 = 없음")
	var on := Label.new()
	on.text = "= %s" % m.gen_names.get(owner, "(없음)" if owner == "" else "없는 장수")
	on.modulate = DIM
	g.add_child(Label.new())
	g.add_child(on)
	var bb := section_box("능력치 보너스")
	var keys := []
	var ints := []
	for k in SkillModel.ITEM_BONUS:
		var spec: Array = SkillModel.ITEM_BONUS[k]
		keys.append([k, "%s (%s)" % [spec[0], k]])
		if typeof(spec[3]) == TYPE_INT:
			ints.append(k)
	num_rows(bb, "보너스", ["bonus"], keys, ints)
	var tb := section_box("장착 시 특성  (traits.json)")
	var topts := {}
	for tid in m.ids("trait"):
		var t := m.get_rec("trait", tid)
		topts[tid] = ["%s %s [%s]" % [t.get("name", tid), t.get("hanja", ""), t.get("category", "")], String(t.get("description", ""))]
	id_list(tb, "특성", ["traits"], topts, "특성 추가…")
	var ab := section_box("장착 시 병종 능력  (_abilities · 파라미터 JSON)")
	var aopts := {}
	for aid in m.ids("ability"):
		var a := m.get_rec("ability", aid)
		var defaults := {}
		for p in a.get("params", {}):
			var t: Variant = a["params"][p]
			defaults[p] = t if t is Array else ({"float": 0.1, "int": 1, "list": [], "dict": {}, "str": "", "bool": true}.get(String(t), null))
		aopts[aid] = [String(a.get("name", aid)), String(a.get("desc", "")), defaults]
	dict_rows(ab, "능력", ["abilities"], aopts)
	var db := section_box("설명")
	f_area(db, "설명", ["description"], 60)
	f_area(db, "도감 단서", ["hint"], 40)
	extra_keys(form, [], ["id", "name", "hanja", "kind", "slot", "rarity", "grade", "fits", "price", "family", "owner", "basis", "bonus", "traits", "abilities", "description", "hint"])


# --- 스킬

func _build_skill(id: String) -> void:
	var passive := String(rec.get("type", "")) == "passive"
	var tac := String(rec.get("tactic", ""))
	var owner := String(rec.get("owner", ""))
	header("%s  %s" % [rec.get("name", ""), rec.get("hanja", "")], "스킬 · id %s · %s%s · data/skills.json" % [id,
		"패시브" if passive else ("계책 " + tac if tac != "" else "액티브"), (" · 고유 " + String(m.gen_names.get(owner, owner))) if owner != "" else ""])
	var strip := art_strip()
	_ink_seal(strip, String(rec.get("hanja", rec.get("name", ""))), Color(0.2, 0.38, 0.6) if passive else (EdCommon.RED if owner != "" else Color(0.35, 0.3, 0.22)))
	if owner != "":
		pic(strip, portrait(owner), Vector2(110, 138), "주인\n초상 없음")
	var iv := _info_box(strip)
	note(iv, String(rec.get("description", "")), false)
	note(iv, SkillDB.line(id) if SkillDB.has(id) else "")
	_usage_note(iv, "skill", id)
	var g := section("기본")
	f_text(g, "ID", ["id"], "p_ 패시브 · a_ 범용 액티브 · u_ 고유 액티브 · t_ 계책")
	f_text(g, "이름", ["name"])
	f_text(g, "한자", ["hanja"])
	f_opt(g, "종류", ["type"], _opts(SkillModel.SKILL_TYPES), "", true)
	f_text(g, "주인", ["owner"], "고유 스킬의 장수 id — 빈칸 = 범용")
	var db := section_box("설명")
	f_area(db, "설명", ["description"], 48)
	var lb := section_box("배우기 조건  (모두 만족하면 배운다 — 장수 레벨이 오르면 새로 배움)")
	var lg := section("", lb)
	f_int(lg, "장수 레벨", ["learn", "lv"], 1, 30)
	f_json(lg, "능력치 하한", ["learn", "stat"], "{\"war\": 70} — 비우면 {}")
	f_json(lg, "병종 적성", ["learn", "apt"], "{\"cavalry\": \"A\"} — 숙련으로 오른 적성도 친다")
	f_text(lg, "이 장수만", ["learn", "unique"], "장수 id (고유 스킬)")
	if passive:
		var S := m.schema()
		var eb := section_box("효과  (특성과 같은 형식 — 확률 발동: double_strike·lifesteal·evade·reflect·inflict_* …)")
		var stat_opts := []
		for k in S.get("stats", {}):
			stat_opts.append([k, "%s — %s" % [k, S["stats"][k]]])
		for k in S.get("flags", {}):
			stat_opts.append([k, "[flag] %s — %s" % [k, S["flags"][k]]])
		var op_opts := []
		for o in SkillModel.OPS:
			op_opts.append([o, SkillModel.OP_NAME[o]])
		var effs: Array = rec.get("effect", [])
		for i in effs.size():
			_effect_box(eb, i, effs[i], S, stat_opts, op_opts)
		var add := Button.new()
		add.text = "+ 효과 추가"
		add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add.pressed.connect(func(): edit("", func():
			if not rec.has("effect"):
				rec["effect"] = []
			(rec["effect"] as Array).append({"stat": "double_strike", "op": "chance", "value": 0.2}), true))
		eb.add_child(add)
	elif tac != "":
		var tg := section("계책")
		f_text(tg, "전술 id", ["tactic"], "data/tactics.json 의 id — 사거리·위력·날씨는 전술 쪽에서")
		f_int(tg, "재사용 대기", ["cooldown"], 0, 20)
		f_int(tg, "전투당 횟수", ["uses"], 0, 9, "0 = 무제한")
	else:
		var ag := section("쓰기")
		f_opt(ag, "대상", ["target"], _opts(SkillModel.SKILL_TARGETS))
		f_opt(ag, "모양", ["shape"], _opts(SkillModel.SKILL_SHAPES), "", true)
		f_int(ag, "사거리 최소", ["range", 0], 0, 10)
		f_int(ag, "사거리 최대", ["range", 1], 0, 10)
		f_int(ag, "반경", ["radius"], 0, 5, "모양 radius: 대상 칸 둘레")
		f_int(ag, "길이", ["length"], 1, 8, "모양 line·cone: 앞으로 몇 칸")
		f_int(ag, "재사용 대기", ["cooldown"], 0, 20, "쓴 뒤 몇 라운드 쉬나")
		f_int(ag, "전투당 횟수", ["uses"], 0, 9, "0 = 무제한")
		f_bool(ag, "돌진", ["dash"], "대상 곁으로 달려가서 친다")
		f_bool(ag, "공격 사거리", ["use_attack_range"], "사거리 = 부대 공격 사거리")
		f_bool(ag, "반격 없음", ["no_counter"])
		f_json(ag, "병과 제한", ["classes"], "이 병과만 쓸 수 있다 ([] = 누구나)")
		var fb := section_box("효과  (순서대로: damage power·pierce·element / status status·turns·chance·int_based / knockback·pull cells / heal amount …)")
		var fx: Array = rec.get("effects", [])
		var topts := _opts(SkillModel.SKILL_EFFECTS)
		for i in fx.size():
			var fg := section("", fb)
			f_opt(fg, "효과 %d" % (i + 1), ["effects", i, "type"], topts)
			f_json(fg, "  값", ["effects", i], "{type, power, status, turns, chance, cells, amount …}")
			var ii := i
			var del := Button.new()
			del.text = "− 효과 %d 지우기" % (i + 1)
			del.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			del.pressed.connect(func(): edit("", func(): (rec["effects"] as Array).remove_at(ii), true))
			fb.add_child(del)
		var add2 := Button.new()
		add2.text = "+ 효과 추가"
		add2.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add2.pressed.connect(func(): edit("", func():
			if not rec.has("effects"):
				rec["effects"] = []
			(rec["effects"] as Array).append({"type": "status", "status": "def_down", "turns": 2, "chance": 1.0}), true))
		fb.add_child(add2)
		var st := section_box("참고: 상태 (_schema.statuses)")
		var ss := PackedStringArray()
		for k in m.schema().get("statuses", {}):
			ss.append("%s = %s" % [k, m.schema()["statuses"][k]])
		note(st, " · ".join(ss))
	extra_keys(form, [], ["id", "name", "hanja", "type", "owner", "description", "learn", "effect", "effects", "target", "shape", "range",
		"radius", "length", "cooldown", "uses", "dash", "use_attack_range", "no_counter", "classes", "tactic"])
