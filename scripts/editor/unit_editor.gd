extends EdRecordEditor
## 유닛 에디터: 장수(generals.json + generals_stats.json + general_traits.json + hero_models.json) / 병종(troop_types.json).
## 데이터·검사는 UnitModel (scripts/editor/unit_model.gd). 실행: Run-Editor.cmd 또는 scenes/editor/unit_editor.tscn

const MATRIX_ID := "_counter_matrix"

var m := UnitModel.new()
var _pv_troop := ""


func _title() -> String:
	return "유닛 에디터"


func _ready() -> void:
	if not m.load_all():
		push_error(m.load_error)
	super._ready()
	if m.load_error != "":
		EdCommon.flash(status, m.load_error, true)


func _categories() -> Array:
	return [["general", "장수"], ["troop", "병종"]]


func _entries(c: String) -> Array:
	var out := []
	if c == "general":
		for id in m.general_ids():
			var r := m.general(id)
			var tag := "" if not (r["gen"] as Dictionary).is_empty() else "  [맵 전용]"
			out.append([id, "%s  %s%s" % [id, m.general_name(id), tag]])
	else:
		out.append([MATRIX_ID, "%s  상성표" % MATRIX_ID])
		for id in m.troop_ids():
			var t: Dictionary = m.troops[id]
			out.append([id, "%s  %s (%s)" % [id, t.get("name", ""), m.classes().get(String(t.get("class", "")), {}).get("name", t.get("class", ""))]])
	return out


func _search_text(c: String, id: String) -> String:
	if c == "general":
		var r: Dictionary = m.gens[m._gi[id]] if m._gi.has(id) else {}
		return "%s %s %s %s" % [id, m.general_name(id), r.get("hanja", ""), r.get("zi", "")]
	return id


func _fetch(c: String, id: String) -> Dictionary:
	if c == "general":
		_pv_troop = ""
		return m.general(id)
	if id == MATRIX_ID:
		return m.counter_matrix()
	return m.troop(id)


func _check(c: String, id: String) -> Array:
	if c == "general":
		return m.validate_general(rec)
	if id == MATRIX_ID:
		return m.validate_matrix(rec)
	return m.validate_troop(rec)


func _warn(c: String, id: String) -> Array:
	if c == "general":
		return m.warnings_general(rec)
	if id != MATRIX_ID:
		var d := []
		for k in rec.get("vs", {}):
			var row: Dictionary = m.troops.get("_counter_matrix", {}).get(String(rec.get("class", "")), {})
			if row.has(k) and not is_equal_approx(float(row[k]), float(rec["vs"][k])):
				d.append(k)
		if not d.is_empty():
			return [["상성", "vs 가 상성표의 %s 행과 다름: %s" % [rec.get("class", ""), ", ".join(PackedStringArray(d))]]]
	return []


func _commit(c: String, id: String) -> String:
	if c == "general":
		m.set_general(id, rec)
	elif id == MATRIX_ID:
		m.set_counter_matrix(rec)
	else:
		m.set_troop(id, rec)
	return id


func _revert_rec(c: String, id: String) -> Dictionary:
	if c == "general":
		return m.revert_general(id)
	if id == MATRIX_ID:
		return m.revert_counter_matrix()
	return m.revert_troop(id)


func _model_undo() -> Dictionary:
	var r := m.undo()
	if r.is_empty():
		return {}
	return {"cat": "general" if r["kind"] == "general" else "troop", "id": r["id"]}


func _model_can_undo() -> bool:
	return m.history.can_undo()


func _model_dirty() -> bool:
	return m.is_dirty()


func _save_all() -> String:
	var files := PackedStringArray()
	for k in m.dirty:
		files.append(String(m.paths[k]).get_file())
	var err := m.save()
	if err == "" and not files.is_empty():
		print("저장: ", ", ".join(files))
	return err


func _check_everything() -> Dictionary:
	return m.validate_all()


# ------------------------------------------------------------------ 장수 화면

