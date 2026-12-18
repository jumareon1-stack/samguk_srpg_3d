class_name EnemyAI
extends RefCounted
## 진영 AI — 두 층의 목표 (자세한 설명·예시: docs/적AI.md). 적군(side "enemy", battle._enemy_act)과
## 아군 자동 전투(side "player", battle.auto.act — 12장: 승리/패배 규칙을 거꾸로 읽은 목표, 조운 단기 돌파)가 함께 쓴다.
##
## 1) 시나리오 고정목표 (objective): 맵·시나리오가 정한 전략 목표. 전투 내내 바뀌지 않는다.
##    rules.ai.objective 로 적거나, 없으면 승리/패배 규칙에서 읽어 낸다.
##      kill:    [ids]          쓰러뜨릴 아군 장수 (패배 조건 dead → 유비 격살)
##      protect: [ids]          지킬 적 장수 (승리 조건 defeat/boss → 한현 보호)
##      block:   {ids, rect}    막을 아군과 목적지 (승리 조건 reach → 조운의 장판교 도달 저지)
##      breach:  rect           뚫고 들어갈 곳 (패배 조건 enemy_reach)
##      hold:    rect           내주면 안 되는 곳 (관문·성)
##      deadline: N             그 턴까지 끝내야 한다 (승리 조건 survive → N턴 안에 무너뜨려야)
## 2) 턴마다의 전술 목표: 적 차례가 시작될 때마다 판세(위치·HP·위협·교전 중인/무너진 그룹·약한 아군·
##    불/물·남은 턴)를 다시 읽어 군단 태세, 그룹마다의 임무, 부대마다의 표적을 다시 정한다. rules.ai 에 적은
##    그룹 명령·발동 조건은 첫 계획이자 제약·힌트다: 판세가 요구하면 플래너가 덮어쓴다 (매복이 일찍 터지고,
##    수비대가 영역을 벗어나 두목을 구한다). "locked": true 인 그룹·군단은 덮어쓰지 않는다.
##
## rules.ai 스키마 (모두 생략 가능):
##   objective: {kill?, protect?, block?, breach?, hold?, deadline?}           (위 1)
##   army: {stance: "attack"|"defend"|"hold_line"|"delay"|"retreat", target?, locked?,
##          when?: [{if: 조건, then: {stance?, target?, groups?: {그룹id: 명령 | {order, target…}}}}]}
##   groups: [{id, name?, units: [ids], order?: 명령 (기본 "army" = 군단 태세를 따름), target?, waypoint?,
##             radius?, trigger?: 조건, then?: 명령 | {order, target, waypoint, radius, trigger, then}, locked?}]
##   명령: advance(전진) guard(수비: target 영역/칸/유닛 둘레 radius) ambush(매복: 숨거나 멈춰 trigger 까지)
##        flank(우회: waypoint 를 거쳐 target 으로) reinforce(지원: target 그룹이 공격받거나 약해지면 합류)
##        pursue(추격: target 유닛) hold(고수: 제자리) retreat(후퇴: target 영역으로) siege(공성: target 성문)
##        delay(지연: 치고 빠지며 시간 끌기) block(봉쇄: 목적지로 가는 길목 차단 — 플래너가 정함)
##   target: 유닛 id | 그룹 id | [c, r] | [c0, r0, c1, r1]
##   조건 (사전의 키는 모두 만족해야 참, 배열은 하나라도 참이면 참):
##     turn: N (N턴부터) · player_in_rect: rect · player_near: N (그룹 부대 N칸 안에 아군) ·
##     group_hp_below: 0.5 · group: id (다른 그룹을 두고 판정) · army_hp_below: 0.4 ·
##     unit_dead: id | [ids] · attacked: true (지난 차례 뒤 그룹이 피해를 입음) · gate_broken: [c, r] · any: [조건…]
## 유닛마다 "ai": {role?: "leader"|"skirmisher"|"bodyguard"|"sniper"|"healer"|"support", of?: 호위할 id,
##                focus?: 노릴 유닛 id·병종·계열, retreat_hp?: 0.3, hold_until?: 조건,
##                style?: 지휘 성향 | [성향…] (balanced cautious ambush raider stalwart reckless fire), risk?: -1..1}
## 지휘관 성향 (8장): data/ai_personality.json → 없으면 능력·특성에서 추정. 그룹·군단 지휘관의 성향이 명령을 물들인다.
## 사기: meta "morale"(0~100)이 낮으면 일찍 물러나고, meta "routed" 면 가장자리로 달아난다.
## 의도 미리보기 (9장): intents() — 아무것도 바꾸지 않고 적 부대마다 {unit_id, target_unit_id, dest_cell, action, tactic_id?}.
## 저지와 무리 (docs/적AI.md 7장): 물러나기 전에 목표를 내주는지 따지고 (denial — 조운의 도착 턴, 두목·성문·요지),
## 내준다면 다쳐도 막는 칸에서 버틴다. 위험 감수 성향(risk_of: 무력·특성·주장 여부·남은 턴·조운과의 거리·난수)과
## 목표가 걸린 기회(opportunity: 죽여야 할 장수·조운 막타)가 합쳐 1 이상이면 위험·영역을 무시하고 돌격한다.
## 결단은 "[AI] 턴 N 결단: …" 로그와 화면 메시지로 남는다. block 에 name 을 주면 로그에 그 이름 ("장판교 돌파").

const ORDER_NAME := {"advance": "전진", "guard": "수비", "ambush": "매복", "flank": "우회", "reinforce": "지원",
	"pursue": "추격", "hold": "고수", "retreat": "후퇴", "siege": "공성", "delay": "지연", "block": "봉쇄",
	"army": "군단 태세", "fallback": "물러남", "bodyguard": "호위",
	"lure": "유인", "pocket": "합공", "sortie": "출격", "sortie_back": "복귀"}
const ORDERS := ["army", "advance", "guard", "ambush", "flank", "reinforce", "pursue", "hold", "retreat", "siege", "delay", "block"]
const STANCE_NAME := {"attack": "공격", "defend": "방어", "hold_line": "전선 고수", "delay": "지연", "retreat": "후퇴"}
const STANCES := ["attack", "defend", "hold_line", "delay", "retreat"]
const STANCE_ORDER := {"attack": "advance", "defend": "guard", "hold_line": "hold", "delay": "delay", "retreat": "retreat"}
const ROLE_NAME := {"": "(없음)", "leader": "지휘", "skirmisher": "유격", "bodyguard": "호위", "sniper": "저격(거리 유지)",
	"healer": "치료", "support": "지원"}
const RANGED := ["archer", "crossbow", "horse_archer"]

var b                                   # the battle (battle.gd, or a test double with the same helpers)
var side := "enemy"                     # 이 플래너가 지휘하는 진영 ("enemy" 적군 / "player" 아군 자동 전투)
var foe := "player"
var _mine: Array = []                   # 아군 진영일 때 목적지로 달릴 부대 (승리 조건 reach — 조운)
var _recruit := {}                      # 등용할 수 있는 적장 gid (data/campaign/*.json "recruit") — 포획을 노린다
var objective := {}
var army := {}
var groups: Array = []
var by_unit := {}                       # unit id -> group
var unit_ai := {}                       # unit id -> per-unit "ai" dict from the map
var home := {}                          # unit id -> start cell
var turn_planned := -1
var log_on := false
var plan_line := ""                     # short Korean line for the screen
var all_in := false
var sally := false

var _hp_prev := {}
var _hp_total_prev := -1
var _stall := 0
var _foes: Array = []
var _threat := {}                       # cell -> [player units that can hit it next player phase]
var _fields := {}
var _focus := {}                        # group id -> target unit
var _raw := {}
var _when_done := {}
var _latched := {}                      # unit id -> hold_until fired
var _runner = null
var _runner_path: Array = []            # [[cell, runner move cost from where he stands]]
var _seen_max := {}                     # unit id -> max hp (group strength)
var score: BattleScore                  # 전투 점수 (battle._score()) — 개인 전술 적응의 근거
var adapt := {}                         # unit id -> "cautious" 신중 | "spearhead" 선봉
var _spread := false                    # 계책·불에 많이 맞았다 — 흩어진다
var _hunt = null                        # 우리 손실의 큰 몫을 낸 아군 부대 — 몰아친다
var _avoid = null                       # 그 부대가 원거리라면 사거리를 피한다
var _star = null                        # 아군 최고 수훈 부대
var _adapt_log := PackedStringArray()
var _runner_len := -1
var _risk := {}                         # unit id -> 이번 차례의 무리 성향 (risk_of)
var _rt := {}                           # 조운 도착 턴 계산 캐시 (occupied hash -> turns)
var notes := PackedStringArray()        # 이번 차례의 결단 (사수·무리한 돌격) — [AI] 로그와 화면
## 지휘관 성향 (data/ai_personality.json, 유닛 ai.style/ai.risk 로 덮어씀; 없으면 능력·특성에서 추정)
const STYLES := ["balanced", "cautious", "ambush", "raider", "stalwart", "reckless", "fire"]
var P: Dictionary                       # 조정값 data/rules/ai.json (AIRules.ai, 난이도 ai_level 반영)
var SA: Dictionary                      # 점수 적응 문턱 data/rules/score.json "adapt"
var SP: Dictionary                      # 목표 점수 data/rules/score.json
var _pers := {}                         # unit id -> {styles, risk, src}
var _preview := false                   # intents(): 아무것도 움직이거나 바꾸지 않는 미리보기 중
var _edge: Array = []
var ground: AIGround                    # 지형 전술: 도하 유인·합공, 성문 출격 (scripts/ai_ground.gd, 13장)


func _init(battle, side_ := "enemy") -> void:
	b = battle
	side = side_
	foe = "player" if side == "enemy" else "enemy"
	var lv: int = int(b.get_meta("ai_level", -1)) if b is Object and b.has_meta("ai_level") else -1
	P = AIRules.ai(lv)
	SP = AIRules.score()
	SA = SP["adapt"]
	army = {"stance": "attack", "target": null, "when": [], "locked": false}
	var R: Dictionary = b.grid.rules
	var A: Dictionary = R.get("ai", {}) if R.get("ai") is Dictionary and side == "enemy" else {}
	for d in b.grid.units:
		if d is Dictionary and String(d.get("side", "")) == side:
			if d.get("ai") is Dictionary:
				unit_ai[String(d["id"])] = d["ai"]
			home[String(d["id"])] = Vector2i(int(d["tile"][0]), int(d["tile"][1]))
	for u in b.units:
		if u.side == side:
			home[u.id] = u.cell
	objective = infer_objective(R) if side == "enemy" else infer_player_objective(R)
	if side == "player":
		if int(objective.get("survive", 0)) > 0:
			army["stance"] = "defend"
		_recruit = _recruit_gids()
		for ev in b.grid.events:                  # 표적이 아직 숨어 있으면 그를 불러낼 적장부터 (화웅 → 여포)
			if ev.has("unit_dead") and ev.get("spawn", []).any(func(id): return objective["kill"].has(id)):
				objective["kill"].append(String(ev["unit_dead"]))
	if A.get("objective") is Dictionary:
		for k in A["objective"]:
			objective[k] = A["objective"][k]
	if A.get("army") is Dictionary:
		for k in A["army"]:
			army[k] = A["army"][k]
	if not String(army["stance"]) in STANCES:
		army["stance"] = "attack"
	var res = b.get("_reserve")
	for gd in A.get("groups", []):
		if gd is Dictionary:
			var g := _new_group(gd, false)
			g["had_hidden"] = res is Dictionary and g["units"].any(func(id): return res.has(id))
	_adopt_new()
	ground = AIGround.new(self)
	var args = b.get("_args")
	log_on = args is Dictionary and (args.has("autoplay") or args.has("ai_log"))


