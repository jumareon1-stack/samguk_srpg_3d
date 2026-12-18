extends Node
## Autoload "Campaign": 시나리오 진행 상태. 월드맵(world.tscn)과 전투(battle.tscn)를 오가며 살아남는다.
## 흐름: start(id) → 월드맵이 장(chapter) intro 실행 → enter_battle(map) → 전투 → battle_over(win) → 월드맵 복귀
## → win/lose 단계 → 승리면 다음 장. 형식은 docs/월드맵_구조.md.

const WORLD_SCENE := "res://scenes/world.tscn"
const BATTLE_SCENE := "res://scenes/battle.tscn"

var active := false
var data: Dictionary = {}          # the campaign json
var chapter := 0                   # index into data.chapters
var control: Dictionary = {}       # place id -> faction id (current 판도)
var result := ""                   # "" | "win" | "lose" — set by the battle, consumed by the world map
var battle_map := ""               # map id the battle scene should load
var view := "2d"                   # last world view the player used
## 육성 (Growth): 장수 명부·보물 창고. 장의 rewards 로 늘어나고 save() 로 남는다.
var roster: Dictionary = {}        # gid -> {tier, exp, total, glv, equip{weapon,armor,accessory}, mastery, skills_learned, skills_equipped}
var storehouse: Array = []         # 아무도 지니지 않은 장비 id (범용 장비는 여러 개일 수 있다)
var gold := 0
var found: Dictionary = {}         # 보물도감: 한 번이라도 얻은 명품 id -> 얻은 장 (0부터). 남에게 주거나 벗겨도 남는다
var fresh: Array = []              # 방금 얻어 아직 보여 주지 않은 명품 id (월드맵 획득 연출 — take_fresh)
var last_growth: Array = []        # 지난 전투의 성장 기록 (월드맵 결과 표시용)
var last_rewards: Array[String] = []   # 지난 장 보상 줄 (advance 가 남긴다, 월드맵 결과 표시용)
var difficulty := "normal"         # 난이도 easy|normal|hard (입문/보통/명장, scripts/difficulty.gd) — 새로 시작할 때 고르고 저장된다
var seen_stories: Array = []       # 이미 본 웹툰 연출 id (scripts/webtoon_viewer.gd — 같은 이야기는 한 번만)
var plans: Dictionary = {}         # 전투 id -> 전역도에서 고른 계책 [option id, …] (scripts/battle_plan.gd)
var pending_captures: Array = []   # 이긴 전투에서 사로잡은 적장 [{gid, name, …}] — advance 가 등용·석방을 정한다 (scripts/capture.gd)
static var SAVE_DIR := _save_dir()


## 진짜 저장(user://saves/)은 사람이 할 때만 쓴다. headless·자동 진행(--go, --autowin …)은 시험용 폴더로 간다.
static func _save_dir() -> String:
	var test := DisplayServer.get_name() == "headless"
	for a in OS.get_cmdline_user_args():
		test = test or a.trim_prefix("--").get_slice("=", 0) in InkWipe.DIRECT + ["auto", "trial"]
	return "user://test_saves/" if test else ModStore.save_dir()


func _ready() -> void:
	Sfx.boot()                          # 첫 화면의 단추부터 소리가 나게


func start(id: String) -> bool:
	var d: Variant = BattleGrid.read_json("res://data/campaign/%s.json" % id)
	if typeof(d) != TYPE_DICTIONARY:
		push_error("campaign not found: " + id)
		return false
	data = d
	chapter = 0
	control = (data.get("start_control", {}) as Dictionary).duplicate()
	result = ""
	active = true
	roster = {}
	storehouse = []
	gold = 0
	found = {}
	pending_captures = []
	seen_stories = []
	plans = {}
	for g in data.get("roster_start", []):
		join(String(g))
	fresh = []
	return true


## 지금 지닌 명품 가운데 도감에 없는 것을 적는다. ci = 얻은 장.
func note_found(ci: int) -> void:
	for i in Growth.held_items(roster) + storehouse:
		var id := String(i)
		if not found.has(id) and TroopRules.items.has(id) and Growth.is_named(id):
			found[id] = ci
			fresh.append(id)


## 새로 얻은 명품들 (보여 줄 차례). 부르면 비워진다.
func take_fresh() -> Array:
	var out := fresh
	fresh = []
	return out


