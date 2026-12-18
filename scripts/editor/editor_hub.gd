extends Control
## 편집기 모음: 시나리오 / 월드 / 전투 맵 / 유닛 / 스킬·특성·아이템 / 그림·만화 / 규칙. 소스에서는 따로 실행할 수도 있다
## (Run-Editor.cmd <이름>). 빌드에서는 타이틀 → mod_home 에서 고른 모드를 열고 온다: 모드 정보·내보내기·시험 플레이가 붙는다.

const TITLE_SCENE := "res://scenes/title.tscn"
## [이름, 장면, 설명, 낙관 글자]
const EDITORS := [
	["시나리오 에디터", "res://scenes/editor/scenario_editor.tscn", "장의 흐름, 해설·대사·만화·행군, 보상", "史"],
	["전투 맵 에디터", "res://scenes/editor/map_editor.tscn", "지형, 구조물, 부대 배치, 승패 규칙", "陣"],
	["월드 에디터", "res://scenes/editor/world_editor.tscn", "거점, 길, 세력, 주 경계", "地"],
	["유닛 에디터", "res://scenes/editor/unit_editor.tscn", "장수 능력치, 적성, 특성, 병종, 모형", "將"],
	["스킬·특성·아이템 에디터", "res://scenes/editor/skill_editor.tscn", "특성, 병종 능력, 전술, 보물", "術"],
	["그림·만화·소리·모형", "res://scenes/editor/asset_editor.tscn", "만화 쪽, 삽화, 초상, 음악, 3D 모형 더하기", "畵"],
	["규칙·AI 설정", "res://scenes/editor/rules_editor.tscn", "적 AI 성향, 점수, 사기, 난이도, 성장 수치", "律"],
]
var _status: Label


func _ready() -> void:
	get_tree().set_auto_accept_quit(true)         # 개별 편집기가 막아 둔 창 닫기(X)를 되돌린다
	get_window().title = InkUI.GAME_TITLE + " 편집기" + (" — " + ModStore.editing if ModStore.editing != "" else "")
	var v := EdStyle.page(self, "편집기", "고칠 것을 고르세요" if ModStore.editing == "" else "「%s」 모드를 고치는 중" % ModStore.read_info(ModStore.mod_dir()).get("name", ModStore.editing), 1180)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	for e in EDITORS:
		var b := EdStyle.card(e[0], e[2], e[3], func(): get_tree().change_scene_to_file(e[1]))
		b.disabled = not ResourceLoader.exists(e[1])
		g.add_child(b)
	if ModStore.editing != "":
		_mod_box(v)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	var fs := [["← 타이틀로" if ModStore.editing != "" else "← 타이틀로 (Esc)", to_title]]
	if ModStore.editing != "":
		fs.append(["다른 모드 열기", func(): ModStore.restart_editor()])
	fs.append(["게임 종료", func(): get_tree().quit()])
	for f in fs:
		var b := EdStyle.button(f[0], f[1])
		b.custom_minimum_size = Vector2(170, 44)
		foot.add_child(b)


## 열린 모드의 정보·내보내기·시험 플레이.
func _mod_box(v: VBoxContainer) -> void:
	v.add_child(InkUI.rule())
	var info := ModStore.read_info(ModStore.mod_dir())
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	v.add_child(g)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for k in [["name", "모드 이름"], ["author", "만든 이"], ["description", "설명"], ["version", "버전"]]:
		EdCommon.row(g, k[1], EdStyle.line(String(info.get(k[0], "")), func(t: String):
			info[k[0]] = t.strip_edges()
			var e := ModStore.write_info(ModStore.mod_dir(), info)
			EdCommon.flash(_status, "모드 정보를 저장했습니다" if e == "" else e, e != "")))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	for f in [["▶ 이 모드로 게임 실행", _play], ["나눠 줄 zip 만들기…", _export], ["모드 폴더 열기", func(): OS.shell_open(ModStore.mod_dir())]]:
		var b := EdStyle.button(f[0], f[1])
		b.custom_minimum_size = Vector2(0, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if f[1] == _play:
			InkUI.seal(b)
		h.add_child(b)
	v.add_child(_status)
	if not ModStore.problems.is_empty():
		EdCommon.flash(_status, "쓰이지 않는 파일 %d개 (그림·만화·소리·모형 → 모드 파일에서 확인): %s" % [ModStore.problems.size(), ModStore.problems[0]], true)


func _play() -> void:
	var pid := ModStore.launch_game([])
	EdCommon.flash(_status, "이 모드만 켜고 게임을 실행했습니다 (진행은 시험용으로 따로 저장됩니다)" if pid > 0 else "게임을 실행하지 못했습니다", pid <= 0)


func _export() -> void:
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.filters = PackedStringArray(["*.zip;모드"])
	d.current_file = ModStore.editing + ".zip"
	add_child(d)
	d.file_selected.connect(func(f: String): export_to(f if f.to_lower().ends_with(".zip") else f + ".zip"))
	d.popup_centered(Vector2i(900, 600))


func export_to(f: String) -> void:
	var e := ModStore.export_zip(ModStore.editing, f)
	EdCommon.flash(_status, "만들었습니다: %s — 받는 사람은 게임 폴더의 mods 안에 넣으면 됩니다" % f if e == "" else e, e != "")


## 모드를 열었으면 게임을 다시 켠다 (얹은 모드는 실행 중에 뺄 수 없다).
func to_title() -> void:
	if ModStore.editing != "":
		ModStore.restart([])
		return
	get_tree().change_scene_to_file(TITLE_SCENE)


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and not e.is_echo() and (e as InputEventKey).keycode == KEY_ESCAPE and ModStore.editing == "":
		get_viewport().set_input_as_handled()
		to_title()