## 시나리오 고정목표를 승리/패배 규칙에서 읽어 낸다.
static func infer_objective(R: Dictionary) -> Dictionary:
	var o := {"kill": [], "protect": [], "block": {}, "breach": [], "hold": [], "deadline": 0, "protect_boss": false}
	for c in R.get("win", [{"type": "boss"}, {"type": "rout"}]):
		match String(c.get("type", "")):
			"defeat":
				o["protect"].append_array(c.get("ids", []))
			"boss":
				o["protect_boss"] = true
			"reach":
				o["block"] = {"ids": c.get("ids", []), "rect": c["rect"]}
			"survive":
				o["deadline"] = int(c.get("turns", 0))
	for c in R.get("lose", [{"type": "dead", "ids": [String(R.get("commander", "caocao"))]}]):
		match String(c.get("type", "")):
			"dead":
				o["kill"].append_array(c.get("ids", []))
			"enemy_reach":
				o["breach"] = c["rect"]
	return o


## 아군 진영의 고정목표 (승리/패배 규칙을 거꾸로 읽는다):
##   kill: 승리 조건 defeat 의 적장, kill_boss: boss 승리 (두목들) — 몰아친다
##   reach: {ids, rect} 승리 조건 reach — 그 부대가 목적지로 단기 돌파, 나머지는 길을 연다
##   survive: N 승리 조건 survive — 방어선을 치고 다친 부대를 돌리며 반격
##   protect: 패배 조건 dead 의 장수 (유비·조운) — 몸을 사린다
##   hold: 패배 조건 enemy_reach 의 영역 — 내주지 않는다
##   deadline: turn_limit — 그 안에 이겨야 한다 (다급해진다)
static func infer_player_objective(R: Dictionary) -> Dictionary:
	var o := {"kill": [], "kill_boss": false, "protect": [], "block": {}, "reach": {}, "breach": [], "hold": [], "deadline": 0, "survive": 0, "protect_boss": false}
	for c in R.get("win", [{"type": "boss"}, {"type": "rout"}]):
		match String(c.get("type", "")):
			"defeat":
				o["kill"].append_array(c.get("ids", []))
			"boss":
				o["kill_boss"] = true
			"reach":
				o["reach"] = {"ids": c.get("ids", []), "rect": c["rect"]}
			"survive":
				o["survive"] = int(c.get("turns", 0))
	for c in R.get("lose", [{"type": "dead", "ids": [String(R.get("commander", "caocao"))]}]):
		match String(c.get("type", "")):
			"dead":
				o["protect"].append_array(c.get("ids", []))
			"enemy_reach":
				o["hold"] = c["rect"]
	if int(o["survive"]) == 0:
		o["deadline"] = int(R.get("turn_limit", 0))
	return o


static func _recruit_gids() -> Dictionary:
	var out := {}
	var dir := DirAccess.open("res://data/campaign")
	if dir == null:
		return out
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var t := FileAccess.get_file_as_string("res://data/campaign/" + f)
		var rx := RegEx.create_from_string("\"recruit\"\\s*:\\s*\\[([^\\]]*)\\]")
		for m in rx.search_all(t):
			for id in m.get_string(1).split(","):
				var g := id.strip_edges().trim_prefix("\"").trim_suffix("\"")
				if g != "":
					out[g] = true
	return out


func is_runner(u) -> bool:
	return side == "player" and _mine.has(u)


# ------------------------------------------------------------------ groups

func _new_group(d: Dictionary, auto: bool) -> Dictionary:
	var g := {"id": String(d.get("id", "g%d" % groups.size())), "name": String(d.get("name", "")), "units": [],
		"order": String(d.get("order", "army")), "target": d.get("target"), "waypoint": d.get("waypoint"),
		"radius": int(d.get("radius", -1)), "trigger": d.get("trigger"), "then": d.get("then"),
		"locked": bool(d.get("locked", false)), "auto": auto, "sprung": false, "flank_done": false,
		"lure": bool(d.get("lure", true)), "sortie": bool(d.get("sortie", true)),
		"active": false, "committed": false, "wait": 0, "cur": {}, "alive": 0, "ratio": 1.0,
		"attacked": false, "engaged": false, "limit": -1.0, "spawned": false}
	if not String(g["order"]) in ORDERS:
		g["order"] = "army"
	for id in d.get("units", []):
		g["units"].append(String(id))
		by_unit[String(id)] = g
	groups.append(g)
	return g


func group(id: String) -> Dictionary:
	for g in groups:
		if g["id"] == id:
			return g
	return {}


## Enemy units no group owns yet (all of them on a map without rules.ai, reinforcements later) are
## clustered by proximity into groups of their own: units that hold their camp (hold, boss, a VIP the
## scenario protects) guard it; the rest follow the army stance.
func _adopt_new() -> void:
	var loose: Array = []
	for u in b.units:
		if u.side == side and u.hp > 0 and not by_unit.has(u.id):
			loose.append(u)
			if not home.has(u.id):
				home[u.id] = u.cell
	if loose.is_empty():
		return
	var later := turn_planned >= 0
	var turtle := side == "enemy" or int(objective.get("survive", 0)) > 0
	var anchors := loose.filter(func(u): return u.hold or (turtle and (u.is_boss or _is_vip(u))))
	var mobile := loose.filter(func(u): return not anchors.has(u))
	for cl in _cluster(anchors, 3):
		var g := _new_group({"id": "auto%d" % groups.size(), "name": _lead_of(cl).display_name + " 수비대", "order": "guard", "radius": 3}, true)
		for u in cl:
			g["units"].append(u.id)
			by_unit[u.id] = g
	for cl in _cluster(mobile, 4):
		var g := _new_group({"id": "auto%d" % groups.size(), "name": _lead_of(cl).display_name + (" 원군" if later else " 부대"), "order": "army"}, true)
		for u in cl:
			g["units"].append(u.id)
			by_unit[u.id] = g


static func _cluster(us: Array, link: int) -> Array:
	var out: Array = []
	var left := us.duplicate()
	while not left.is_empty():
		var cl: Array = [left.pop_front()]
		var i := 0
		while i < cl.size():
			for j in range(left.size() - 1, -1, -1):
				if BattleGrid.manhattan(cl[i].cell, left[j].cell) <= link:
					cl.append(left[j])
					left.remove_at(j)
			i += 1
		out.append(cl)
	return out


static func _lead_of(us: Array):
	var best = us[0]
	for u in us:
		if (u.is_boss and not best.is_boss) or (u.is_boss == best.is_boss and u.max_hp * u.atk > best.max_hp * best.atk):
			best = u
	return best


func _members(g: Dictionary) -> Array:
	var out: Array = []
	for u in b.units:
		if u.hp > 0 and u.side == side and g["units"].has(u.id):
			out.append(u)
	return out


func _reserve_of(g: Dictionary) -> Array:
	var out: Array = []
	var res = b.get("_reserve")
	if res is Dictionary:
		for id in g["units"]:
			if res.has(id):
				out.append(id)
	return out


## Where the group is: its living units, or where its hidden units lie in wait.
func _member_cells(g: Dictionary) -> Array:
	var out: Array = []
	for u in _members(g):
		out.append(u.cell)
	var res = b.get("_reserve")
	for id in _reserve_of(g):
		var t: Array = res[id]["tile"]
		out.append(Vector2i(int(t[0]), int(t[1])))
	return out


func _is_vip(u) -> bool:
	return u.side == side and (objective.get("protect", []).has(u.id) or (bool(objective.get("protect_boss", false)) and u.is_boss))


func _vips() -> Array:
	return b.units.filter(func(u): return u.hp > 0 and _is_vip(u))


func _unit(id: String):
	for u in b.units:
		if u.id == id:
			return u
	return null


# ------------------------------------------------------------------ conditions

func cond(c, g: Dictionary) -> bool:
	if c == null:
		return false
	if c is bool:
		return c
	if c is Array:
		for x in c:
			if cond(x, g):
				return true
		return false
	if not c is Dictionary:
		return false
	var gg := g
	if c.has("group"):
		gg = group(String(c["group"]))
	for k in c:
		var v = c[k]
		match String(k):
			"turn":
				if int(b.turn) < int(v):
					return false
			"player_in_rect":
				if not _foes.any(func(f): return _in_rect(f.cell, v)):
					return false
			"player_near":
				var cells := _member_cells(gg) if not gg.is_empty() else []
				var ok := false
				for f in _foes:
					for c2 in cells:
						if BattleGrid.manhattan(f.cell, c2) <= int(v):
							ok = true
				if not ok:
					return false
			"group_hp_below":
				if gg.is_empty() or float(gg["ratio"]) >= float(v):
					return false
			"army_hp_below":
				if _army_ratio() >= float(v):
					return false
			"unit_dead":
				for id in (v if v is Array else [v]):
					var u = _unit(String(id))
					var res = b.get("_reserve")
					if (u != null and u.hp > 0) or (u == null and res is Dictionary and res.has(String(id))):
						return false
			"attacked":
				if gg.is_empty() or bool(gg["attacked"]) != bool(v):
					return false
			"wind":                                  # 동남풍(맵 규칙 wind_turn)이 불기 시작했다
				if b.land.wind_on != bool(v):
					return false
			"gate_broken":
				if v is Array and b.grid.gates.has(_cell(v)):
					return false
			"any":
				if not cond(v, gg):
					return false
	return true


static func _in_rect(c: Vector2i, r) -> bool:
	if not r is Array or r.size() < 4:
		return false
	return c.x >= int(r[0]) and c.y >= int(r[1]) and c.x <= int(r[2]) and c.y <= int(r[3])


func _army_ratio() -> float:
	var hp := 0.0
	var mx := 0.0
	for u in b.units:
		if u.side == side:
			mx += float(_seen_max.get(u.id, u.max_hp))
			hp += maxf(0.0, u.hp)
	return hp / maxf(mx, 1.0)


# ------------------------------------------------------------------ per-turn plan (전술 목표)

## Re-plans at the start of each enemy phase. Returns the ids of hidden ambushers whose trigger fired
## (the caller spawns them).
func plan_phase() -> Array:
	turn_planned = int(b.turn)
	_adopt_new()
	_foes = b.units.filter(func(u): return u.hp > 0 and u.side == foe)
	_fields.clear()
	_raw.clear()
	_focus.clear()
	_risk.clear()
	_rt.clear()
	notes = PackedStringArray()
	_threat = _threat_map()
	_observe()
	_eval_army()
	var prev_cur := {}
	for g in groups:
		prev_cur[g["id"]] = g["cur"]
	_plan_runner()
	_mine = []
	var rc = objective.get("reach", {})
	if side == "player" and rc is Dictionary and rc.get("rect") is Array:
		var ids: Array = rc.get("ids", [])
		_mine = b.units.filter(func(u): return u.hp > 0 and u.side == side and (ids.is_empty() or ids.has(u.id)))
	_score_turn(prev_cur)
	_adapt_plan()
	var spawn: Array = []
	for g in groups:
		_plan_group(g)
		if bool(g["sprung"]) and not bool(g["spawned"]):
			g["spawned"] = true
			spawn.append_array(_reserve_of(g))
	ground.plan()
	for g in groups:
		_plan_cohesion(g)
		_choose_focus(g)
	for g in groups:
		if bool(g.get("regroup", false)) and not all_in:
			g["committed"] = false               # 재집결: 다시 대열을 맞춰 함께 친다
			g["wait"] = 0
	_report()
	for u in b.units:
		_hp_prev[u.id] = u.hp
	return spawn