## A general joins the party (catching up to the party's level; brings his own unclaimed treasures).
func join(gid: String) -> void:
	if gid == "" or roster.has(gid):
		return
	var reserved: Array = Growth.held_items(roster) + storehouse
	for ch in data.get("chapters", []):        # 뒤 장의 보상으로 줄 보물은 미리 들고 오지 않는다
		for rw in _gifts(ch):
			for it in rw.get("items", []):
				reserved.append(String(it.get("id", "")))
	roster[gid] = Growth.new_entry(gid, Growth.catch_up_level(roster), reserved)
	for i in Growth.owner_items(gid, reserved):       # 칸이 겹치는 자기 보물은 창고로
		if not i in Growth.items_of(roster[gid]):
			storehouse.append(i)
	note_found(chapter)


## 장이 주는 것들: 이야기 중의 합류 단계 {"join": […], "items": […]} 와 승리 보상.
func _gifts(ch: Dictionary) -> Array:
	return Treasures.gifts(ch)


## Chapter rewards (after its win steps): new members, treasures (to a general or the storehouse), gold.
func apply_rewards(ch: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for rw in _gifts(ch):                      # 이야기에서 이미 합류했으면 다시 주지 않는다
		lines.append_array(grant(rw))
	return lines


## New members, treasures and gold of one gift ({join, items, gold}); returns the lines to show.
func grant(rw: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for g in rw.get("join", []):
		if not roster.has(String(g)):
			join(String(g))
			lines.append("%s 합류" % String(TroopRules.gens.get(String(g), {}).get("name", g)))
	for it in rw.get("items", []):
		var id := String(it.get("id", ""))
		if not TroopRules.items.has(id) or (Growth.is_named(id) and (id in Growth.held_items(roster) or id in storehouse)):
			continue
		var to := String(it.get("to", ""))
		var nm := String(TroopRules.items[id].get("name", id))
		storehouse.append(id)
		if roster.has(to):
			equip(id, to)
			lines.append("%s → %s" % [nm, String(TroopRules.gens.get(to, {}).get("name", to))])
		else:
			lines.append("%s → 창고" % nm)
	gold += int(rw.get("gold", 0))
	note_found(chapter)
	return lines


## 포획한 장수: 장의 "recruit" 에 들면 등용(합류 — 보상으로 이미 들어왔으면 보너스 금), 아니면 석방(금).
func resolve_captures(ch: Dictionary) -> Array[String]:
	var r := Capture.resolve(pending_captures, ch.get("recruit", []), func(g): return roster.has(g), join)
	pending_captures = []
	gold += int(r["gold"])
	var out: Array[String] = []
	out.assign(r["lines"])
	return out


## Move equipment `id` to general `to` ("" = storehouse): it goes into its slot (weapon/armor/accessory) and
## whatever was there goes to the storehouse. `from` = the current holder when one generic piece of several
## is meant ("" = the storehouse copy first, else whoever holds it).
func equip(id: String, to: String, from := "?") -> void:
	if id == "":
		return
	var slot := Growth.slot_of(id)
	var took := false
	if from == "" or (from == "?" and id in storehouse):
		took = storehouse.has(id)
		storehouse.erase(id)
	if not took:
		for g in roster:
			if from != "?" and from != "" and g != from:
				continue
			var eq: Dictionary = _eq(g)
			if String(eq.get(slot, "")) == id:
				eq[slot] = ""
				took = true
				break
	if not took:
		return
	if roster.has(to):
		var eq: Dictionary = _eq(to)
		if String(eq.get(slot, "")) != "":
			storehouse.append(String(eq[slot]))
		eq[slot] = id
	else:
		storehouse.append(id)


func _eq(gid: String) -> Dictionary:
	if not (roster[gid].get("equip") is Dictionary):
		for i in Growth.migrate(gid, roster[gid]):
			storehouse.append(i)
	return roster[gid]["equip"]


## Equip skills for gid (up to the slot count, only learned ones).
func set_skills(gid: String, ids: Array) -> void:
	if not roster.has(gid):
		return
	var learned: Array = roster[gid].get("skills_learned", [])
	var n := int(RulesData.num("growth", "skill_slots", 3))
	roster[gid]["skills_equipped"] = ids.filter(func(s): return s in learned).slice(0, n)


## 상점: generic gear of grade ≤ the chapter's shop grade, for gold. Returns true when bought.
func buy(id: String) -> bool:
	var e: Dictionary = TroopRules.items.get(id, {})
	var price := int(e.get("price", 0))
	if e.is_empty() or not e.has("grade") or price <= 0 or gold < price:
		return false
	gold -= price
	storehouse.append(id)
	return true


## Ids the shop sells now: generic gear up to grade 일반 (ch.1~3), 양품 (ch.4~8), 명품 (ch.9~).
func shop_items() -> Array:
	var top := 1 if chapter < 3 else (2 if chapter < 8 else 3)
	var out: Array = []
	for id in TroopRules.items:
		var e: Dictionary = TroopRules.items[id]
		if e.has("grade") and ["일반", "양품", "명품"].find(String(e["grade"])) < top:
			out.append(id)
	return out


func save(slot := "auto") -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(SAVE_DIR + "%s_%s.json" % [String(data.get("id", "")), slot], FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"campaign": data.get("id", ""), "chapter": chapter, "control": control,
			"roster": roster, "storehouse": storehouse, "gold": gold, "found": found, "view": view, "difficulty": difficulty, "seen_stories": seen_stories, "plans": plans}, " "))