func _opts(d: Dictionary, with_key := true) -> Array:
	var out := []
	for k in d:
		out.append([k, ("%s  %s" % [d[k], k]) if with_key else String(d[k])])
	return out


func _troop_opts() -> Array:
	var out := []
	for id in m.troop_ids():
		var t: Dictionary = m.troops[id]
		out.append([id, "%s  %s · %s" % [t.get("name", id), id, m.classes().get(String(t.get("class", "")), {}).get("name", "")]])
	return out


func _build(c: String, id: String) -> void:
	if c == "general":
		_build_general(id)
	elif id == MATRIX_ID:
		_build_matrix()
	else:
		_build_troop(id)


func _build_general(id: String) -> void:
	var gen: Dictionary = rec["gen"]
	var gt: Dictionary = rec["gt"]
	var named := not gen.is_empty()
	var nm := String(gen.get("name", gt.get("name", id)))
	var sub := PackedStringArray()
	if named:
		sub.append(String(m.factions.get(gen.get("faction", ""), gen.get("faction", ""))))
		sub.append(String(UnitModel.ROLE_NAME.get(gen.get("role", ""), gen.get("role", ""))))
		sub.append(String(UnitModel.AGE_NAME.get(gen.get("age", ""), "")))
		sub.append(String(gen.get("years", "")))
		sub.append(String(gen.get("source", "")))
	else:
		sub.append("명단(generals.json)에 없는 맵 전용 장수 — general_traits.json 만 편집")
	header("%s  %s  %s" % [nm, gen.get("hanja", ""), ("· " + String(gen.get("zi", ""))) if gen.get("zi", "") != "" else ""],
		"%s   ·  id %s" % ["  ·  ".join(sub), id])
	# 그림 띠: 초상 + 얼굴 + 미리보기
	var strip := art_strip()
	pic(strip, portrait(id), Vector2(176, 220))
	var face_p := "res://assets/portraits/face/%s.png" % id
	var fv := VBoxContainer.new()
	strip.add_child(fv)
	pic(fv, load(face_p) as Texture2D if ResourceLoader.exists(face_p) else null, Vector2(72, 72), "얼굴\n없음")
	var pv := VBoxContainer.new()
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(pv)
	_build_preview(pv)
	# 기본 정보
	if named:
		var g := section("기본 정보  (generals.json)")
		f_text(g, "이름", ["gen", "name"], "이름 (general_traits·generals_stats 에도 같이 씀)")
		f_text(g, "한자", ["gen", "hanja"])
		f_text(g, "자", ["gen", "zi"])
		f_text(g, "생몰", ["gen", "years"])
		f_opt(g, "세력", ["gen", "faction"], _opts(m.factions), "Portraits.FACTION_NAME")
		f_opt(g, "역할", ["gen", "role"], _opts(UnitModel.ROLE_NAME), "초상·자동 배정에 쓰는 역할 코드")
		f_opt(g, "나이대", ["gen", "age"], _opts(UnitModel.AGE_NAME))
		f_bool(g, "가상", ["gen", "fictional"], "가상 인물")
		f_text(g, "출전", ["gen", "source"])
		f_opt(g, "근거", ["gen", "basis"], _opts(UnitModel.BASIS_GEN))
		var s := section("능력치  (1~100 · generals_stats.json 도 함께 맞춤)")
		for k in UnitModel.STAT_KEYS:
			f_int(s, UnitModel.STAT_NAME[k], ["gen", k], 1, 100, k, true)
		f_text(s, "평가 메모", ["gen", "note"], "능력치 근거 (note)")
	else:
		var g := section("기본 정보  (general_traits.json)")
		f_text(g, "이름", ["gt", "name"])
	if gt.is_empty():
		note(form, "general_traits.json 에 항목이 없어 적성·특성을 편집할 수 없습니다(tools/assign_traits.py 로 만드세요).", false)
	else:
		var a := section("병과 적성  (S ×1.15 · A ×1.05 · B ×1.0 · C ×0.9 · D ×0.8)")
		var gopts := []
		for gr in UnitModel.GRADES:
			gopts.append([gr, "%s  ×%s" % [gr, UnitModel.APT_MULT[gr]]])
		for k in UnitModel.APT_KEYS:
			f_opt(a, "적성 " + UnitModel.APT_NAME[k], ["gt", "aptitude", k], gopts, k, true)
		var p := section("선호 병종  (general_traits.json)")
		f_opt(p, "선호 병종", ["gt", "troop"], _troop_opts(), "맵에 병종이 없을 때 쓰는 병종", true)
		f_opt(p, "배정 근거", ["gt", "basis"], _opts(UnitModel.BASIS_GT))
		f_text(p, "배정 메모", ["gt", "note"])
		if gt.has("map_ids"):
			f_json(p, "맵 id", ["gt", "map_ids"], "맵 유닛 id → 이 장수 (예: [\"p0\"])")
		if gt.has("roster"):
			f_bool(p, "명단", ["gt", "roster"], "roster")
		var tn := m.trait_names()
		var ub := section_box("고유 특성  (상위 장수 하나 — 능력치 90+ 또는 합 400+ · Lv15 각성)")
		var ug := section("", ub)
		f_text(ug, "고유 id", ["gt", "unique"], "traits.json kind=unique 의 id — 빈칸 = 없음 (범용 3칸)")
		var uq := String(gt.get("unique", ""))
		if uq != "":
			var ut: Dictionary = tn.get(uq, {})
			note(ub, "%s — %s%s" % [ut.get("name", "없는 특성 " + uq), ut.get("description", ""),
				("\n각성: " + String(ut["awaken_desc"])) if ut.has("awaken_desc") else ""], false)
		var tb := section_box("범용 특성  (traits.json · 고유 장수 2칸 / 그 밖 3칸 · 등급 하×0.5 중×0.75 상×1.0 극×1.25 — Lv5·10·15 에 오름)")
		var topts := {}
		for tid in tn:
			var t: Dictionary = tn[tid]
			if String(t.get("kind", "generic")) != "generic":
				continue
			topts[tid] = ["%s %s [%s]" % [t.get("name", tid), t.get("hanja", ""), t.get("category", "")], String(t.get("description", ""))]
		id_list(tb, "특성", ["gt", "traits"], topts, "특성 추가…")
		var gg := section("", tb)
		f_json(gg, "등급", ["gt", "grades"], "{특성 id: \"하\"|\"중\"|\"상\"|\"극\"} — 관련 능력치로 정한 기본 등급")
		var cur := PackedStringArray()
		for lv in [1, 5, 10, 15]:
			var ts := Growth.trait_state(id, lv) if TroopRules.gtraits.has(id) else {}
			if ts.is_empty():
				break
			var ps := PackedStringArray()
			for t in ts["order"]:
				ps.append("%s(%s)" % [String(tn.get(t, {}).get("name", t)), ts["generic"][t]])
			cur.append("Lv%d %s%s" % [lv, " ".join(ps), " ★각성" if ts["awakened"] else ""])
		if not cur.is_empty():
			note(tb, "저장된 값 기준 레벨별: " + "  ·  ".join(cur))
		var grb := section_box("능력치 성장 등급  (S +1.6 · A +1.3 · B +1.0 · C +0.7 · D +0.4 / 레벨 — rules/growth.json generals 로 덮어씀)")
		var gs := PackedStringArray()
		var grd := Growth.grades(id)
		for k in Growth.STATS:
			gs.append("%s %s" % [Growth.STAT_NAME[k], grd.get(k, "B")])
		var st10 := Growth.grown_stats(id, 10)
		note(grb, " · ".join(gs) + ("  →  Lv10: " + ", ".join(Growth.STATS.map(func(k): return "%s %d" % [Growth.STAT_NAME[k], int(st10.get(k, 0))])) if not st10.is_empty() else ""), false)
		extra_keys(form, ["gt"], ["id", "name", "traits", "unique", "grades", "aptitude", "troop", "basis", "note", "map_ids", "roster"])
	_build_model_section(id)
	if named:
		var b := section_box("열전")
		f_area(b, "경력", ["gen", "career"], 70)
		f_area(b, "성격", ["gen", "traits"], 44, "generals.json 의 traits(인물 성격 글) — 전투 특성과는 다름")
		f_area(b, "평가", ["gen", "legacy"], 56)
		extra_keys(form, ["gen"], ["id", "name", "hanja", "zi", "years", "faction", "role", "age", "fictional", "source", "career",
			"traits", "legacy", "lead", "war", "int", "pol", "cha", "note", "basis"])