func _observe() -> void:
	var total := 0
	for u in b.units:
		total += maxi(u.hp, 0)
		if u.side == side and not _seen_max.has(u.id):
			_seen_max[u.id] = u.max_hp
	_stall = _stall + 1 if total == _hp_total_prev else 0
	_hp_total_prev = total
	for g in groups:
		var ms := _members(g)
		var hp := 0.0
		var mx := 0.0
		var hit := false
		for id in g["units"]:
			var u = _unit(id)
			if u == null:
				continue
			mx += float(_seen_max.get(id, u.max_hp))
			hp += maxf(0.0, u.hp)
			if _hp_prev.has(id) and u.hp < int(_hp_prev[id]):
				hit = true
		g["alive"] = ms.size()
		g["ratio"] = hp / mx if mx > 0.0 else 1.0
		g["attacked"] = hit
		g["engaged"] = hit or ms.any(func(u): return _threat.has(u.cell))


func _eval_army() -> void:
	var when: Array = army.get("when", []) if army.get("when") is Array else []
	for i in when.size():
		if _when_done.has(i) or not when[i] is Dictionary or not cond(when[i].get("if"), {}):
			continue
		_when_done[i] = true
		var t: Dictionary = when[i].get("then", {}) if when[i].get("then") is Dictionary else {}
		if t.has("stance") and String(t["stance"]) in STANCES:
			army["stance"] = String(t["stance"])
		if t.has("target"):
			army["target"] = t["target"]
		if t.get("groups") is Dictionary:
			for gid in t["groups"]:
				var g := group(String(gid))
				if not g.is_empty():
					_set_order(g, t["groups"][gid])
	all_in = false
	sally = false
	if bool(army.get("locked", false)):
		return
	var dl := int(objective.get("deadline", 0))
	if dl > 0 and int(b.turn) >= dl - 1:
		all_in = true                                    # 버티기 맵: 시간이 다 되어 간다 — 총공격
	var tl := int(b.grid.rules.get("turn_limit", 0))
	var ast := _army_style()
	var ss := int(P["sally_stall"])
	var need := ss + 2 if ast == "cautious" else (maxi(1, ss - 1) if ast == "reckless" else ss)
	if _stall >= need and not (tl > 0 and dl == 0 and int(b.turn) > tl - 2):
		sally = true                                     # 오래 아무 일도 없다 — 버티던 부대도 나선다
	# 아군은 턴 제한이 있으면 방어로 돌아서지 않는다 (지키기만 하면 시간 초과로 진다)
	if not (side == "player" and tl > 0) and String(army["stance"]) == "attack" and _army_ratio() < float(P["retreat_army_ratio"]) and not _vips().is_empty() and not all_in:
		army["stance"] = "defend"                        # 군단이 무너졌다 — 남은 병력으로 두목을 지킨다
		army["target"] = _vips()[0].id


## Replaces a group's standing order (a trigger's then, an army rule).
func _set_order(g: Dictionary, t) -> void:
	var d: Dictionary = {"order": t} if t is String else (t if t is Dictionary else {"order": "advance"})
	g["order"] = String(d.get("order", "advance")) if String(d.get("order", "advance")) in ORDERS else "advance"
	for k in ["target", "waypoint", "trigger", "then"]:
		g[k] = d.get(k)
	g["radius"] = int(d.get("radius", -1))
	g["flank_done"] = false
	g["active"] = false
	g["committed"] = false
	g["wait"] = 0


## A map event changes a group's order (events[].orders).
func give_order(gid: String, t) -> void:
	var g := group(gid)
	if not g.is_empty():
		_set_order(g, t)


func _plan_group(g: Dictionary) -> void:
	if int(g["alive"]) == 0 and _reserve_of(g).is_empty():
		g["cur"] = {}
		return
	var trig = g["trigger"]
	if String(g["order"]) == "ambush" and trig == null:
		trig = [{"player_near": 3}, {"attacked": true}]
	if trig != null and cond(trig, g):
		_set_order(g, g["then"] if g["then"] != null else "advance")
		g["sprung"] = true
	var cur := {"order": String(g["order"]), "target": g["target"], "waypoint": g["waypoint"], "radius": int(g["radius"]), "why": ""}
	if cur["order"] == "army":
		cur["order"] = STANCE_ORDER[String(army["stance"])]
		cur["target"] = army.get("target")
		cur["why"] = "군단 태세"
	match String(cur["order"]):
		"pursue":
			var t = _unit(String(cur["target"])) if cur["target"] is String else null
			if t == null or t.hp <= 0:
				cur["order"] = "advance"
				cur["target"] = null
		"siege":
			if not (cur["target"] is Array and b.grid.gates.has(_cell(cur["target"]))):
				cur["order"] = "advance"
				cur["target"] = null
		"flank":
			var wp := _target_cells(cur["waypoint"], g)
			var fms := _members(g)
			var near := fms.filter(func(u): return wp.any(func(c): return BattleGrid.manhattan(u.cell, c) <= 2))
			if wp.is_empty() or (not fms.is_empty() and near.size() * 2 >= fms.size()) or bool(g["engaged"]):
				g["flank_done"] = true
			if bool(g["flank_done"]):
				cur["order"] = "advance"
				cur["why"] = "우회 끝"
		"reinforce":
			var tg := group(String(cur["target"])) if cur["target"] is String else {}
			if not tg.is_empty() and (bool(tg["engaged"]) or float(tg["ratio"]) < 0.7 or int(tg["alive"]) == 0):
				g["active"] = true
			if bool(g["active"]) or bool(g["engaged"]):
				cur["active"] = true
	if bool(g["locked"]):
		g["cur"] = cur
		return
	var o := String(cur["order"])
	var ms := _members(g)
	# 매복: 적이 코앞을 지나가면 신호를 기다리지 않고 덮친다
	var mc := _member_cells(g)
	# 숨어 있던 복병이 맵 이벤트로 이미 나타났다 — 기다리지 않는다
	if o == "ambush" and bool(g.get("had_hidden", false)) and _reserve_of(g).is_empty() and not ms.is_empty():
		_set_order(g, g["then"] if g["then"] != null else "advance")
		g["sprung"] = true
		g["spawned"] = true
		cur = {"order": String(g["order"]), "target": g["target"], "waypoint": g["waypoint"], "radius": int(g["radius"]), "why": "복병 출현"}
		o = String(cur["order"])
	if o == "ambush" and _foes.any(func(f): return mc.any(func(c): return BattleGrid.manhattan(c, f.cell) <= 2)):
		_set_order(g, g["then"] if g["then"] != null else "advance")
		g["sprung"] = true
		cur = {"order": String(g["order"]), "target": g["target"], "waypoint": g["waypoint"], "radius": int(g["radius"]), "why": "매복 발동"}
		o = String(cur["order"])
	var has_vip := ms.any(func(u): return _is_vip(u))
	var gst := _style_of_group(g)
	g["style"] = gst
	if (all_in or (sally and not has_vip and gst != "stalwart")) and o in ["guard", "hold", "ambush", "reinforce", "delay"]:
		cur = {"order": "advance", "target": null, "radius": -1, "why": "총공격" if all_in else "출격"}
		o = "advance"
	# 두목 구원: 지킬 장수에게 적이 닿으면 가까운 수비·예비 병력이 달려간다
	for v in _vips():
		if has_vip or ms.is_empty() or not o in ["guard", "hold", "reinforce", "delay", "advance"]:
			break
		var danger := _foes.filter(func(f): return BattleGrid.manhattan(f.cell, v.cell) <= b._move_of(f) + f.attack_range + 1)
		if danger.is_empty():
			continue
		var gc := _centroid(ms)
		if BattleGrid.manhattan(gc, v.cell) <= 9 and not (o == "advance" and bool(g["engaged"])):
			cur = {"order": "guard", "target": v.id, "radius": 2, "why": "%s 구원" % v.display_name}
			o = "guard"
			break
	# 지휘관 성향: 맹진형 수비대는 적이 다가오면 참지 못하고 나서고, 매복형은 조용한 수비를 매복으로 바꾼다
	if gst == "reckless" and o in ["guard", "hold", "delay"] and not has_vip and _foes.any(func(f): return mc.any(func(c): return BattleGrid.manhattan(c, f.cell) <= 3)):
		cur = {"order": "advance", "target": null, "radius": -1, "why": "%s 성급히 출격" % _lead_of(ms).display_name}
		o = "advance"
	if gst == "ambush" and o == "guard" and bool(g["auto"]) and not bool(g["engaged"]) and not _foes.any(func(f): return mc.any(func(c): return BattleGrid.manhattan(c, f.cell) <= 6)):
		cur = {"order": "ambush", "target": null, "radius": -1, "why": "매복 성향"}
		o = "ambush"
	# 무너진 선봉은 두목 곁으로 물러나 다시 모인다 (신중형은 일찍, 맹진형은 늦게, 사수형은 물러나지 않는다)
	var broken := 0.6 if gst == "cautious" else (0.2 if gst == "reckless" else 0.4)
	if o == "advance" and float(g["ratio"]) < broken and not has_vip and not all_in and gst != "stalwart":
		var vs := _vips()
		if not vs.is_empty() and _group_denies(ms):
			_note("%s: 무너졌지만 물러나면 %s 허용 → 버팀" % [String(g["name"]) if String(g["name"]) != "" else String(g["id"]), _goal_name() + " 돌파"])
		elif not vs.is_empty() and BattleGrid.manhattan(_centroid(ms), vs[0].cell) <= 14:
			cur = {"order": "guard", "target": vs[0].id, "radius": 2, "why": "패잔 집결"}
			o = "guard"
	# 봉쇄: 목적지로 달리는 아군을 길목에서 막는다
	if o == "advance" and _runner != null and cur["target"] == null:
		cur["order"] = "block"
		cur["why"] = "%s 저지" % _runner.display_name
	if String(cur["order"]) != String(g.get("cur", {}).get("order", "")):
		g["committed"] = false
		g["wait"] = 0
	g["cur"] = cur


func _centroid(us: Array) -> Vector2i:
	if us.is_empty():
		return Vector2i.ZERO
	var s := Vector2.ZERO
	for u in us:
		s += Vector2(u.cell)
	s /= us.size()
	var best: Vector2i = us[0].cell
	for u in us:
		if Vector2(u.cell).distance_to(s) < Vector2(best).distance_to(s):
			best = u.cell
	return best


static func _cell(a) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))


## Cells a target names: a unit id (where it stands), a group id (its units), [c, r] or a rect.
func _target_cells(t, g: Dictionary) -> Array:
	var out: Array = []
	if t is String:
		var u = _unit(t)
		if u != null and u.hp > 0:
			out.append(u.cell)
			return out
		var tg := group(t)
		if not tg.is_empty():
			return _member_cells(tg)
		return out
	if t is Array and t.size() == 2:
		out.append(_cell(t))
	elif t is Array and t.size() >= 4:
		for x in range(maxi(0, int(t[0])), mini(b.grid.cols - 1, int(t[2])) + 1):
			for y in range(maxi(0, int(t[1])), mini(b.grid.rows - 1, int(t[3])) + 1):
				out.append(Vector2i(x, y))
	return out


func _home_cells(g: Dictionary) -> Array:
	var out: Array = []
	for id in g["units"]:
		if home.has(id):
			out.append(home[id])
	return out