func has_save(id: String, slot := "auto") -> bool:
	return FileAccess.file_exists(SAVE_DIR + "%s_%s.json" % [id, slot])


## Continue a saved campaign (at the start of the saved chapter).
func load_save(id: String, slot := "auto") -> bool:
	var s: Variant = BattleGrid.read_json(SAVE_DIR + "%s_%s.json" % [id, slot])
	if typeof(s) != TYPE_DICTIONARY or not start(id):
		return false
	chapter = int(s.get("chapter", 0))
	control = s.get("control", control)
	roster = {}
	for g in s.get("roster", {}):            # JSON numbers come back as floats
		var r: Dictionary = s["roster"][g]
		roster[g] = {"tier": int(r.get("tier", 1)), "exp": int(r.get("exp", 0)), "total": int(r.get("total", 0)),
			"glv": int(r.get("glv", 1))}
		if r.get("equip") is Dictionary:
			roster[g]["equip"] = (r["equip"] as Dictionary).duplicate()
		else:
			roster[g]["items"] = (r.get("items", []) as Array).duplicate()     # 예전 저장: 칸으로 옮긴다
		roster[g]["mastery"] = (r.get("mastery", {}) as Dictionary).duplicate() if r.get("mastery") is Dictionary else {}
		roster[g]["skills_learned"] = (r.get("skills_learned", []) as Array).duplicate() if r.get("skills_learned") is Array else []
		roster[g]["skills_equipped"] = (r.get("skills_equipped", []) as Array).duplicate() if r.get("skills_equipped") is Array else []
	storehouse = (s.get("storehouse", []) as Array).duplicate()
	for g in roster:
		storehouse.append_array(Growth.migrate(g, roster[g]))
	gold = int(s.get("gold", 0))
	found = {}
	for k in s.get("found", {}):
		found[String(k)] = int(s["found"][k])
	for i in Growth.held_items(roster) + storehouse:      # 도감이 없던 저장: 지닌 것은 본래 얻는 장으로 적는다
		if not found.has(String(i)) and Growth.is_named(String(i)):
			found[String(i)] = clampi(Treasures.source(data, String(i)), 0, chapter)
	fresh = []
	view = String(s.get("view", view))
	seen_stories = (s.get("seen_stories", []) as Array).duplicate()
	plans = (s.get("plans", {}) as Dictionary).duplicate()
	var dv := Difficulty.normalize(String(s.get("difficulty", "normal")))
	difficulty = dv if dv != "" else "normal"
	return true


func current() -> Dictionary:
	var ch: Array = data.get("chapters", [])
	return ch[chapter] if chapter < ch.size() else {}


## 이 장의 앞 만화가 들어와 있는가. 없으면 "준비중"으로 보인다 — 그림을 넣으면(page_*.png) 저절로 사라진다.
func story_ready() -> bool:
	for st in current().get("intro", []):
		if st.has("comic") and not ComicBookViewer.exists(String(st["comic"])):
			return false
	return true


func finished() -> bool:
	return chapter >= (data.get("chapters", []) as Array).size()


func enter_battle(map_id: String) -> void:
	battle_map = map_id
	result = ""
	InkWipe.go(get_tree(), BATTLE_SCENE, String(current().get("battle_title", current().get("title", ""))))


## Called by the battle when it is decided; back to the world map after a pause.
func battle_over(win: bool, wait := 3.0) -> void:
	if not active:
		return
	if not win:
		pending_captures = []
	result = "win" if win else "lose"
	battle_map = ""
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	InkWipe.go(get_tree(), WORLD_SCENE)


## 진 전투를 바로 다시 한다 (쌓인 경험은 남는다).
func retry() -> void:
	pending_captures = []
	last_growth = []
	enter_battle(String(current().get("battle", battle_map)))


## 캠페인을 떠나 타이틀로 (마지막 저장까지만 남는다).
func leave() -> void:
	active = false
	battle_map = ""
	result = ""
	pending_captures = []


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F11:
		InkUI.toggle_fullscreen()


## After the world map has played the win steps.
func advance() -> void:
	last_growth = []
	last_rewards = apply_rewards(current())
	last_rewards.append_array(resolve_captures(current()))
	chapter += 1
	result = ""
	save()
