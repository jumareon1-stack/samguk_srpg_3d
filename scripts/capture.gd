class_name Capture
extends RefCounted
## 항복·포획·등용. 이름 있는 적장(data/generals.json 의 gid 를 가진 장수 부대)이 아군의 공격으로 HP 15% 이하가
## 되거나(치명타 포함), 와해한 채 아군 둘 이상에게 둘러싸이면 포획 판정을 한다:
## 공격한 장수의 매력(또는 아군 총대장 매력의 0.8배 중 큰 값) 대 적장의 통솔, 의리·결사·불굴 특성(어렵다),
## 인덕·명성(쉽다), 와해·낮은 사기(쉽다), 두목(어렵다). 잡히면 전장에서 빠지고(격파로 친다) 전투 끝에 명단이 남는다.
## 캠페인: 장의 "recruit": [gid…] 에 든 장수는 등용(Campaign.join), 이미 보상으로 합류하면 보너스 금, 나머지는 석방(금).

## 수치는 모두 data/rules/capture.json (키 설명은 그 파일의 "_doc"); 없는 키는 아래 기본값.


static var off := false            # --capture=off (비교 시뮬레이션): 포획 판정 없음


static func k(path: String, def: float) -> float:
	return RulesData.num("capture", path, def)


static func hp_line() -> float:
	return k("hp_line", 0.15)


## A named enemy general (not a generic troop unit, not already gone).
static func eligible(t: Node) -> bool:
	if t.has_meta("withdraw") and t.get_meta("withdraw").get("fatal", false):      # 여기서 죽을 장수 (화웅)
		return false
	if t.side != "enemy" or t.hp <= 0 or t.has_meta("captured"):
		return false
	var gid := String(t.get_meta("gid", ""))
	TroopRules.load_data()
	return gid != "" and TroopRules.gens.has(gid) and bool(t.get("general"))


static func _cha(u: Node) -> float:
	return float(u.get_meta("stats", {}).get("cha", 50))


## The player's commander (lose rule "dead" ids, or the default caocao id) still on the field, or null.
static func commander(b: Node):
	var R: Dictionary = b.grid.rules
	for c in R.get("lose", [{"type": "dead", "ids": [String(R.get("commander", "caocao"))]}]):
		if String(c.get("type", "")) == "dead":
			for id in c.get("ids", []):
				for u in b.units:
					if u.id == String(id) and u.hp > 0 and u.side == "player":
						return u
	return null


## Capture chance 0.05..0.7 for attacker a (player) against t.
static func chance(b: Node, a: Node, t: Node) -> float:
	var cha := _cha(a) if a else 50.0
	var cmd = commander(b)
	if cmd:
		cha = maxf(cha, _cha(cmd) * k("commander_cha_mult", 0.8))
	var lead := float(t.get_meta("stats", {}).get("lead", 50))
	var p := k("base", 0.2) + (cha - lead) / maxf(1.0, k("cha_div", 180))
	var tt := TroopRules.unit_traits(t)
	for x in RulesData.list("capture", "hard_traits", ["uiri", "gyeolsa", "bulgul"]):
		if x in tt:
			p -= k("hard_penalty", 0.12)
	var at := TroopRules.unit_traits(a) if a else []
	if cmd:
		at = at + TroopRules.unit_traits(cmd)
	for x in RulesData.list("capture", "soft_traits", ["indeok", "myeongseong", "oegyo"]):
		if x in at:
			p += k("soft_bonus", 0.08)
			break
	if Morale.is_routed(t):
		p += k("routed_bonus", 0.2)
	p += maxf(0.0, Morale.low() - Morale.get_m(t)) / maxf(1.0, k("low_morale_div", 200))
	if t.is_boss:
		p -= k("boss_penalty", 0.15)
	return clampf(p, k("min", 0.05), k("max", 0.7))


## Before a blow of `dmg` from a lands on t: does it leave t at ≤15% (or kill) and the capture roll succeed?
static func check(b: Node, a: Node, t: Node, dmg: int) -> bool:
	if off or a == null or a.side != "player" or not eligible(t):
		return false
	if float(t.hp - dmg) > hp_line() * float(t.max_hp):
		return false
	return b.rng.randf() < chance(b, a, t)


## Probability (0..1) that a blow of dmg_lo..dmg_hi (uniform, crit chance pc ×1.5) leaves t ≤15%.
static func low_prob(t: Node, lo: float, hi: float, pc: float) -> float:
	var need := float(t.hp) - hp_line() * float(t.max_hp)
	var f := func(l: float, h: float) -> float:
		if h <= l:
			return 1.0 if h >= need else 0.0
		return clampf((h - need) / (h - l), 0.0, 1.0)
	return (1.0 - pc) * f.call(lo, hi) + pc * f.call(lo * 1.5, hi * 1.5)


## t is taken: off the field with "포획!", listed for the battle's end.
static func take(b: Node, a: Node, t: Node) -> void:
	t.set_meta("captured", true)
	Morale._record(b, "captured", t)
	Morale.msg(b, "%s이(가) %s을(를) 사로잡았다!" % [a.display_name if a else "아군", t.display_name])
	Morale.remove(b, t, "포획!", Color(1.0, 0.85, 0.3))
	if a and a.hp > 0:
		TroopRules.gain_exp(a, int(k("capture_exp", 20)))


## End-of-battle lines: "포획: 황충, 위연" / "패주: …".
static func end_lines(b: Node) -> Array[String]:
	var out: Array[String] = []
	var cap: Array = b.get_meta("ext_captured", [])
	if not cap.is_empty():
		out.append("포획: " + ", ".join(cap.map(func(x): return String(x["name"]))))
	var fled: Array = b.get_meta("ext_fled", [])
	if not fled.is_empty():
		out.append("와해·패주 %d부대" % fled.size())
	return out


## Campaign: what becomes of the captured (call after the chapter's rewards). Returns reward lines.
## recruit = the chapter's "recruit" gids. join_fn(gid) adds to the roster; has_fn(gid) tells if already in.
static func resolve(captured: Array, recruit: Array, has_fn: Callable, join_fn: Callable) -> Dictionary:
	var lines: Array[String] = []
	var gold := 0
	var seen := {}
	for c in captured:
		var gid := String(c.get("gid", ""))
		if gid == "" or seen.has(gid):
			continue
		seen[gid] = true
		var nm := String(c.get("name", gid))
		if gid in recruit:
			if has_fn.call(gid):
				var jg := int(k("joined_gold", 200))
				lines.append("%s 포획 — 이미 합류, 사기 진작 +%d 금" % [nm, jg])
				gold += jg
			else:
				join_fn.call(gid)
				lines.append("%s 포획 → 등용, 합류!" % nm)
		else:
			var rg := int(k("release_gold", 100))
			lines.append("%s 포획 → 석방 (명성 · +%d 금)" % [nm, rg])
			gold += rg
	return {"lines": lines, "gold": gold}