## Objective points for the last round (전투 점수의 목표 몫): enemies holding their post (guard/hold/ambush),
## the blockers while the runner gains no ground, the runner for each step closer, players still standing on
## a survive map.
func _score_turn(prev_cur: Dictionary) -> void:
	if score == null and b.has_method("_score"):
		score = b._score()
	if score == null:
		return
	var rl := _runner_path.size() if _runner != null else -1
	var gained := _runner_len >= 0 and rl >= 0 and rl < _runner_len
	if gained:
		score.objective(_runner, float(SP["runner_step"]) * (_runner_len - rl), "runner")
	_runner_len = rl
	if turn_planned > 1:
		for g in groups:
			var o := String(prev_cur.get(g["id"], {}).get("order", ""))
			for u in _members(g):
				if o in ["guard", "hold", "ambush"]:
					score.objective(u, float(SP["post_turn"]), "post")
				elif o == "block" and rl >= 0 and not gained:
					score.objective(u, float(SP["block_turn"]), "block")
		if side == "enemy" and int(objective.get("deadline", 0)) > 0:
			for f in _foes:
				score.objective(f, float(SP["survive_turn"]), "survive")
	if side == "enemy" or b.get("_ai") == null:          # 라운드마다 한 번 (두 진영 플래너가 함께 돌 때)
		score.snapshot()


## Individual tactics from the score flow (last two rounds): a unit that only bleeds turns cautious, a
## unit that scores well spearheads, a group losing men without kills or assists regroups and focus-fires;
## heavy losses to tactics/fire make the army spread out, a player unit doing most of the harm is hunted
## (and its range avoided if it shoots), and the player's best scorer is marked.
func _adapt_plan() -> void:
	adapt.clear()
	_adapt_log = PackedStringArray()
	_spread = false
	_hunt = null
	_avoid = null
	_star = null
	if score == null or turn_planned <= 1:
		return
	for u in b.units:
		if u.side != side or u.hp <= 0:
			continue
		var r := score.recent(u, int(SA["window"]))
		var ratio := float(u.hp) / maxf(1.0, u.max_hp)
		if float(r["taken"]) >= float(SA["cautious_taken"]) * u.max_hp and float(r["dealt"]) < float(r["taken"]) * float(SA["cautious_dealt"]) and int(r["k"]) == 0:
			adapt[u.id] = "cautious"
			_adapt_log.append("%s 신중" % u.display_name)
		elif float(r["score"]) >= float(SA["spearhead_score"]) and ratio >= float(SA["spearhead_hp"]):
			adapt[u.id] = "spearhead"
			_adapt_log.append("%s 선봉" % u.display_name)
	for g in groups:
		g["regroup"] = false
		var d := 0
		var ka := 0
		for id in g["units"]:
			var u = _unit(id)
			if u == null:
				continue
			var r := score.recent(u, int(SA["window"]))
			d += int(r["d"])
			ka += int(r["k"]) + int(r["a"])
		if d >= 1 and ka == 0 and int(g["alive"]) >= 2:
			g["regroup"] = true
			_adapt_log.append("%s 재집결·집중" % (String(g["name"]) if String(g["name"]) != "" else String(g["id"])))
	var L := score.losses(side, int(SA["window"]))
	var tot := float(L["total"])
	if tot >= float(SA["spread_losses"]):
		var tk := float(L["by_kind"].get("tactic", 0.0)) + float(L["by_kind"].get("fire", 0.0))
		if tk / tot >= float(SA["spread_share"]):
			_spread = true
			_adapt_log.append("산개(계책·불)")
		var best := ""
		var bv := 0.0
		for id in L["by_src"]:
			if float(L["by_src"][id]) > bv:
				bv = float(L["by_src"][id])
				best = String(id)
		var hu = _unit(best) if best != "" else null
		if hu != null and hu.hp > 0 and hu.side == foe and bv / tot >= float(SA["hunt_share"]):
			_hunt = hu
			_adapt_log.append("%s 몰아치기" % hu.display_name)
			if TroopRules.klass(hu.troop) in RANGED or hu.attack_range >= 2:
				_avoid = hu
	var st = score.top(foe)
	if st != null and BattleScore.total(score.rec(st)) >= float(SA["star_score"]):
		_star = st


## The runner of a block objective (조운) and his shortest way to the goal.
func _plan_runner() -> void:
	_runner = null
	_runner_path = []
	var bl = objective.get("block", {})
	if not bl is Dictionary or not bl.get("rect") is Array:
		return
	var ids: Array = bl.get("ids", [])
	var rect: Array = bl["rect"]
	var goal := _target_cells(rect, {})
	var best_d := 1 << 30
	for f in _foes:
		if not ids.is_empty() and not ids.has(f.id):
			continue
		var fd := dist_field(f, goal, {})
		var d := int(fd.get(f.cell, 1 << 29))
		if d < best_d:
			best_d = d
			_runner = f
			var cur: Vector2i = f.cell
			var path: Array = []
			var guard := 0
			while int(fd.get(cur, 0)) > 0 and guard < 200:
				guard += 1
				var nb := cur
				for dd in BattleGrid.DIRS:
					if fd.has(cur + dd) and int(fd[cur + dd]) < int(fd.get(nb, 1 << 29)):
						nb = cur + dd
				if nb == cur:
					break
				cur = nb
				path.append([cur, d - int(fd[cur])])
			_runner_path = path


## Walk the group together: while not in contact, nobody runs ahead of where the rearmost member
## (not a hopeless straggler) can get this turn; once most can reach the fight (or they waited at the
## staging line for two turns, or are hit) the group commits and charges as one.
func _plan_cohesion(g: Dictionary) -> void:
	g["limit"] = -1.0
	var cur: Dictionary = g["cur"]
	if cur.is_empty():
		return
	var o := String(cur["order"])
	if not (o in ["advance", "flank", "pursue", "block"] or (o == "reinforce" and bool(cur.get("active", false)))):
		return
	var ms := _members(g)
	if ms.size() < 2:
		g["committed"] = true
		return
	if bool(g["committed"]):
		return
	var can := 0
	for u in ms:
		var r: Dictionary = b.grid.reachable(u.cell, b._move_of(u), b.land.walls(b._cells_of(foe)), b._cost_fn(u))
		for s in r:
			if _threat.has(s) or _foes.any(func(f): return BattleGrid.manhattan(s, f.cell) <= b._range_of(u, s)):
				can += 1
				break
	var gst := String(g.get("style", "balanced"))
	if gst == "raider":
		g["committed"] = true                          # 기습형: 대열을 기다리지 않고 들이친다
		return
	var CO: Dictionary = P["cohesion"]
	var share := float(CO["commit_share"]) + (0.2 if gst == "cautious" else 0.0)
	var mw := int(CO["max_wait"]) + (1 if gst == "cautious" else 0)
	if bool(g["attacked"]) or float(can) >= float(ms.size()) * share or int(g["wait"]) >= mw or all_in:
		g["committed"] = true
		return
	if can > 0:
		g["wait"] = int(g["wait"]) + 1
	var ds: Array = []
	for u in ms:
		var fd := _goal_field(u, cur, g)
		ds.append([float(fd.get(u.cell, 999)), float(b._move_of(u))])
	var sorted := ds.map(func(x): return x[0])
	sorted.sort()
	var med: float = sorted[sorted.size() / 2]
	var lim := 0.0
	for x in ds:
		if x[0] - med <= 2.0 * x[1] and x[0] < 900.0:
			lim = maxf(lim, x[0] - x[1])
	g["limit"] = maxf(0.0, lim - 1.0)


## The group's focus target: the foe its members can hurt most this turn, killable ones first.
func _choose_focus(g: Dictionary) -> void:
	var ms := _members(g)
	var best = null
	var bv := 0.0
	for t in _foes:
		var pot := 0.0
		for m in ms:
			if BattleGrid.manhattan(m.cell, t.cell) <= b._move_of(m) + b._range_of(m, m.cell) + 1:
				pot += exp_dmg(m, t, m.cell, t.cell)
		if pot <= 0.0:
			continue
		var v := prio(null, t) * (minf(pot, t.hp) / maxf(t.max_hp, 1.0) + (1.0 if pot >= t.hp else 0.0))
		if v > bv:
			bv = v
			best = t
	if best != null:
		_focus[g["id"]] = best


func _report() -> void:
	var parts := PackedStringArray()
	var shows: Array = []
	for g in groups:
		var cur: Dictionary = g["cur"]
		if cur.is_empty():
			continue
		var o := String(cur["order"])
		var tn := _target_name(cur.get("target"))
		if o == "block" and _runner != null:
			tn = _runner.display_name
		if o == "reinforce" and not bool(cur.get("active", false)):
			tn += " 대기"
		var f = _focus.get(g["id"])
		var gname := String(g["name"]) if String(g["name"]) != "" else String(g["id"])
		if String(g.get("style", "balanced")) != "balanced":
			gname += "<%s>" % style_name(String(g["style"]))
		parts.append("%s(%d)=%s%s%s%s" % [gname, int(g["alive"]), ORDER_NAME.get(o, o), ("→" + tn) if tn != "" else "",
			(" [%s]" % cur["why"]) if String(cur.get("why", "")) != "" else "", (" 집중:%s" % f.display_name) if f != null and o != "ambush" else ""])
		shows.append([int(g["alive"]), ("%s %s" % [tn, ORDER_NAME.get(o, o)]).strip_edges()])
	shows.sort_custom(func(a, c): return a[0] > c[0])
	var seen := PackedStringArray()
	for s in shows:
		if not seen.has(s[1]) and seen.size() < 2:
			seen.append(s[1])
	plan_line = "%s %s: %s" % ["적군" if side == "enemy" else "아군",STANCE_NAME.get(String(army["stance"]), ""), " · ".join(seen)]
	if all_in:
		plan_line += " (총공격)"
	if log_on:
		print("[%s] 턴 %d: 군단=%s%s%s, %s%s" % [_tag(), int(b.turn), STANCE_NAME.get(String(army["stance"]), ""), " 총공격" if all_in else "",
			" 출격" if sally else "", ", ".join(parts), (" | 적응: " + ", ".join(_adapt_log)) if not _adapt_log.is_empty() else ""])


func _target_name(t) -> String:
	if t is String:
		var u = _unit(t)
		if u != null:
			return u.display_name
		var g := group(t)
		if not g.is_empty():
			return String(g["name"]) if String(g["name"]) != "" else t
		return t
	if t is Array and t.size() >= 2:
		return "(%d,%d)" % [int(t[0]), int(t[1])]
	return ""


# ------------------------------------------------------------------ maps of the field

## Every cell the player side can strike next turn (their reach + attack range), with who.
func _threat_map() -> Dictionary:
	var th := {}
	var blocked: Dictionary = b.land.walls(b._cells_of(side))
	for f in _foes:
		var r: Dictionary = b.grid.reachable(f.cell, b._move_of(f), blocked, b._cost_fn(f))
		var seen := {}
		for s in r:
			var rg: int = b._range_of(f, s)
			for dy in range(-rg, rg + 1):
				for dx in range(-rg, rg + 1):
					var dd := absi(dx) + absi(dy)
					if dd < 1 or dd > rg or not TroopRules.can_attack(f, dd):
						continue
					var c: Vector2i = s + Vector2i(dx, dy)
					if seen.has(c):
						continue
					seen[c] = true
					if not th.has(c):
						th[c] = []
					th[c].append(f)
	return th