func _build_preview(pv: VBoxContainer) -> void:
	var gt: Dictionary = rec["gt"]
	if _pv_troop == "" or not m.is_troop(_pv_troop):
		_pv_troop = String(gt.get("troop", "spear")) if m.is_troop(String(gt.get("troop", ""))) else "spear"
	var h := HBoxContainer.new()
	pv.add_child(h)
	var l := Label.new()
	l.text = "전투 수치 미리보기"
	l.add_theme_color_override("font_color", EdCommon.RED)
	h.add_child(l)
	var ob := make_opt(_troop_opts(), _pv_troop)
	ob.custom_minimum_size.x = 260
	ob.item_selected.connect(func(i):
		_pv_troop = String(ob.get_item_metadata(i))
		_rebuild())
	h.add_child(ob)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 16)
	pv.add_child(grid)
	for t in ["단계", "이름", "HP", "공격", "방어", "이동", "사거리", "적성"]:
		var c := Label.new()
		c.text = t
		c.modulate = DIM
		grid.add_child(c)
	var T: Dictionary = m.troops.get(_pv_troop, {})
	for lv in range(1, (T.get("levels", []) as Array).size() + 1):
		var p := m.preview(rec, _pv_troop, lv)
		for v in [str(lv), p["level_name"], str(p["hp"]), str(p["atk"]), "%.3f" % p["def"], str(p["move"]),
				"%d~%d" % [p["range_min"], p["range_max"]], "%s ×%.2f" % [p["apt"], p["apt_mult"]]]:
			var c := Label.new()
			c.text = String(v)
			grid.add_child(c)
	var p1 := m.preview(rec, _pv_troop, 1)
	var extra := ""
	if not is_equal_approx(float(p1["atk_trait_mul"]), 1.0):
		extra = "  · 특성 공격 배율(조건 없는 것) ×%.2f 는 피해 계산 때 곱함" % p1["atk_trait_mul"]
	note(pv, "TroopRules 공식: HP = 병종HP×(1+통솔/100) · 공격 = 3×병종공격×STAT(%.3f)×적성 · 방어 = 병종방어+통솔/1000 · 단계 배율·가산 적용 · 표 값은 실제 TroopRules.apply_unit (고유 배율·특성 등급 포함, 장비 없이 Lv1)%s" % [p1["stat"], extra])
	for w in m.warnings_general(rec):
		note(pv, "⚠ %s — %s" % [w[0], w[1]], false).add_theme_color_override("font_color", EdCommon.RED)


