extends Control
## 타이틀 화면 (게임 시작 장면). 수묵 강산 배경이 천천히 흐르고, data/campaign/*.json 의 이야기마다
## 「새로 시작」·「이어하기」(자동 저장이 있을 때), 그리고 편집기·종료.
## 명령줄 인자가 전투·월드맵용이면 곧바로 넘긴다: --map=… 이나 전투 인자(--autoplay, --tactic …) → battle.tscn,
## --campaign=… → world.tscn. 타이틀 자체 인자: --tshot=png (화면 찍고 끝).

const WORLD_SCENE := "res://scenes/world.tscn"
const BATTLE_SCENE := "res://scenes/battle.tscn"
const EDITOR_SCENE := "res://scenes/editor/editor_hub.tscn"

var _args := {}
var _bg: TextureRect
var _confirm := ""            # campaign id whose 「새로 시작」 was pressed once over an existing save
var difficulty := Difficulty.default_id()    # 새로 시작할 때의 난이도 (입문/보통/명장, scripts/difficulty.gd)
var _diff_buttons := {}


func _ready() -> void:
	get_tree().set_auto_accept_quit(true)        # 개별 편집기가 막아 둔 창 닫기(X)를 되돌린다
	get_window().title = InkUI.GAME_TITLE
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var fwd := "" if OS.has_meta("tour") else forward_scene(_args)      # 정주행·녹화(tests/manual)는 타이틀에서 시작한다
	if fwd != "":
		get_tree().change_scene_to_file.call_deferred(fwd)
		return
	_build()
	if _args.has("tshot"):
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(String(_args["tshot"]))
		get_tree().quit()


const MOD_HOME := "res://scenes/editor/mod_home.tscn"


## Which scene the command line asks for ("" = stay on the title).
static func forward_scene(args: Dictionary) -> String:
	if args.has("edit") or args.has("mod"):
		return MOD_HOME
	if args.has("map"):
		return BATTLE_SCENE
	if args.has("campaign"):
		return WORLD_SCENE
	for k in args:
		if not k in ["tshot", "mods", "trial"]:
			return BATTLE_SCENE          # any other argument: the old battle-only runs (--autoplay, --shot, --tactic …)
	return ""


## [[id, title], …] from data/campaign/*.json.
static func campaigns() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at("res://data/campaign"):
		if not f.ends_with(".json"):
			continue
		var d: Variant = BattleGrid.read_json("res://data/campaign/" + f)
		if d is Dictionary:
			out.append([String(d.get("id", f.get_basename())), String(d.get("title", f.get_basename()))])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