## Walking distance from every cell to the nearest source for unit u (like battle.auto._field, but closed
## gates are walls unless listed in gate_ok — the enemy bashes only the gate its siege order names).
func dist_field(u, sources: Array, gate_ok: Dictionary, walls := {}) -> Dictionary:
	var cf: Callable = b._cost_fn(u)
	var dist := {}
	var buckets := {0: []}
	for c in sources:
		dist[c] = 0
		buckets[0].append(c)
	var k := 0
	var maxk := 0
	while k <= maxk:
		if buckets.has(k):
			for cur in buckets[k]:
				if int(dist[cur]) != k:
					continue
				for d in BattleGrid.DIRS:
					var n: Vector2i = cur + d
					if not b.grid.in_bounds(n) or walls.has(n):
						continue
					var step := 0
					if b.grid.gates.has(n) or b.grid.gates.has(cur):
						if not (gate_ok.has(n) or gate_ok.has(cur)):
							continue
						step = 8
					else:
						step = int(cf.call(cur))
						if step < 0 or not b.grid.can_step(n, cur):
							continue
					var nd := k + maxi(step, 1)
					if not dist.has(n) or nd < int(dist[n]):
						dist[n] = nd
						if not buckets.has(nd):
							buckets[nd] = []
						buckets[nd].append(n)
						maxk = maxi(maxk, nd)
			buckets.erase(k)
		k += 1
	return dist


func _field_cached(u, key: String, sources: Array, gate_ok := {}) -> Dictionary:
	var kk := "%s/%s|%s|%d|%d" % [u.troop, String(u.get_meta("gid", u.id)), key, str(sources).hash(), str(gate_ok).hash()]
	if not _fields.has(kk):
		_fields[kk] = dist_field(u, sources, gate_ok) if not sources.is_empty() else {}
	return _fields[kk]


## Sources of a unit's movement goal under its current order.
func _goal_sources(u, cur: Dictionary, g: Dictionary) -> Array:
	var o := String(cur.get("order", "advance"))
	var foes: Array = _foes.map(func(f): return f.cell)
	match o:
		"advance", "delay":
			var tc := _target_cells(cur.get("target"), g)
			if tc.is_empty() and not _mine.is_empty():           # 호위: 조운을 쫓는 적부터 떼어 낸다
				for f in _foes:
					if _mine.any(func(m): return BattleGrid.manhattan(m.cell, f.cell) <= 6):
						tc.append(f.cell)
			if tc.is_empty() and side == "player":
				# 격파 목표(두목·defeat 적장): 시한의 절반이 지났거나 적이 적게 남으면 곧장 그쪽으로
				var dl := int(objective.get("deadline", 0))
				if (dl > 0 and int(b.turn) * 2 >= dl) or _foes.size() <= 6:
					for f in _foes:
						if objective.get("kill", []).has(f.id) or (bool(objective.get("kill_boss", false)) and f.is_boss):
							tc.append(f.cell)
			return tc if not tc.is_empty() else foes
		"pursue":
			var tc := _target_cells(cur.get("target"), g)
			return tc if not tc.is_empty() else foes
		"guard":
			var tc := _target_cells(cur.get("target"), g) if cur.get("target") != null else _home_cells(g)
			return tc if not tc.is_empty() else [home.get(u.id, u.cell)]
		"flank":
			var tc := _target_cells(cur.get("waypoint"), g)
			return tc if not tc.is_empty() else foes
		"reinforce":
			if not bool(cur.get("active", false)):
				return [home.get(u.id, u.cell)]
			var tg := group(String(cur.get("target", "")))
			var near: Array = []
			if not tg.is_empty():
				var mc := _member_cells(tg)
				for f in _foes:
					if mc.any(func(c): return BattleGrid.manhattan(c, f.cell) <= 6):
						near.append(f.cell)
				if near.is_empty():
					near = mc
			return near if not near.is_empty() else foes
		"retreat":
			var tc := _target_cells(cur.get("target"), g)
			if tc.is_empty():
				for v in _vips():
					if v != u:
						tc.append(v.cell)
			return tc if not tc.is_empty() else _home_cells(g)
		"siege":
			var gc := _cell(cur["target"])
			var out: Array = []
			for d in BattleGrid.DIRS:
				if b.grid.in_bounds(gc + d) and not b.grid.gates.has(gc + d):
					out.append(gc + d)
			return out
		"block":
			return _intercept(u)
		"reach":
			return _target_cells(cur.get("target"), g)
		"lure", "pocket", "sortie", "sortie_back":
			return cur["src"]
	return foes


## Block: the first cell of the runner's way to the goal that u can reach no later than he can.
func _intercept(u) -> Array:
	if _runner == null:
		return _foes.map(func(f): return f.cell)
	var mv := float(maxi(b._move_of(u), 1))
	var rm := float(maxi(b._move_of(_runner), 1))
	for p in _runner_path:
		var c: Vector2i = p[0]
		if float(BattleGrid.manhattan(u.cell, c)) / mv <= float(p[1]) / rm + 0.5:
			return [c]
	return [_runner.cell]


func _goal_field(u, cur: Dictionary, g: Dictionary) -> Dictionary:
	var src := _goal_sources(u, cur, g)
	var gate_ok := {}
	if String(cur.get("order", "")) == "siege" and cur["target"] is Array:
		var gc := _cell(cur["target"])
		if b.grid.gates.has(gc):
			for c in b.grid.gates[gc]["cells"]:
				gate_ok[_cell(c) if c is Array else c] = true
	for c in cur.get("gates", []):
		gate_ok[c] = true
	if side == "player":
		for gc in b.grid.gates:
			for c in b.grid.gates[gc]["cells"]:
				gate_ok[_cell(c) if c is Array else c] = true
	src = _snap(u, src)
	return _field_cached(u, String(cur.get("order", "")), src, gate_ok)


## Goal cells the unit cannot stand on (a wall in a guard rect, a waypoint on water) are dropped; if
## none is left, the nearest cells it can stand on (within 4) take their place.
func _snap(u, src: Array) -> Array:
	var cf: Callable = b._cost_fn(u)
	var ok := src.filter(func(c): return b.grid.in_bounds(c) and int(cf.call(c)) >= 0)
	if not ok.is_empty() or src.is_empty():
		return ok if not ok.is_empty() else src
	for r in range(1, 5):
		for c0 in src:
			for dy in range(-r, r + 1):
				for dx in [-(r - absi(dy)), r - absi(dy)]:
					var c: Vector2i = c0 + Vector2i(dx, dy)
					if b.grid.in_bounds(c) and int(cf.call(c)) >= 0 and not ok.has(c):
						ok.append(c)
		if not ok.is_empty():
			return ok
	return src


# ------------------------------------------------------------------ valuation

## Expected damage of a hitting t with a standing at ac and t at tc (no dice).
func exp_dmg(a, t, ac: Vector2i, tc: Vector2i, counter := false) -> float:
	var sa: Vector2i = a.cell
	var st: Vector2i = t.cell
	a.cell = ac
	t.cell = tc
	var cb := TroopRules.combat(a, t, b, counter)
	a.cell = sa
	t.cell = st
	var d: float = a.atk * float(cb["mult"]) * (1.0 - float(cb["def"]))
	if b.land.fire.has(tc):
		d *= TroopRules.fire_mult(t)
	var nat = b.get("_nature")
	if nat != null:
		d *= nat.atk_mult(a)
	return maxf(1.0, d) * 1.06


## Rough damage foe f deals to u if u stands at s (combat odds cached, terrain cover at s).
func _hit_at(f, u, s: Vector2i) -> float:
	var k := "%s>%s" % [f.id, u.id]
	if not _raw.has(k):
		var cb := TroopRules.combat(f, u, b)
		var terr: float = 0.0 if String(f.get_meta("cls", "")) == "strategist" else b.grid.defense(u.cell)
		_raw[k] = [f.atk * float(cb["mult"]), float(cb["def"]) - terr, String(f.get_meta("cls", "")) == "strategist"]
	var r: Array = _raw[k]
	var terr2: float = 0.0 if r[2] else b.grid.defense(s)
	return r[0] * (1.0 - clampf(r[1] + terr2, 0.0, 0.75))


func incoming(u, s: Vector2i) -> float:
	var tot := 0.0
	for f in _threat.get(s, []):
		if f.hp > 0:
			tot += _hit_at(f, u, s) * (float(SA["avoid_mult"]) if f == _avoid else 1.0)
	return minf(tot, u.hp * 1.3)


## How much the AI wants t dead: the scenario's kill targets, a unit's focus, the runner, the wounded
## and the dangerous shooters first.
func prio(u, t) -> float:
	var p := 1.0
	if objective.get("kill", []).has(t.id) or (bool(objective.get("kill_boss", false)) and t.is_boss):
		p *= 1.7
	for m in _mine:
		if BattleGrid.manhattan(m.cell, t.cell) <= 4:
			p *= 1.4                                     # 달리는 조운 곁의 적부터 떼어 낸다
			break
	if not _recruit.is_empty() and _recruit.has(String(t.get_meta("gid", ""))) and float(t.hp) < 0.4 * t.max_hp:
		p *= 1.3                                         # 등용할 적장: 몰아 넣어 포획을 노린다
	if _runner != null and t == _runner:
		p *= 1.6
	if u != null:
		p *= ground.prio(u, t)
	if _hunt != null and t == _hunt:
		p *= float(SA["hunt_prio"])
	elif _star != null and t == _star:
		p *= float(SA["star_prio"])
	if u != null and adapt.get(u.id, "") == "spearhead" and (t == _hunt or t == _star or objective.get("kill", []).has(t.id)):
		p *= 1.2
	if u != null:
		var ai: Dictionary = unit_ai.get(u.id, {})
		var fo = ai.get("focus")
		if fo != null and (String(fo) == t.id or String(fo) == t.troop or String(fo) == TroopRules.klass(t.troop)):
			p *= 1.5
		var g: Dictionary = by_unit.get(u.id, {})
		if not g.is_empty() and String(g["cur"].get("order", "")) == "pursue" and String(g["cur"].get("target", "")) == t.id:
			p *= 1.6
	var k := TroopRules.klass(t.troop)
	if k in RANGED or k == "strategist":
		p *= 1.15
		if u != null and has_style(u, "raider"):
			p *= 1.25                                # 기습형: 후방의 궁병·책사를 노린다
	p *= 1.0 + 0.4 * (1.0 - float(t.hp) / maxf(1.0, t.max_hp))
	return p


## Value of u striking t from s, in hp-equivalents: damage done (more for priority targets), a kill
## bonus, minus the counterattack it takes.
func attack_value(u, s: Vector2i, t) -> float:
	var dmg := exp_dmg(u, t, s, t.cell)
	var p := prio(u, t)
	var v := minf(dmg, t.hp) * p
	if dmg >= t.hp:
		v += (25.0 + t.atk * 0.8) * p
	else:
		var dist := BattleGrid.manhattan(s, t.cell)
		if dist <= b._range_of(t, t.cell) and TroopRules.can_attack(t, dist):
			var c := exp_dmg(t, u, t.cell, s, true) * TroopRules.counter_mult(t, u)
			v -= c * (1.0 if _is_vip(u) else 0.5) * (1.0 + (1.0 - float(u.hp) / maxf(1.0, u.max_hp)))
	var g: Dictionary = by_unit.get(u.id, {})
	if not g.is_empty() and _focus.get(g["id"]) == t:
		var FO: Dictionary = P["focus"]
		v += (float(FO["share"]) * minf(dmg, t.hp) + float(FO["bonus"])) * (float(FO["regroup_mult"]) if bool(g.get("regroup", false)) else 1.0)
	return v


## Best strike from s: [value, target] (target null when nothing is in reach).
func best_attack(u, s: Vector2i) -> Array:
	var best = null
	var bv := -1e9
	var r: int = b._range_of(u, s)
	for t in _foes:
		if t.hp <= 0:
			continue
		var dd := BattleGrid.manhattan(s, t.cell)
		if dd > r or not TroopRules.can_attack(u, dd):
			continue
		var v := attack_value(u, s, t)
		if v > bv:
			bv = v
			best = t
	return [bv if best != null else 0.0, best]


