class_name AIRules
extends RefCounted
## 적군 AI·전투 점수의 조정값 (편집기에서 고칠 수 있게 데이터 파일로 뺀 것).
##   data/rules/ai.json     — 플래너 가중치 (저지·생존·위험 감수·후퇴선·집중 공격·대열), 난이도(ai_level)별 덮어쓰기
##   data/rules/score.json  — K/D/A·어시 창·목표·계책 점수, 점수 적응 문턱
##   data/ai_personality.json — 성향(이름·위험 기본값)과 장수별 성향
## 파일에 없는 키는 아래 기본값을 쓴다 (사전은 깊게 합친다). 각 파일의 "_doc" 이 키마다 설명한다.

const AI_PATH := "res://data/rules/ai.json"
const SCORE_PATH := "res://data/rules/score.json"
const PERSONALITY_PATH := "res://data/ai_personality.json"
const PERSONALITY_DEFAULTS := {
	"styles": {"balanced": {"name": "균형", "risk": 0.0}, "cautious": {"name": "신중", "risk": -0.4}, "ambush": {"name": "매복", "risk": -0.1},
		"raider": {"name": "기습", "risk": 0.2}, "stalwart": {"name": "사수", "risk": 0.0}, "reckless": {"name": "맹진", "risk": 0.5},
		"fire": {"name": "화공", "risk": -0.1}},
	"generals": {}
}

const AI_DEFAULTS := {
	"retreat_hp": {"general": 0.25, "stalwart": 0.12, "reckless": 0.1, "cautious": 0.35},
	"care": {"committed": 0.15, "uncommitted": 0.7, "guard": 0.25, "delay": 0.9, "retreat": 1.2, "fallback": 1.5,
		"wounded": 1.2, "vip": 1.5, "sniper": 1.6, "leader": 1.4, "skirmisher": 1.2},
	"goal_weight": {"default": 4.0, "guard": 2.0, "delay": 1.5, "retreat": 5.0, "flank": 5.0, "fallback": 3.0},
	"survival": {"defense": 25.0, "fire": 80.0, "flood": 25.0, "sniper_adjacent": 20.0, "move_cost": 0.3},
	"zone": {"base": 40.0, "per_cell": 15.0},
	"denial": {"enabled": true, "hold_care": 0.5, "check_stops": 10, "vip_radius": 1, "gate_foe_range": 3, "rect_foe_range": 4},
	"risk": {"enabled": true, "war_center": 75.0, "war_div": 100.0, "war_min": -0.1, "war_max": 0.2, "leader": -0.5,
		"desperate_army_ratio": 0.3, "deadline_turns": 3, "deadline_step": 0.15, "runner_one_turn": 0.5, "runner_two_turns": 0.25,
		"randomness": 0.1, "care_scale": 0.5, "care_min": 0.5, "care_max": 1.5, "careful_zone": 2.0,
		"bold_threshold": 1.0, "bold_care": 0.25, "bold_bonus": 40.0, "note_hp": 0.25,
		"opp_kill": 1.0, "opp_wounded": 0.6, "opp_wounded_hp": 0.4, "opp_star": 0.4, "morale_low": 50.0},
	"morale": {"care_below": 60.0, "retreat_below": 40.0},
	"focus": {"share": 0.3, "bonus": 10.0, "regroup_mult": 2.0},
	"cohesion": {"commit_share": 0.6, "max_wait": 2},
	"sally_stall": 3,
	"crossing": {"enabled": true, "base": 0.55, "outnumbered": 0.2, "random": 0.3, "near": 9, "pocket": 7, "max_landed": 4, "kill_share": 0.7,
		"max_wait": 3, "cooldown": 3, "ring_min": 3, "ring_max": 5, "landing_penalty": 45.0, "focus": 1.4, "care": 0.9, "goal": 2.0},
	"sortie": {"enabled": true, "range": 4, "muster": 6, "share": 0.6, "local": 0.8, "keep": 0.34, "retreat": 0.45, "outnumbered": 1.6, "care": 0.25},
	"retreat_army_ratio": 0.35,
	"levels": {}
}

const SCORE_DEFAULTS := {
	"dealt": 0.25, "kill": 25.0, "assist": 10.0, "death": 20.0, "assist_rounds": 1,
	"self_harm": 0.6, "tactic_dmg": 0.5, "tactic_per_foe": 6.0, "rally_per_ally": 4.0,
	"objective_dmg": 0.5, "objective_kill": 40.0, "gate_dmg": 0.3,
	"post_turn": 2.0, "block_turn": 3.0, "runner_step": 2.0, "survive_turn": 2.0,
	"adapt": {"window": 2, "cautious_taken": 0.35, "cautious_dealt": 0.5, "spearhead_score": 25.0, "spearhead_hp": 0.5,
		"spread_losses": 40.0, "spread_share": 0.4, "hunt_share": 0.35, "star_score": 40.0,
		"cautious_care": 1.8, "cautious_goal": 0.7, "spearhead_care": 0.6, "hunt_prio": 1.5, "star_prio": 1.2,
		"avoid_mult": 2.0, "spread_penalty": 6.0}
}

static var _ai_file = null
static var _score = null
static var _pers = null


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## Deep merge: values of `over` win; nested dictionaries merge; keys starting with "_" are skipped.
static func merged(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in over:
		if String(k).begins_with("_"):
			continue
		if out.get(k) is Dictionary and over[k] is Dictionary:
			out[k] = merged(out[k], over[k])
		else:
			out[k] = over[k]
	return out


## Planner tunables for an ai_level (0 입문 / 1 보통 / 2 명장; -1 = no override): file over defaults, then
## the file's levels[str(level)] over that.
static func ai(level := -1) -> Dictionary:
	if _ai_file == null:
		_ai_file = merged(AI_DEFAULTS, _read(AI_PATH))
	var lv = _ai_file.get("levels", {}).get(str(level), {})
	return merged(_ai_file, lv) if lv is Dictionary and not lv.is_empty() else _ai_file


static func score() -> Dictionary:
	if _score == null:
		_score = merged(SCORE_DEFAULTS, _read(SCORE_PATH))
	return _score


## {styles: {id: {name, risk}}, generals: {gid: {style, risk}}}.
static func personality() -> Dictionary:
	if _pers == null:
		_pers = merged(PERSONALITY_DEFAULTS, _read(PERSONALITY_PATH))
	return _pers


## Drop the caches (an editor saved the files).
static func reload() -> void:
	_ai_file = null
	_score = null
	_pers = null