func _build() -> void:
	Sfx.music("title", 2.0)
	theme = InkUI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var paper := ColorRect.new()
	paper.color = InkUI.PAPER
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paper)
	# background: the ink river, slowly drifting (a long, gentle zoom-pan)
	_bg = TextureRect.new()
	_bg.texture = load("res://assets/backdrop/ink_river_vista.png")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.offset_left = -60
	_bg.offset_right = 60
	_bg.offset_top = -30
	_bg.offset_bottom = 30
	add_child(_bg)
	var tw := create_tween().set_loops()
	tw.tween_property(_bg, "position:x", -40.0, 26.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).from(-80.0)
	tw.tween_property(_bg, "position:x", -80.0, 26.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# drifting mist
	var glow: Texture2D = load("res://assets/fx/glow.png") if ResourceLoader.exists("res://assets/fx/glow.png") else null
	if glow:
		for i in 3:
			var m := TextureRect.new()
			m.texture = glow
			m.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			m.stretch_mode = TextureRect.STRETCH_SCALE
			m.size = Vector2(900, 260)
			m.modulate = Color(1, 0.98, 0.94, 0.35)
			m.mouse_filter = Control.MOUSE_FILTER_IGNORE
			m.position = Vector2(-500 + i * 700, 420 + i * 70)
			add_child(m)
			var mt := create_tween().set_loops()
			mt.tween_property(m, "position:x", m.position.x + 380, 30.0 + i * 7).set_trans(Tween.TRANS_SINE)
			mt.tween_property(m, "position:x", m.position.x, 30.0 + i * 7).set_trans(Tween.TRANS_SINE)
	# 삼형제: 종이에 먹이 스민 듯 곱해 겹친다
	var sh := Shader.new()                        # 초상의 종이 바탕 빛깔로 나눠 바탕은 희게 → 곱하면 그림만 남는다
	sh.code = """shader_type canvas_item;
render_mode blend_mul;
void fragment(){
	vec3 paper = (texture(TEXTURE, vec2(0.12, 0.06)).rgb + texture(TEXTURE, vec2(0.88, 0.06)).rgb + texture(TEXTURE, vec2(0.15, 0.12)).rgb + texture(TEXTURE, vec2(0.85, 0.12)).rgb) * 0.25;
	vec4 t = texture(TEXTURE, UV);
	vec3 c = clamp(t.rgb / max(paper, vec3(0.2)) * 1.07, 0.0, 1.0);
	float edge = smoothstep(0.0, 0.1, UV.x) * smoothstep(1.0, 0.9, UV.x) * smoothstep(0.0, 0.05, UV.y) * smoothstep(1.0, 0.88, UV.y);
	COLOR = vec4(mix(vec3(1.0), c, edge * t.a * COLOR.a), 1.0);
}"""
	var mul := ShaderMaterial.new()
	mul.shader = sh
	for e in [["guanyu", 690, 190, 470, 0.85], ["zhangfei", 1190, 190, 470, 0.85], ["liubei", 925, 70, 520, 1.0]]:
		var pth := "res://assets/portraits/%s.png" % e[0]
		if not ResourceLoader.exists(pth):
			continue
		var h := TextureRect.new()
		h.texture = load(pth)
		h.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		h.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.material = mul
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.set_anchors_preset(Control.PRESET_CENTER)
		h.position = Vector2(float(e[1]) - 800.0, float(e[2]) - 450.0)
		h.size = Vector2(float(e[3]) * 0.7, float(e[3])) * 1.35
		h.modulate = Color(1, 1, 1, 0.0)
		add_child(h)
		create_tween().tween_property(h, "modulate:a", float(e[4]), 1.4).set_delay(0.2)
	# title
	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 96
	left.offset_right = 730
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 12)
	add_child(left)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	left.add_child(row)
	var t := InkUI.label("삼국지\n수묵전", 104, InkUI.INK)
	t.add_theme_font_override("font", InkUI.serif(900))
	t.add_theme_constant_override("line_spacing", -22)
	row.add_child(t)
	row.add_child(_seal())
	var sub := InkUI.label("三 國 志 · 水 墨 傳", 26, InkUI.INK_SOFT)
	sub.add_theme_font_override("font", InkUI.serif(500))
	left.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 22)
	left.add_child(gap)
	# 이야기: 종이 한 장 위에 — 배경 그림에 글이 묻히지 않게
	var card := PanelContainer.new()
	var ps := InkUI.box(Color(0.965, 0.935, 0.86, 0.86), Color(0.38, 0.32, 0.26, 0.55), 1, 6, 20)
	ps.shadow_color = Color(0.2, 0.14, 0.08, 0.16)
	ps.shadow_size = 14
	card.add_theme_stylebox_override("panel", ps)
	card.custom_minimum_size = Vector2(590, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	var rows: Control = v
	var all := campaigns()
	if all.size() > 4:                           # 모드로 이야기가 많아지면 굴려 본다
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0, 252)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(sc)
		rows = VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", 14)
		sc.add_child(rows)
	var saved := all.map(func(c): return c[0]).filter(func(id): return Campaign.has_save(id))
	var main := String(saved[0]) if not saved.is_empty() else (String(all[0][0]) if not all.is_empty() else "")
	for c in all:                                # 붉은 낙관은 먼저 누를 단추 하나에만
		rows.add_child(_campaign_row(String(c[0]), String(c[1]), String(c[0]) == main))
	v.add_child(InkUI.rule(Color(0.16, 0.13, 0.1, 0.2)))
	v.add_child(_difficulty_row())
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	left.add_child(tools)
	var items := [["편집기", _open_editor, "이야기·맵·장수·만화를 고치거나 새로 만든다"],
		["모드" if ModStore.active.is_empty() else "모드 %d개" % ModStore.active.size(), func(): ModsPanel.open(self), "받은 모드를 켜고 끈다"],
		["설정", func(): GameMenu.open(self, "설정", [["닫기", Callable(), false]]), "전체 화면(F11)·소리"],
		["종료", func(): get_tree().quit(), ""]]
	if ModStore.from_source():
		items.remove_at(1)
	for e in items:
		tools.add_child(_tool(e[0], e[1], e[2]))
	var ver := InkUI.label("연구 프로젝트 %s" % ProjectSettings.get_setting("application/config/version", ""), 15, InkUI.INK_SOFT)
	ver.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.offset_right = -24
	ver.offset_top = 18
	add_child(ver)


## 편집기: 소스에서는 프로젝트를 바로, 빌드에서는 모드를 골라 고친다. 켜 둔 모드가 있으면 그것 없이 다시 켠다.
func _open_editor() -> void:
	if ModStore.from_source():
		get_tree().change_scene_to_file(EDITOR_SCENE)
	elif ModStore.active.is_empty():
		get_tree().change_scene_to_file(MOD_HOME)
	else:
		ModStore.restart_editor()