func role_of(u) -> String:
	var ai: Dictionary = unit_ai.get(u.id, {})
	if ai.has("role"):
		return String(ai["role"])
	if TroopRules.has_ability(u, "resupply"):
		return "healer"
	if TroopRules.klass(u.troop) in RANGED:
		return "sniper"
	return ""


# ------------------------------------------------------------------ 지휘관 성향

static func style_name(st: String) -> String:
	return String(AIRules.personality()["styles"].get(st, {}).get("name", st))


## Styles a general shows when nobody wrote them down: from traits (화공·화신 → fire, 매복 → ambush,
## 철벽·수성·호위·불굴 → stalwart, 신속·급습·돌격·야습 → raider, 무쌍·맹호·결사 or 무력 93+ → reckless,
## 간파·냉정 or 지력 92+ with 무력 < 80 → cautious), else balanced.
static func default_styles(traits: Array, stats: Dictionary) -> Array:
	var out: Array = []
	var has := func(ts: Array) -> bool: return traits.any(func(t): return t in ts)
	if float(stats.get("war", 0)) >= 93.0 or has.call(["musang", "maengho", "gyeolsa"]):
		out.append("reckless")
	if has.call(["cheolbyeok", "suseong", "howi", "bulgul"]):
		out.append("stalwart")
	if has.call(["sinsok", "geupseup", "dolgyeok", "yaseup"]):
		out.append("raider")
	if has.call(["bokbyeong"]):
		out.append("ambush")
	if has.call(["hwagong", "hwasin"]):
		out.append("fire")
	if has.call(["gangpa", "naengjeong"]) or (float(stats.get("int", 0)) >= 92.0 and float(stats.get("war", 100)) < 80.0):
		out.append("cautious")
	return out if not out.is_empty() else ["balanced"]


## {styles: [..], risk: -1..1, src: "map"|"data"|"auto"} for a unit.
func personality(u) -> Dictionary:
	if _pers.has(u.id):
		return _pers[u.id]
	var ai: Dictionary = unit_ai.get(u.id, {})
	var e = AIRules.personality()["generals"].get(String(u.get_meta("gid", "")), {})
	if not e is Dictionary:
		e = {}
	var src := "auto"
	var st = null
	if ai.has("style"):
		st = ai["style"]
		src = "map"
	elif e.has("style"):
		st = e["style"]
		src = "data"
	var styles: Array = []
	for x in (st if st is Array else ([st] if st != null else [])):
		if String(x) in STYLES:
			styles.append(String(x))
	if styles.is_empty():
		var tr: Array = TroopRules.unit_traits(u) if u.has_meta("gid") else []
		styles = default_styles(tr, u.get_meta("stats", {}) if u.has_meta("stats") else {})
	var risk := float(AIRules.personality()["styles"].get(styles[0], {}).get("risk", 0.0))
	if ai.has("risk"):
		risk = float(ai["risk"])
	elif e.has("risk"):
		risk = float(e["risk"])
	var r := {"styles": styles, "risk": clampf(risk, -1.0, 1.0), "src": src}
	_pers[u.id] = r
	return r


func has_style(u, st: String) -> bool:
	return u != null and personality(u)["styles"].has(st)


## A group's leader (boss / strongest member) — his style colours the group's orders.
func _style_of_group(g: Dictionary) -> String:
	var ms := _members(g)
	if ms.is_empty():
		return "balanced"
	return String(personality(_lead_of(ms))["styles"][0])


func _army_style() -> String:
	var vs := _vips()
	var es: Array = vs if not vs.is_empty() else b.units.filter(func(u): return u.hp > 0 and u.side == side)
	return String(personality(_lead_of(es))["styles"][0]) if not es.is_empty() else "balanced"


func _edge_cells() -> Array:
	if _edge.is_empty():
		for c in b.grid.cols:
			for r in b.grid.rows:
				if (c == 0 or r == 0 or c == b.grid.cols - 1 or r == b.grid.rows - 1) and b.grid.passable(Vector2i(c, r)):
					_edge.append(Vector2i(c, r))
	return _edge


# ------------------------------------------------------------------ 의도 미리보기

## What every enemy unit means to do in the coming enemy phase — for the UI preview. Moves nothing, uses no
## battle rng and fires no trigger: during the player's phase it reads the last plan (the coming phase will
## re-plan, so this is a best-effort guess); during the enemy phase it is the live plan. Each entry:
## {unit_id, target_unit_id ("" if none), dest_cell: Vector2i, action: "attack"|"move"|"hold"|"retreat"|"tactic",
##  tactic_id (only for "tactic"), order}.
func intents() -> Array:
	var live := turn_planned == int(b.turn)
	var saved_notes := notes
	notes = PackedStringArray()
	_preview = true
	var restore := []
	if not live:
		_foes = b.units.filter(func(u): return u.hp > 0 and u.side == foe)
		_fields.clear()
		_raw.clear()
		_risk.clear()
		_rt.clear()
		_threat = _threat_map()
		_plan_runner()
		for g in groups:
			if g["cur"].is_empty():
				var o := String(g["order"])
				var t = g["target"]
				if o == "army":
					o = STANCE_ORDER[String(army["stance"])]
					t = army.get("target")
				g["cur"] = {"order": o, "target": t, "waypoint": g["waypoint"], "radius": int(g["radius"]), "why": ""}
				restore.append(g)
	var out: Array = []
	var res: Dictionary = b.get("_reserve") if b.get("_reserve") is Dictionary else {}
	for u in b.units:
		if u.side != side or u.hp <= 0 or res.has(u.id):
			continue
		if not by_unit.has(u.id):
			continue
		var d := decide(u)
		var stop: Vector2i = d["stop"]
		var was: Vector2i = u.cell
		u.cell = stop                                  # 도착한 자리에서 무엇을 할지만 잰다 — 곧 되돌린다
		var e := {"unit_id": u.id, "target_unit_id": "", "dest_cell": stop, "action": "move" if stop != was else "hold", "order": d["order"]}
		var acted := false
		if bool(d.get("routed", false)):
			e["action"] = "retreat"
			acted = true
		if not acted:
			var sk := SkillAI.best(b, u)
			if SkillAI.worth_it(sk):
				e["action"] = "skill"
				e["skill_id"] = String(sk[1])
				var st = b._unit_at(sk[2])
				if st != null and st.side == foe:
					e["target_unit_id"] = st.id
				acted = true
		if not acted and d.get("go") != null:
			e["action"] = "attack"
			e["target_unit_id"] = d["go"].id
			acted = true
		if not acted and not u.tactics.is_empty():
			var tv := tactic_best(u)
			if String(tv[1]) != "" and float(tv[0]) >= 1.0:
				e["action"] = "tactic"
				e["tactic_id"] = String(tv[1])
				var tt = b._unit_at(tv[2])
				if tt != null and tt.side == foe:
					e["target_unit_id"] = tt.id
				acted = true
		if not acted:
			var opt := best_attack(u, stop)
			if opt[1] != null and (float(opt[0]) > -15.0 or d["order"] in ["advance", "pursue", "block", "pocket", "sortie"]):
				e["action"] = "attack"
				e["target_unit_id"] = opt[1].id
				acted = true
		if not acted and (d["order"] == "retreat" or bool(d.get("fallback", false))) and stop != was:
			e["action"] = "retreat"
		u.cell = was
		out.append(e)
	for g in restore:
		g["cur"] = {}
	if not live:
		_fields.clear()
		_risk.clear()
		_rt.clear()
	_preview = false
	notes = saved_notes
	return out


# ------------------------------------------------------------------ 저지와 무리

## Turns the runner (조운) still needs to reach his goal when enemy units stand on `occ` (walls to him).
func runner_turns(occ: Dictionary) -> float:
	if _runner == null:
		return 99.0
	var key := str(occ.keys()).hash()
	if _rt.has(key):
		return _rt[key]
	var bl: Dictionary = objective["block"]
	var f := dist_field(_runner, _target_cells(bl["rect"], {}), {}, occ)
	var d := int(f.get(_runner.cell, 1 << 29))
	var t := 99.0 if d >= 1 << 28 else ceilf(float(d) / maxf(1.0, float(b._move_of(_runner))))
	_rt[key] = t
	return t


func _goal_name() -> String:
	var bl = objective.get("block", {})
	if bl is Dictionary and String(bl.get("name", "")) != "":
		return String(bl["name"])
	return _runner.display_name if _runner != null else "목표"


## Objective denial: would this unit stepping back open the scenario goal to the player? Checks, in order,
## the runner's way to his goal (turns to goal with and without this unit standing in it), a VIP it
## screens, a gate it holds and a key rect it guards. Returns {why, keep: stops that still deny} or {}.
func denial(u, cur: Dictionary, stops: Array) -> Dictionary:
	if _runner != null:
		var occ := {}
		for a in b.units:
			if a.hp > 0 and a.side == side and a != u:
				occ[a.cell] = true
		var without := runner_turns(occ)
		occ[u.cell] = true
		var with_u := runner_turns(occ)
		occ.erase(u.cell)
		if without < with_u:
			var keep: Array = []
			var near := stops.duplicate()
			near.sort_custom(func(x, y): return BattleGrid.manhattan(x, u.cell) < BattleGrid.manhattan(y, u.cell))
			for s in near.slice(0, int(P["denial"]["check_stops"])):
				occ[s] = true
				if runner_turns(occ) >= with_u:
					keep.append(s)
				occ.erase(s)
			return {"why": "%s 돌파" % _goal_name(), "keep": keep if not keep.is_empty() else [u.cell]}
	for v in _vips():
		var vr := int(P["denial"]["vip_radius"])
		if v == u or BattleGrid.manhattan(u.cell, v.cell) > vr:
			continue
		if _foes.any(func(f): return BattleGrid.manhattan(f.cell, v.cell) <= b._move_of(f) + f.attack_range + 1):
			var keep := stops.filter(func(s): return BattleGrid.manhattan(s, v.cell) <= vr)
			return {"why": "%s 노출" % v.display_name, "keep": keep if not keep.is_empty() else [u.cell]}
	for gc in b.grid.gates:
		var gr := int(P["denial"]["gate_foe_range"])
		if BattleGrid.manhattan(u.cell, gc) > 1 or not _foes.any(func(f): return BattleGrid.manhattan(f.cell, gc) <= gr):
			continue
		var keep := stops.filter(func(s): return BattleGrid.manhattan(s, gc) <= 1 and not b.grid.gates.has(s))
		return {"why": "%s 함락" % String(b.grid.gates[gc].get("name", "성문")), "keep": keep if not keep.is_empty() else [u.cell]}
	var t = cur.get("target")
	if String(cur.get("order", "")) in ["guard", "hold"] and t is Array and t.size() >= 4 and _in_rect(u.cell, t):
		var rr := int(P["denial"]["rect_foe_range"])
		if _foes.any(func(f): return BattleGrid.manhattan(f.cell, u.cell) <= rr):
			var keep := stops.filter(func(s): return _in_rect(s, t))
			return {"why": "요지", "keep": keep if not keep.is_empty() else [u.cell]}
	return {}


## Would this whole group falling back open the runner's way (any of them standing in it)?
func _group_denies(ms: Array) -> bool:
	if _runner == null or ms.is_empty():
		return false
	var occ := {}
	for a in b.units:
		if a.hp > 0 and a.side == side and not ms.has(a):
			occ[a.cell] = true
	var without := runner_turns(occ)
	for m in ms:
		occ[m.cell] = true
	return without < runner_turns(occ)