func _build_model_section(id: String) -> void:
	var g := section("전투 모델  (hero_models.json generals — 비우면 병종·병과 규칙)")
	var sig: Dictionary = m.hero.get("signature", {})
	var mv: Variant = rec.get("model")
	var mode := "none" if mv == null or (mv is String and String(mv) == "") else ("pair" if mv is Dictionary else "one")
	var mo := make_opt([["none", "기본 규칙"], ["one", "모델 하나 (기병이면 같은 무기의 기마/도보로 맞춤)"], ["pair", "도보 / 기마 따로"]], mode)
	mo.item_selected.connect(func(i):
		var nm := String(mo.get_item_metadata(i))
		var v: Variant = null
		if nm == "one":
			v = "hero_foot_spear"
		elif nm == "pair":
			v = {"foot": "hero_foot_spear", "mounted": "hero_horse_spear"}
		edit("", func(): rec["model"] = v, true))
	_row(g, "모델 지정", mo)
	var gl := []
	for x in m.hero_glbs:
		gl.append([x, x])
	if mode == "one":
		f_opt(g, "모델", ["model"], gl)
	elif mode == "pair":
		f_opt(g, "모델(도보)", ["model", "foot"], gl)
		f_opt(g, "모델(기마)", ["model", "mounted"], gl)
	pad_row(g)
	var troop := String(rec["gt"].get("troop", ""))
	var by_t: Dictionary = m.hero.get("by_troop", {})
	var by_c: Dictionary = m.hero.get("by_class", {})
	var cls := String(m.troops.get(troop, {}).get("class", ""))
	var rule := String(by_t.get(troop, by_c.get(cls, m.hero.get("default", ""))))
	var txt := "기본 규칙이면: 선호 병종 %s → %s" % [troop, rule]
	if sig.has(id):
		txt = "고유 모델(signature) %s 이(가) 우선합니다 — 이 칸은 쓰이지 않음. " % sig[id] + txt
	note(form, txt)


