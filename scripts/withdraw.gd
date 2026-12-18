class_name Withdraw
extends RefCounted
## 퇴각 규칙 (맵 유닛의 "withdraw"): 이름난 장수가 죽기 전에 물러난다.
##   "withdraw": {
##     "hp_below": 0.4,                      HP 가 이 비율 아래로 떨어지면 퇴각
##     "duel_with": ["liubei", "guanyu", "zhangfei"],   이 장수들과 맞붙으면 일기토 뒤 퇴각
##     "duel_min": 2,                        duel_with 중 반경 duel_radius 안에 이만큼 모이면 일기토
##     "duel_radius": 2,
##     "duel_text": "…", "text": "…"        화면 메시지
##     "fatal": true,                        일기토에서 쓰러진다 (물러나지 않고 전사, 상대는 다치지 않음 — 화웅)
##     "story": "res://assets/story/hulao_duel"   일기토 때 만화 연출 (캠페인에서 한 번만)
##     "story_mode": "book" | "scroll"       book = 만화책 넘기기(ComicBookViewer, 기본) / scroll = 세로 웹툰(WebtoonViewer)
##   }
## 물러난 장수는 전장에서 빠지며 격파로 친다(승리 조건 defeat 충족, 포획·전사 아님).
## 일기토: 모인 장수들이 한 합씩 겨루어 서로 상처를 입고(쓰러지지는 않음), 참가자는 경험치를 얻는다.

const DUEL_HIT := 0.09        # 일기토 한 합에 상대에게 주는 피해 (그 장수 최대 HP 비율)
const DUEL_BACK := 0.10       # 퇴각하는 장수가 각 참가자에게 돌려주는 피해
const DUEL_EXP := 30


static func check(b: Node, a: Node, t: Node) -> void:
	for u in [t, a]:
		if u == null or not is_instance_valid(u) or u.hp <= 0 or not u.has_meta("withdraw") or u.get_meta("withdrawn", false):
			continue
		var w: Dictionary = u.get_meta("withdraw")
		var duelists := _duelists(b, u, w)
		if duelists.size() >= int(w.get("duel_min", 2)):
			await _duel(b, u, duelists, w)
			return
		if float(u.hp) / maxf(1.0, u.max_hp) < float(w.get("hp_below", 0.0)):
			await _leave(b, u, String(w.get("text", "%s이(가) 물러났다" % u.display_name)))
			return


static func _duelists(b: Node, u: Node, w: Dictionary) -> Array:
	var out: Array = []
	var ids: Array = w.get("duel_with", [])
	if ids.is_empty():
		return out
	for o in b.units:
		if o.hp > 0 and o.side != u.side and String(o.id) in ids or (o.hp > 0 and o.side != u.side and String(o.get_meta("gid", "")) in ids):
			if BattleGrid.manhattan(o.cell, u.cell) <= int(w.get("duel_radius", 2)):
				out.append(o)
	return out


static func _wait(b: Node, s: float) -> void:
	if b.is_inside_tree() and not DisplayServer.get_name() == "headless":
		await b.get_tree().create_timer(s).timeout


static func _duel(b: Node, u: Node, duelists: Array, w: Dictionary) -> void:
	var names := PackedStringArray()
	for o in duelists:
		names.append(o.display_name)
	Morale.msg(b, String(w.get("duel_text", "일기토! %s 대 %s" % [u.display_name, "·".join(names)])))
	if String(w.get("story", "")) != "":
		if String(w.get("story_mode", "book")) == "scroll":
			await WebtoonViewer.play(b, String(w["story"]))    # 세로 스크롤 웹툰
		else:
			await ComicBookViewer.play(b, String(w["story"]))  # 만화책: 책장 넘기기 (자동 전투·헤드리스는 건너뜀)
	if u.has_method("shout"):
		u.shout("일기토!", Color(0.95, 0.8, 0.35))
	await _wait(b, 0.6)
	if w.get("fatal", false):
		_note(b, "duel", u, names)
		await _slay(b, u, duelists[0], w)
		return
	for o in duelists:
		if not is_instance_valid(o) or o.hp <= 0:
			continue
		o.face_cell(b.grid, u.cell)
		u.face_cell(b.grid, o.cell)
		if o.has_method("attack_anim"):
			o.attack_anim()
		u.take_damage(mini(u.hp - 1, maxi(1, int(u.max_hp * DUEL_HIT))))
		await _wait(b, 0.35)
		if u.has_method("attack_anim"):
			u.attack_anim()
		o.take_damage(mini(o.hp - 1, maxi(1, int(o.max_hp * DUEL_BACK))))
		TroopRules.gain_exp(o, DUEL_EXP)
		await _wait(b, 0.35)
	_note(b, "duel", u, names)
	await _leave(b, u, String(w.get("text", "%s이(가) 일기토 끝에 물러났다" % u.display_name)))


## 한 합에 쓰러뜨린다: 전사와 똑같이 처리 (사기·격파 특성·기록).
static func _slay(b: Node, u: Node, by: Node, w: Dictionary) -> void:
	by.face_cell(b.grid, u.cell)
	if by.has_method("attack_anim"):
		by.attack_anim()
	await _wait(b, 0.35)
	b.dmg_src = {"by": by, "kind": "attack"}
	u.take_damage(u.hp)
	b.dmg_src = {}
	TroopRules.gain_exp(by, DUEL_EXP * 2)
	Morale.msg(b, String(w.get("text", "%s이(가) 일기토 끝에 쓰러졌다" % u.display_name)))
	await _wait(b, 0.9)


static func _leave(b: Node, u: Node, text: String) -> void:
	u.set_meta("withdrawn", true)
	Morale.msg(b, text)
	Morale._record(b, "withdrew", u)
	print("[WITHDRAW] %s — %s" % [u.display_name, text])
	Morale.remove(b, u, "퇴각", Color(0.85, 0.75, 0.5))
	await _wait(b, 0.5)


static func _note(b: Node, kind: String, u: Node, names: PackedStringArray) -> void:
	print("[DUEL] %s 대 %s" % [u.display_name, "·".join(names)])
	var l: Array = b.get_meta("ext_duels", [])
	l.append({"unit": u.display_name, "with": Array(names)})
	b.set_meta("ext_duels", l)