## Risk tolerance this phase (about -0.6 … 1.5): personality (무력, 무쌍·맹호·결사·선봉·단기·돌격 같은 특성;
## 주장·지휘관은 절박하지 않으면 몸을 사린다), urgency (남은 턴, 조운이 목적지에 얼마나 가까운가) and a
## little luck from the battle rng.
func risk_of(u) -> float:
	if _risk.has(u.id):
		return float(_risk[u.id])
	var R: Dictionary = P["risk"]
	var r := float(personality(u)["risk"])
	var war := float(u.get_meta("stats", {}).get("war", 65.0)) if u.has_meta("stats") else 65.0
	r += clampf((war - float(R["war_center"])) / float(R["war_div"]), float(R["war_min"]), float(R["war_max"]))
	var mo := float(u.get_meta("morale", 100.0))
	if mo < float(R["morale_low"]):
		r -= (float(R["morale_low"]) - mo) / 100.0      # 사기가 꺾이면 몸을 사린다
	var desperate := all_in or _army_ratio() < float(R["desperate_army_ratio"])
	if (_is_vip(u) or u.is_boss or role_of(u) == "leader") and not desperate:
		r += float(R["leader"])
	var dl := int(objective.get("deadline", 0))
	if dl > 0:
		var left := dl - int(b.turn)
		if left <= int(R["deadline_turns"]):
			r += float(R["deadline_step"]) * float(int(R["deadline_turns"]) + 1 - maxi(left, 0))
	if _runner != null and not _runner_path.is_empty():
		var cost := float(_runner_path[-1][1])
		var mv := float(b._move_of(_runner))
		if cost <= mv:
			r += float(R["runner_one_turn"])
		elif cost <= 2.0 * mv:
			r += float(R["runner_two_turns"])
	var rng = b.get("rng")
	if rng is RandomNumberGenerator and not _preview:
		var rn := float(R["randomness"])
		if rn > 0.0:
			r += rng.randf_range(-rn, rn)
	_risk[u.id] = r
	return r


## What striking t from s is worth to the scenario goal: 1 for a likely kill on a kill target or the
## runner, 0.6 for a badly hurt one, 0.4 for finishing the hunted unit or the player's best scorer.
func opportunity(u, s: Vector2i, t) -> float:
	if t == null:
		return 0.0
	var key: bool = objective.get("kill", []).has(t.id) or t == _runner
	var kill := exp_dmg(u, t, s, t.cell) >= float(t.hp)
	var R: Dictionary = P["risk"]
	if key and kill:
		return float(R["opp_kill"])
	if key and float(t.hp) < float(R["opp_wounded_hp"]) * t.max_hp:
		return float(R["opp_wounded"])
	if kill and (t == _star or t == _hunt):
		return float(R["opp_star"])
	return 0.0


func _note(s: String) -> void:
	if _preview:
		return
	notes.append(s)
	if log_on:
		print("[%s] 턴 %d 결단: %s" % [_tag(), int(b.turn), s])


func _tag() -> String:
	return "AI" if side == "enemy" else "AI-아군"


# ------------------------------------------------------------------ one unit

## The unit's move this phase: {stop, reach, order, gate}. Plans the phase first when needed.
func decide(u) -> Dictionary:
	if turn_planned != int(b.turn) and not _preview:
		plan_phase()
	if not by_unit.has(u.id):
		_adopt_new()
		_plan_group(by_unit[u.id])
	var g: Dictionary = by_unit[u.id]
	var cur: Dictionary = g["cur"].duplicate()
	if cur.is_empty():
		cur = {"order": "advance", "target": null}
	var ai: Dictionary = unit_ai.get(u.id, {})
	var role := role_of(u)
	if ai.has("hold_until") and not _latched.has(u.id):
		if cond(ai["hold_until"], g):
			_latched[u.id] = true
		else:
			cur = {"order": "hold", "target": null}
	var gr: Dictionary = ground.role(u)
	if not gr.is_empty():
		cur = gr.duplicate()                             # 지형 전술이 그룹 명령에 앞선다
	var runner := is_runner(u)
	if runner:
		cur = {"order": "reach", "target": objective["reach"]["rect"]}   # 단기 돌파: 목적지로
	var leader = null
	if role == "bodyguard":
		leader = _unit(String(ai.get("of", ""))) if ai.has("of") else null
		if leader == null or leader.hp <= 0:
			var vs := _members(g).filter(func(x): return x != u and (_is_vip(x) or x.is_boss))
			leader = vs[0] if not vs.is_empty() else null
		if leader != null and String(cur["order"]) != "hold":
			cur = {"order": "guard", "target": leader.id, "radius": 1}
	var ratio := float(u.hp) / maxf(1.0, u.max_hp)
	var RH: Dictionary = P["retreat_hp"]
	var base_rhp := float(RH["general"])
	for st in ["stalwart", "reckless", "cautious"]:
		if has_style(u, st) and RH.has(st):
			base_rhp = float(RH[st])
			break
	var rhp := float(ai.get("retreat_hp", base_rhp if (u.general and not _is_vip(u)) else 0.0))
	# 사기 (scripts/morale.gd 가 있으면 meta "morale" 0~100): 꺾일수록 일찍 물러난다
	var morale := float(u.get_meta("morale", 100.0))
	var mlow := float(P["morale"]["retreat_below"])
	if morale < mlow and not _is_vip(u):
		rhp = maxf(rhp, float(RH["general"]) + (mlow - morale) / 100.0)
	var routed := bool(u.get_meta("routed", false))
	if routed:
		cur = {"order": "retreat", "target": null}     # 궤주: 맵 가장자리로 달아난다
	var fallback := ratio < rhp and not all_in and String(cur["order"]) != "hold" and not routed
	var o := String(cur["order"])
	var reach: Dictionary = b.grid.reachable(u.cell, b._move_of(u), b.land.walls(b._cells_of(foe)), ground.cost_fn(u, b._cost_fn(u)))
	var stops: Array = BattleGrid.destinations(reach, u.cell, b._all_cells())
	if cur.has("gates"):
		stops = stops.filter(func(s): return not b.grid.gates.has(s))      # 문간에 서면 문을 닫을 수 없다
	if o in ["hold", "ambush"]:
		stops = [u.cell]
	# 저지: 다쳤거나 몸을 사리게 됐어도, 물러나면 아군(플레이어)이 목표를 이루게 된다면 그 자리를 지킨다
	var hold_fast := false
	if (fallback or String(adapt.get(u.id, "")) == "cautious") and not o in ["hold", "ambush"] and not routed and bool(P["denial"]["enabled"]):
		var dn := denial(u, cur, stops)
		if not dn.is_empty():
			hold_fast = true
			stops = dn["keep"]
			_note("%s: %s이지만 퇴각 시 %s 허용 → 사수" % [u.display_name, "부상" if fallback else "열세", dn["why"]])
			fallback = false
	var field := _goal_field(u, cur, g)
	if routed:
		field = _field_cached(u, "edge", _edge_cells())
	if fallback:
		var heal: Array = []
		for a in b.units:
			if a.hp > 0 and a.side == u.side and a != u and (role_of(a) == "healer" or _is_vip(a)):
				heal.append(a.cell)
		field = _field_cached(u, "fallback", heal if not heal.is_empty() else [home.get(u.id, u.cell)])
	# guard zone: stops within radius of the guarded cells
	var zone: Array = []
	var zr := int(cur.get("radius", -1))
	if o == "guard":
		zone = _goal_sources(u, cur, g)
		if zr < 0:
			zr = 3 if bool(g["auto"]) else (1 if cur.get("target") is Array and cur["target"].size() >= 4 else 2)
	var C: Dictionary = P["care"]
	var GW: Dictionary = P["goal_weight"]
	var care := float(C["committed"])
	var w_goal := float(GW["default"])
	if not bool(g["committed"]) and o in ["advance", "flank", "pursue", "block", "reinforce"]:
		care = float(C["uncommitted"])
	if o in ["guard", "delay", "retreat"]:
		care = float(C[o])
	if GW.has(o):
		w_goal = float(GW[o])
	match o:
		"lure":
			care = float(P["crossing"]["care"])
			w_goal = float(P["crossing"]["goal"])
		"sortie":
			care = float(P["sortie"]["care"])
		"sortie_back":
			care = float(C["retreat"])
			w_goal = float(GW["retreat"])
	if fallback:
		care = float(C["fallback"])
		w_goal = float(GW["fallback"])
	match role:
		"sniper", "healer", "support":
			care *= float(C["sniper"])
		"leader":
			care *= float(C["leader"])
		"skirmisher":
			care *= float(C["skirmisher"])
	if _is_vip(u):
		care *= float(C["vip"])
	care *= 1.0 + float(C["wounded"]) * (1.0 - ratio)
	match String(adapt.get(u.id, "")):
		"cautious":
			care *= float(SA["cautious_care"])
			w_goal *= float(SA["cautious_goal"])
		"spearhead":
			care *= float(SA["spearhead_care"])
	if has_style(u, "cautious"):
		care *= 1.3
	elif has_style(u, "reckless"):
		care *= 0.75
	if has_style(u, "stalwart") and o in ["guard", "hold", "block"]:
		care *= 0.7
	if morale < float(P["morale"]["care_below"]):
		care *= 1.0 + (float(P["morale"]["care_below"]) - morale) / 100.0
	if routed:
		care = 2.0
		w_goal = 6.0
	if runner:
		care = 1.0 + 1.5 * (1.0 - ratio)                 # 단기 돌파: 포위만은 피하며 (다칠수록 더) 목적지로
		w_goal = 6.0
	if hold_fast:
		care = minf(care, float(P["denial"]["hold_care"]))
	var R: Dictionary = P["risk"]
	var risk := risk_of(u)
	if runner:
		risk = minf(risk, 0.3)                           # 달리는 장수는 막타를 노려 멈추지 않는다
	care *= clampf(1.0 - float(R["care_scale"]) * risk, float(R["care_min"]), float(R["care_max"]))
	var Z: Dictionary = P["zone"]
	var SV: Dictionary = P["survival"]
	var limit := float(g["limit"]) if gr.is_empty() and role != "skirmisher" and adapt.get(u.id, "") != "spearhead" and not runner else -1.0
	var here := float(field.get(u.cell, 999.0)) if not field.is_empty() else 0.0
	var fire = b.land.fire
	var flood = b.land.flood
	var best: Vector2i = u.cell
	var best_sc := -1e12
	var best_go = null                   # 무리한 돌격의 표적 (그 칸을 고른 이유)
	var best_opp := 0.0
	var best_out := false
	for s in stops:
		var sc := 0.0
		var atk: Array = best_attack(u, s)
		# 무리: 목표에 걸린 표적(죽여야 할 장수·달리는 조운)을 끝낼 기회면 위험·영역·대열을 감수한다
		var opp := opportunity(u, s, atk[1]) if not routed and bool(R["enabled"]) else 0.0
		var bold := opp > 0.0 and risk + opp >= float(R["bold_threshold"])
		var out := false
		if not zone.is_empty():
			var zd := 999
			for z in zone:
				zd = mini(zd, BattleGrid.manhattan(s, z))
			if zd > zr:
				out = true
				if not bold:
					sc -= (float(Z["base"]) + (zd - zr) * float(Z["per_cell"])) * (1.0 - float(R["careful_zone"]) * minf(risk, 0.0))   # 몸 사리는 주장은 더 굳게 지킨다
		var fd := float(field.get(s, 120.0)) if not field.is_empty() else 0.0
		var av: float = atk[0]
		if atk[1] != null:
			if (o == "retreat" or fallback) and not bold:
				av *= 0.5
			if routed:
				av = -10.0
			if runner:
				av *= 0.5
			if role in ["healer", "support"]:
				av *= 0.5
			sc += maxf(av, -10.0) + 8.0
		if bold:
			sc += float(R["bold_bonus"]) * opp
		if runner and atk[1] != null and exp_dmg(u, atk[1], s, atk[1].cell) >= float(atk[1].hp) and float(field.get(atk[1].cell, 999.0)) < here:
			sc += 30.0                                   # 길을 막는 적을 베어 길을 연다
		if side == "player" and atk[1] == null:
			for d in BattleGrid.DIRS:                    # 성문 앞에 서면 부술 수 있다
				if b.grid.gates.has(s + d) and float(field.get(s + d, 999.0)) < here:
					sc += 20.0
					break
		sc -= fd * w_goal
		sc += ground.stop_value(u, s)
		sc -= incoming(u, s) * (care * float(R["bold_care"]) if bold else care)
		sc += b.grid.defense(s) * float(SV["defense"])
		if fire is Dictionary and fire.has(s):
			sc -= float(SV["fire"])
		elif fire is Dictionary and not fire.is_empty():
			sc -= float(SV["fire"]) * Wind.num("ai_risk", 0.5) * b.land.fire_risk(s)      # 바람이 불길을 몰고 올 칸
		if flood is Dictionary and flood.has(s):
			sc -= float(SV["flood"])
		if limit >= 0.0 and fd < limit and not bold:
			sc -= (limit - fd) * 10.0
		if role == "sniper":
			for f in _foes:
				if BattleGrid.manhattan(s, f.cell) == 1:
					sc -= float(SV["sniper_adjacent"])
					break
		if _spread:
			for d in BattleGrid.DIRS:
				var o2 = b._unit_at(s + d)
				if o2 != null and o2 != u and o2.side == u.side:
					sc -= float(SA["spread_penalty"])
		if leader != null:
			var ld := BattleGrid.manhattan(s, leader.cell)
			if ld > 1:
				sc -= (ld - 1) * 20.0
		sc -= float(reach[s]["cost"]) * float(SV["move_cost"])
		if sc > best_sc:
			best_sc = sc
			best = s
			best_go = atk[1] if bold else null
			best_opp = opp
			best_out = out
	if best_go != null and (fallback or best_out or incoming(u, best) >= float(R["note_hp"]) * u.hp):
		_note("%s: %s %s 기회 → 무리한 돌격" % [u.display_name, best_go.display_name, "막타" if best_opp >= 1.0 or best_opp == 0.4 else "협공"])
	var gate := Vector2i(-1, -1)
	if o == "siege" and cur["target"] is Array:
		gate = _cell(cur["target"])
	return {"stop": best, "reach": reach, "order": o, "gate": gate, "go": best_go, "hold_fast": hold_fast, "fallback": fallback, "routed": routed}