# ------------------------------------------------------------------ 병종 화면

func _build_troop(id: String) -> void:
	var cl := m.classes()
	header("%s  %s" % [rec.get("name", id), rec.get("hanja", "")],
		"id %s  ·  %s  ·  %d등급  ·  비용 %s  ·  단계: %s" % [id, cl.get(String(rec.get("class", "")), {}).get("name", rec.get("class", "")),
		int(rec.get("tier", 1)), str(rec.get("cost", "")), " → ".join(PackedStringArray((rec.get("levels", []) as Array).map(func(L): return String(L.get("name", "")))))])
	var strip := art_strip()
	var sw := VBoxContainer.new()
	strip.add_child(sw)
	var thumb := "res://assets/units/troops/%s.png" % rec.get("model", "")
	pic(sw, load(thumb) as Texture2D if ResourceLoader.exists(thumb) else null, Vector2(120, 120), "모델\n%s" % rec.get("model", ""))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(info)
	var users := m.troop_usage(id)
	note(info, String(rec.get("note", "")), false)
	note(info, "선호 병종으로 쓰는 장수 %d명%s" % [users.size(), (": " + ", ".join(PackedStringArray(users.slice(0, 8))).replace("장수 ", "") + (" …" if users.size() > 8 else "")) if not users.is_empty() else ""])
	var g := section("기본")
	f_text(g, "이름", ["name"])
	f_text(g, "한자", ["hanja"])
	var copts := []
	for k in cl:
		copts.append([k, "%s  %s" % [cl[k].get("name", k), k]])
	f_opt(g, "병과", ["class"], copts, "_classes", true)
	f_int(g, "등급", ["tier"], 1, 3, "1 기본 · 2 숙련 · 3 정예")
	f_int(g, "비용", ["cost"], 0, 9999)
	f_text(g, "근거", ["basis"])
	f_text(g, "모델", ["model"], "assets/units/troops/<model>.glb")
	f_text(g, "대체 모델", ["model_fallback"])
	f_int(g, "시기 시작", ["era", 0], 100, 400)
	f_int(g, "시기 끝", ["era", 1], 100, 400)
	f_json(g, "세력", ["factions"], "세력 id 목록 (requires.faction=true 면 이 세력만)")
	var s := section("능력치  (공격: 보병=10 척도 · 방어: 피해 감소 0~0.4)")
	f_int(s, "HP", ["stats", "hp"], 1, 999)
	f_int(s, "공격", ["stats", "atk"], 1, 50)
	f_num(s, "방어", ["stats", "def"], 0.0, 0.6, 0.01)
	f_int(s, "이동", ["stats", "move"], 0, 12)
	f_int(s, "사거리 최소", ["stats", "range", 0], 0, 10)
	f_int(s, "사거리 최대", ["stats", "range", 1], 0, 10)
	# 지형
	var tb := section_box("지형별 규칙  (비우면 지형 기본값 · cost 이동 비용 · pass 통행 · atk 그 지형에서 공격 배율 · def 방어 가산)")
	var tg := GridContainer.new()
	tg.columns = 6
	tg.add_theme_constant_override("h_separation", 10)
	tb.add_child(tg)
	for t in ["지형", "비용", "통행", "공격 배율", "방어 가산", ""]:
		var hl := Label.new()
		hl.text = t
		hl.modulate = DIM
		tg.add_child(hl)
	var terr: Dictionary = rec.get("terrain", {})
	for tk in terr:
		var base: Dictionary = m.terrain.get(tk, {})
		var tl := Label.new()
		tl.text = "%s  %s (기본 %s)" % [base.get("name", "?"), tk, base.get("cost", "-")]
		tg.add_child(tl)
		field_labels["지형 " + String(tk)] = tl
		_terr_cell(tg, tk, "cost", true)
		var po := make_opt([[null, "기본"], [true, "가능"], [false, "불가"]], terr[tk].get("pass", null))
		po.custom_minimum_size.x = 84
		var ptk: String = tk
		po.item_selected.connect(func(i):
			var v: Variant = po.get_item_metadata(i)
			edit("", func():
				if v == null:
					(rec["terrain"][ptk] as Dictionary).erase("pass")
				else:
					rec["terrain"][ptk]["pass"] = v))
		tg.add_child(po)
		_terr_cell(tg, tk, "atk", false)
		_terr_cell(tg, tk, "def", false)
		var x := Button.new()
		x.text = "×"
		x.pressed.connect(func(): erase_path(["terrain", ptk]))
		tg.add_child(x)
	var add := HBoxContainer.new()
	var al := Label.new()
	al.text = "지형 추가"
	add.add_child(al)
	var to := OptionButton.new()
	to.add_item("지형 추가…")
	to.set_item_metadata(0, "")
	for tk in m.terrain_ids():
		if not terr.has(tk):
			to.add_item("%s  %s (기본 비용 %s)" % [m.terrain[tk].get("name", ""), tk, m.terrain[tk].get("cost", "-")])
			to.set_item_metadata(to.item_count - 1, tk)
	to.item_selected.connect(func(i):
		var k := String(to.get_item_metadata(i))
		if k != "":
			set_path(["terrain", k], {"cost": int(m.terrain[k].get("cost", 1))}, true))
	add.add_child(to)
	tb.add_child(add)
	# 날씨
	var wb := section_box("날씨별 공격 배율  (weather.<날씨>.atk)")
	var wg := GridContainer.new()
	wg.columns = 6
	wb.add_child(wg)
	for wk in rec.get("weather", {}):
		var pwk: String = wk
		var e := LineEdit.new()
		e.text = str(rec["weather"][wk].get("atk", ""))
		e.custom_minimum_size.x = 70
		e.text_changed.connect(func(t):
			if t.is_valid_float():
				json_errors.erase("날씨 " + pwk + " 공격")
				set_path(["weather", pwk, "atk"], float(t))
			else:
				json_errors["날씨 " + pwk + " 공격"] = "숫자가 아님"
				_revalidate())
		_row(wg, "날씨 %s 공격" % wk, e)
		var x := Button.new()
		x.text = "×"
		x.pressed.connect(func(): erase_path(["weather", pwk]))
		wg.add_child(x)
	var wo := OptionButton.new()
	wo.add_item("날씨 추가…")
	wo.set_item_metadata(0, "")
	for w in SkillModel.WEATHERS:
		if not rec.get("weather", {}).has(w):
			wo.add_item(w)
			wo.set_item_metadata(wo.item_count - 1, w)
	wo.item_selected.connect(func(i):
		var k := String(wo.get_item_metadata(i))
		if k != "":
			set_path(["weather", k], {"atk": 1.0}, true))
	wb.add_child(wo)
	# 상성 vs
	var vb := section_box("상성 vs  (이 병종이 공격할 때 상대 병과별 피해 배율 — 런타임은 이 값을 쓴다)")
	var vg := GridContainer.new()
	vg.columns = 8
	vb.add_child(vg)
	var row: Dictionary = m.troops.get("_counter_matrix", {}).get(String(rec.get("class", "")), {})
	for ck in cl:
		var vl := Label.new()
		vl.text = String(cl[ck].get("name", ck))
		vg.add_child(vl)
		field_labels["상성 " + vl.text] = vl
		var sp := _spin(rec.get("vs", {}).get(ck, 1.0), 0.0, 5.0, 0.001, 0.05)
		sp.custom_minimum_size.x = 92
		var pck: String = ck
		sp.value_changed.connect(func(v): set_path(["vs", pck], snappedf(v, 0.0001)))
		if row.has(ck) and not is_equal_approx(float(row[ck]), float(rec.get("vs", {}).get(ck, 1.0))):
			vl.add_theme_color_override("font_color", Color(0.2, 0.35, 0.75))
			vl.tooltip_text = "상성표 값 %s" % row[ck]
		vg.add_child(sp)
	var fill := Button.new()
	fill.text = "상성표(%s 행)로 채우기" % rec.get("class", "")
	fill.pressed.connect(func(): edit("", func(): rec["vs"] = row.duplicate(true), true))
	vb.add_child(fill)
	# 능력
	var ab := section_box("병종 능력  (_abilities · 파라미터 JSON)")
	dict_rows(ab, "능력", ["abilities"], _ability_opts())
	# 편성 조건
	var rq := section("편성 조건  (requires)")
	f_json(rq, "적성 조건", ["requires", "aptitude"], "{적성 키: 최소 등급}, 예: {\"cavalry\": \"A\"}")
	f_bool(rq, "세력 전용", ["requires", "faction"], "factions 소속만")
	f_json(rq, "지정 장수", ["requires", "generals"], "조건 무시하고 편성 가능한 장수 id 목록")
	_gen_names_note(rq)
	# 단계
	var lv_list: Array = rec.get("levels", [])
	for i in lv_list.size():
		var lg := section("%d단계  (hp·atk 배율 / def·move 가산 · 능력은 앞 단계 위에 덮어씀, null = 잃음)" % (i + 1))
		var nm := "%d단계" % (i + 1)
		f_text(lg, nm + " 이름", ["levels", i, "name"])
		f_text(lg, nm + " 한자", ["levels", i, "hanja"])
		f_int(lg, nm + " 경험치", ["levels", i, "exp"], 0, 9999)
		f_num(lg, nm + " HP배율", ["levels", i, "hp"], 0.5, 3.0, 0.01)
		f_num(lg, nm + " 공격배율", ["levels", i, "atk"], 0.5, 3.0, 0.01)
		f_num(lg, nm + " 방어", ["levels", i, "def"], -0.5, 0.5, 0.01)
		f_int(lg, nm + " 이동", ["levels", i, "move"], -3, 3)
		f_json(lg, nm + " 능력", ["levels", i, "abilities"], "{능력 id: {파라미터} 또는 null}")
		f_text(lg, nm + " 설명", ["levels", i, "desc"])
		f_text(lg, nm + " 모습", ["levels", i, "look"])
	var note_box := section_box("메모")
	f_area(note_box, "메모", ["note"], 50)
	extra_keys(form, [], ["name", "hanja", "class", "tier", "factions", "era", "basis", "note", "model", "model_fallback", "cost", "stats",
		"terrain", "weather", "vs", "abilities", "requires", "levels"])