## 테두리 없는 글 단추 (으뜸이 아닌 것들).
func _tool(text: String, cb: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(104, 44)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_stylebox_override("normal", InkUI.box(Color(0.93, 0.9, 0.82, 0.55), Color(0, 0, 0, 0), 0, 4, 8))
	b.add_theme_stylebox_override("hover", InkUI.box(Color(0.96, 0.93, 0.86, 0.95), InkUI.RED, 1, 4, 8))
	b.pressed.connect(cb)
	return b


func _seal() -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", InkUI.box(InkUI.RED, Color(0.45, 0.12, 0.08), 2, 6, 6))
	p.custom_minimum_size = Vector2(84, 84)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.rotation_degrees = -4
	var l := InkUI.label("水墨\n三國", 26, Color(0.98, 0.93, 0.86))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("line_spacing", -6)
	p.add_child(l)
	return p


func _button(text: String, w := 180) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 50)
	b.add_theme_font_size_override("font_size", 20)
	return b


## 난이도: 작은 먹 단추 셋 (새로 시작에 쓰인다; 이어하기는 저장된 난이도).
func _difficulty_row() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := InkUI.label("난이도", 20, InkUI.INK_SOFT)
	l.custom_minimum_size = Vector2(90, 0)
	h.add_child(l)
	var grp := ButtonGroup.new()
	for id in Difficulty.ids():                 # data/rules/difficulty.json 의 levels 순서
		var b := Button.new()
		b.text = Difficulty.label(id)
		b.toggle_mode = true
		b.button_group = grp
		b.custom_minimum_size = Vector2(96, 38)
		b.add_theme_font_size_override("font_size", 18)
		b.tooltip_text = Difficulty.note(id)
		b.button_pressed = id == difficulty
		b.pressed.connect(func(): set_difficulty(id))
		h.add_child(b)
		_diff_buttons[id] = b
	var note := InkUI.label(Difficulty.note(difficulty), 15, InkUI.INK_SOFT)
	note.name = "diff_note"
	h.add_child(note)
	set_difficulty(difficulty)
	return h


func set_difficulty(id: String) -> void:
	difficulty = id
	for k in _diff_buttons:
		(_diff_buttons[k] as Button).set_pressed_no_signal(k == id)
		var b: Button = _diff_buttons[k]
		b.add_theme_color_override("font_color", InkUI.RED if k == id else InkUI.INK)
	var row: Node = (_diff_buttons[id] as Button).get_parent()
	var note := row.get_node_or_null("diff_note")
	if note:
		note.text = Difficulty.note(id)


func _campaign_row(id: String, title: String, main := false) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var l := InkUI.label(title, 25)
	l.add_theme_font_override("font", InkUI.serif(700))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	h.add_child(l)
	var new_b := _button("새로 시작", 130)
	new_b.pressed.connect(func():
		if Campaign.has_save(id) and _confirm != id:
			_confirm = id
			new_b.text = "한 번 더"
			new_b.add_theme_color_override("font_color", InkUI.RED)
			return
		start_campaign(id, false))
	h.add_child(new_b)
	var cont := _button("이어하기", 190)
	cont.disabled = not Campaign.has_save(id)
	if not cont.disabled:
		var s: Variant = BattleGrid.read_json(Campaign.SAVE_DIR + "%s_auto.json" % id)
		if s is Dictionary:
			cont.text = "이어하기 · %d장" % (int(s.get("chapter", 0)) + 1)
			cont.tooltip_text = "난이도 %s" % Difficulty.label(Difficulty.normalize(String(s.get("difficulty", "normal"))))
	cont.pressed.connect(func(): start_campaign(id, true))
	cont.custom_minimum_size.x = 170
	cont.visible = not cont.disabled                # 저장이 없으면 "새로 시작"만
	if cont.visible:
		h.add_child(cont)
		h.move_child(cont, new_b.get_index())
	if main:
		InkUI.seal(cont if cont.visible else new_b)
	return h


func start_campaign(id: String, cont: bool) -> void:
	var ok: bool = Campaign.load_save(id) if cont else Campaign.start(id)
	if not ok:
		push_error("campaign start failed: " + id)
		return
	if not cont:
		Campaign.difficulty = difficulty           # 이어하기는 저장된 난이도 (Campaign.load_save)
	Campaign.last_growth = []
	Campaign.last_rewards = []
	Campaign.set_meta("booted", true)          # world_map: a campaign is already running (ignore --campaign/--chapter)
	InkWipe.go(get_tree(), WORLD_SCENE, "")