## Plays one enemy unit's turn (called from battle._enemy_act).
func act(u) -> void:
	if turn_planned != int(b.turn):
		var spawn := plan_phase()
		if b.has_method("_set_msg") and plan_line != "":
			b._set_msg(ground.msg if ground.msg != "" else plan_line)
		if not spawn.is_empty() and b.has_method("_run_event"):
			await b._run_event(_spawn_event(spawn))
	if u.hp <= 0:
		return
	var n0 := notes.size()
	var d := decide(u)
	if notes.size() > n0 and b.has_method("_set_msg"):
		b._set_msg(notes[notes.size() - 1])
	if d["stop"] != u.cell:
		var path: Array[Vector2i] = b.grid.path_to(d["reach"], d["stop"])
		if b.has_method("swing_gates"):
			await b.swing_gates(u, path)                     # 출격: 제 성문을 열고 나간다
		await u.walk(b.grid, path)
		if side == "player" and b.has_method("_check_events") and await b._check_events(u):
			return                                       # 복병·시야 이벤트: 사람이 걸어 들어갈 때처럼
	if u.hp <= 0 or bool(d.get("routed", false)):
		return
	# 액티브 스킬 (scripts/skill_ai.gd — 아군 자동 전투와 같은 평가): 평타보다 나으면 쓴다
	var sk := SkillAI.best(b, u)
	if SkillAI.worth_it(sk):
		await SkillFX.cast(b, u, String(sk[1]), sk[2])
		return
	var go = d.get("go")
	if go != null and go.hp > 0:
		var gd := BattleGrid.manhattan(u.cell, go.cell)
		if gd <= b._range_of(u, u.cell) and TroopRules.can_attack(u, gd):
			await b._do_attack(u, go, false)
			return
	if not u.tactics.is_empty():
		var tv := tactic_best(u)
		if String(tv[1]) != "" and float(tv[0]) >= 1.0:
			await _cast(u, String(tv[1]), tv[2])
			return
	var gate: Vector2i = d["gate"]
	if gate.x >= 0 and b.grid.gates.has(gate):
		for c in b.grid.gates[gate]["cells"]:
			var cc: Vector2i = _cell(c) if c is Array else c
			if BattleGrid.manhattan(u.cell, cc) == 1:
				await _bash_gate(u, cc)
				return
	var opt := best_attack(u, u.cell)
	if opt[1] != null and (float(opt[0]) > -15.0 or d["order"] in ["advance", "pursue", "block", "pocket", "sortie"]):
		await b._do_attack(u, opt[1], false)
		return
	if side == "player":
		for dd in BattleGrid.DIRS:
			if b.grid.gates.has(u.cell + dd):
				await _bash_gate(u, u.cell + dd)
				return


## The map's own event that would bring these ambushers out (its message and camera), marked done so it
## does not play again; or a plain one.
func _spawn_event(ids: Array) -> Dictionary:
	var done = b.get("_events_done")
	for i in b.grid.events.size():
		var ev: Dictionary = b.grid.events[i]
		if done is Dictionary and done.has(i):
			continue
		if ev.get("spawn", []).any(func(id): return ids.has(String(id))):
			done[i] = true
			var e2 := ev.duplicate()
			var sp: Array = ev.get("spawn", []).duplicate()
			for id in ids:
				if not sp.has(id):
					sp.append(id)
			e2["spawn"] = sp
			return e2
	return {"spawn": ids, "message": "복병이다! 숨어 있던 적이 나타났다"}


func _bash_gate(a, c: Vector2i) -> void:
	a.face_cell(b.grid, c)
	await a.attack_anim()
	var gd: Dictionary = b.grid.gates[c]
	var dmg := maxi(1, int(round(a.atk * a.siege * b.rng.randf_range(0.9, 1.1))))
	gd["hp"] = maxi(int(gd["hp"]) - dmg, 0)
	if b.has_method("_score"):
		b._score().gate(a, dmg)
	b._set_msg("%s이(가) %s을(를) 친다! %d 피해" % [a.display_name, gd["name"], dmg])
	if int(gd["hp"]) <= 0:
		await b.get_tree().create_timer(0.4).timeout
		b._break_gate(c)
	else:
		b._update_gate_label(c)
	await b.get_tree().create_timer(0.6).timeout


func _cast(u, kind: String, c: Vector2i) -> void:
	u.face_cell(b.grid, c)
	u.play("attack")
	if u.block:
		u.block.thrust()
	if kind in TacticDB.once():
		u.set_meta("used_" + kind, true)
	await b.tactics.cast(kind, c, u.position + Vector3(0, 0.7, 0), u)
	Morale.on_tactic(b, u, kind, c)
	if b.has_method("_score"):
		b._score().cast_end(u, kind)
		b.dmg_src = {}
	await b.get_tree().create_timer(0.5).timeout


## Same valuation as battle.auto.legacy_tactic (the player's autoplay): the tactic's power per enemy hit in
## "attacks", allies caught count against it, once-per-battle tactics wait for a crowd. [value, kind, cell].
func tactic_best(u) -> Array:
	var tp := TroopRules.tactic_power(u, "fire")
	var foe_at := func(c: Vector2i) -> float:
		var t = b._unit_at(c)
		if t == null or t.hp <= 0:
			return 0.0
		return 1.0 if t.side != u.side else -1.2
	var once := TacticDB.once()
	var best_v := 0.0
	var best_k := ""
	var best_c := Vector2i.ZERO
	for k in u.tactics:
		if k in once and u.has_meta("used_" + k):
			continue
		var wm: float = b.tactics.weather_mult(k)
		for c in b.tactics.targets(u, u.cell, k):
			var v := 0.0
			match k:
				"thunder":
					v = foe_at.call(c) * TacticDB.power(k, "center_wet" if b.land.is_wet(c) else "center", 1.5)
				"rock":
					v = foe_at.call(c) * TacticDB.power(k, "center", 1.2)
					for d in BattleGrid.DIRS:
						v += maxf(0.0, foe_at.call(c + d)) * TacticDB.power(k, "side", 0.6) * 0.5
				"dragon", "water":
					for dy in range(-2, 3):
						for dx in range(-2, 3):
							var dist := absi(dx) + absi(dy)
							if dist <= 2:
								var f: float = foe_at.call(c + Vector2i(dx, dy))
								if k == "dragon":
									v += maxf(0.0, f) * TacticDB.power(k, "center" if dist == 0 else "ring1" if dist == 1 else "ring2", 1.0) + 0.3 * maxf(0.0, f)
								else:
									v += f * (TacticDB.power(k, "all", 0.3) + 0.4)
				"fire":
					for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						v += foe_at.call(c + d) * (0.9 if d == Vector2i.ZERO else clampf(0.4 * b.land.wind.mult(d), 0.05, 0.8))
					for d in BattleGrid.DIRS:                # 바람을 타고 다음 차례에 번질 곳
						v += foe_at.call(c + d * 2) * 0.2 * clampf(b.land.wind.mult(d) - 1.0, 0.0, 1.0)
					if b.land.is_tinder(c):                  # 마른 갈대밭: 한 번에 두 칸 둘레가 탄다
						for dy in range(-3, 4):
							for dx in range(-3, 4):
								var q := absi(dx) + absi(dy)
								if q >= 1 and q <= 3 and b.land.is_tinder(c + Vector2i(dx, dy)):
									v += foe_at.call(c + Vector2i(dx, dy)) * (0.8 if q <= 2 else 0.4)
				"dragon_line":
					var step := Vector2i(signi(c.x - u.cell.x), signi(c.y - u.cell.y))
					var n: Vector2i = u.cell + step
					while true:
						v += maxf(0.0, foe_at.call(n)) * TacticDB.power(k, "line", 1.1) + 0.2 * maxf(0.0, foe_at.call(n))
						if n == c:
							break
						n += step
				"tail":
					var fwd := Vector2i(signi(c.x - u.cell.x), 0) if absi(c.x - u.cell.x) >= absi(c.y - u.cell.y) else Vector2i(0, signi(c.y - u.cell.y))
					var side := Vector2i(-fwd.y, fwd.x)
					for hc in [c - side, c, c + side]:
						v += maxf(0.0, foe_at.call(hc)) * TacticDB.power(k, "row", 1.0)
				"rally":
					var n_al := 0
					for a in b.units:
						if a.hp > 0 and a.side == u.side and a != u and not a.acted and BattleGrid.manhattan(a.cell, c) <= int(TacticDB.power(k, "radius", 2)):
							n_al += 1
					v = n_al * (TacticDB.power(k, "next_attack", 1.25) - 1.0) / maxf(tp, 0.1)
			v *= tp * wm
			if k in ["fire", "dragon", "dragon_line"] and has_style(u, "fire"):
				v *= 1.3
			if k in once:
				v -= 1.5
			if v > best_v:
				best_v = v
				best_k = k
				best_c = c
	return [best_v, best_k, best_c]