func _terr_cell(tg: GridContainer, tk: String, key: String, is_int: bool) -> void:
	var e := LineEdit.new()
	var cur: Variant = rec["terrain"][tk].get(key, null)
	e.text = str(cur) if cur != null else ""
	e.placeholder_text = "기본"
	e.custom_minimum_size.x = 64
	var label := "지형 %s %s" % [tk, {"cost": "비용", "atk": "공격", "def": "방어"}[key]]
	e.text_changed.connect(func(s):
		s = s.strip_edges()
		if s == "":
			json_errors.erase(label)
			edit(label, func(): (rec["terrain"][tk] as Dictionary).erase(key))
			return
		if (is_int and not s.is_valid_int()) or not s.is_valid_float():
			json_errors[label] = "숫자가 아님"
			_revalidate()
			return
		json_errors.erase(label)
		set_path(["terrain", tk, key], int(s) if is_int else float(s)))
	tg.add_child(e)


func _ability_opts() -> Dictionary:
	var o := {}
	var A := m.abilities()
	for k in A:
		var defaults := {}
		for p in A[k].get("params", {}):
			var t: Variant = A[k]["params"][p]
			defaults[p] = t if t is Array else ({"float": 0.1, "int": 1, "list": [], "dict": {}, "str": "", "bool": true}.get(String(t), null))
		o[k] = [String(A[k].get("name", k)), String(A[k].get("desc", "")), defaults]
	return o


func _gen_names_note(g: GridContainer) -> void:
	var names := PackedStringArray()
	for gid in rec.get("requires", {}).get("generals", []):
		names.append("%s=%s" % [gid, m.general_name(String(gid)) if m.has_general(String(gid)) else "?"])
	if not names.is_empty():
		var l := Label.new()
		l.text = "지정 장수"
		l.modulate = DIM
		g.add_child(l)
		var v := Label.new()
		v.text = ", ".join(names)
		v.modulate = DIM
		g.add_child(v)


# ------------------------------------------------------------------ 상성표

func _build_matrix() -> void:
	var cl := m.classes()
	header("상성표  (_counter_matrix)", "공격 병과(행) → 방어 병과(열) 피해 배율. 병종 표의 vs 는 이 표의 행에서 시작했지만 런타임 피해는 각 병종의 vs 를 쓴다 — 바꾼 뒤 병종 화면의 '상성표로 채우기'로 옮긴다.")
	var g := GridContainer.new()
	g.columns = cl.size() + 1
	g.add_theme_constant_override("h_separation", 3)
	g.add_theme_constant_override("v_separation", 3)
	form.add_child(g)
	g.add_child(Label.new())
	for b in cl:
		var hl := Label.new()
		hl.text = String(cl[b].get("name", b))
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.custom_minimum_size.x = 70
		hl.modulate = DIM
		hl.add_theme_font_size_override("font_size", 13)
		g.add_child(hl)
	for a in cl:
		var rl := Label.new()
		rl.text = String(cl[a].get("name", a)) + " →"
		g.add_child(rl)
		for b in cl:
			var v: Variant = rec.get(a, {}).get(b, null)
			var sp := _spin(v if v != null else 1.0, 0.0, 5.0, 0.001, 0.05)
			sp.custom_minimum_size.x = 70
			sp.get_line_edit().add_theme_font_size_override("font_size", 13)
			var f := float(v) if v != null else 1.0
			if f > 1.001:
				sp.get_line_edit().add_theme_color_override("font_color", Color(0.65, 0.12, 0.08))
			elif f < 0.999:
				sp.get_line_edit().add_theme_color_override("font_color", Color(0.15, 0.3, 0.65))
			var pa: String = a
			var pb: String = b
			sp.value_changed.connect(func(x): set_path([pa, pb], snappedf(x, 0.0001)))
			g.add_child(sp)
			field_labels["상성 %s→%s" % [cl[a].get("name", a), cl[b].get("name", b)]] = rl
	var diffs := PackedStringArray()
	for tid in m.troop_ids():
		var d := m.vs_differs(tid)
		if not d.is_empty():
			diffs.append("%s(%s)" % [tid, ", ".join(d)])
	note(form, "빨강 = 1보다 큼(유리), 파랑 = 1보다 작음(불리). 표와 vs 가 다른 병종: %s" % (", ".join(diffs) if not diffs.is_empty() else "없음"))
