class_name Wind
extends RefCounted
## 바람: 8방향과 세기(0 없음 · 1 약함 · 2 강함). 불이 번지는 방향을 정한다 (battle_land.gd, docs/전투맵.md "바람").
## 이름은 불어오는 쪽이다: 동남풍(SE)은 북서쪽으로 분다. 맵의 위쪽(0행)이 북쪽.
## 맵 규칙 rules.wind: {"from": "SE", "strength": 0|1|2, "fixed": true, "every": 3, "plan": [{"turn", "from", "strength"}]}
##   모두 생략 가능 — 없으면 무작위로 시작해 몇 턴마다 바뀐다. 바뀌기 한 턴 앞에 알린다.
## 수치는 data/rules/battlefield.json "wind".

const FROM := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const TO := {"N": Vector2i(0, 1), "NE": Vector2i(-1, 1), "E": Vector2i(-1, 0), "SE": Vector2i(-1, -1),
	"S": Vector2i(0, -1), "SW": Vector2i(1, -1), "W": Vector2i(1, 0), "NW": Vector2i(1, 1)}
const NAME := {"N": "북풍", "NE": "북동풍", "E": "동풍", "SE": "동남풍", "S": "남풍", "SW": "남서풍", "W": "서풍", "NW": "북서풍"}
const FORCE := ["잔잔함", "약함", "강함"]

var b
var from := "N"
var power := 0
var fixed := false
var next := {}                     # 다음 턴에 바뀔 바람 {from, strength}
var change_at := 0
var changed := Callable()          # 바람이 바뀌었을 때 (화면 효과)


static func num(path: String, def: float) -> float:
	return RulesData.num("battlefield", "wind." + path, def)


func setup(battle) -> void:
	b = battle
	var W: Dictionary = b.grid.rules.get("wind", {})
	var w0 := RulesData.list("battlefield", "wind.start_weights", [0.25, 0.5, 0.25])
	from = String(W.get("from", FROM[b.rng.randi_range(0, 7)]))
	if not TO.has(from):
		from = "N"
	var r: float = b.rng.randf()
	power = 0 if r < float(w0[0]) else (1 if r < float(w0[0]) + float(w0[1]) else 2)
	power = clampi(int(W.get("strength", power)), 0, 2)
	fixed = bool(W.get("fixed", false))
	change_at = 1 + _gap()


func _gap() -> int:
	var W: Dictionary = b.grid.rules.get("wind", {})
	return maxi(2, int(W.get("every", num("every", 3)))) + (0 if W.has("every") else b.rng.randi_range(0, int(num("every_rand", 1))))


## 지금 세기. 태풍·황사 때는 늘 강하다.
func strength() -> int:
	if b != null and b.get("_nature") != null and String(b._nature.weather) in ["typhoon", "sandstorm"]:
		return 2
	return power


func to() -> Vector2i:
	return TO[from]


func label() -> String:
	var s := strength()
	return "바람 없음" if s == 0 else "%s · %s" % [NAME[from], FORCE[s]]


## 예고 한 줄 ("" = 바뀔 일이 없다).
func notice() -> String:
	if next.is_empty():
		return ""
	var s := int(next["strength"])
	return "다음 턴: " + ("바람이 잔다" if s == 0 else "%s %s" % [NAME[next["from"]], FORCE[s]])


func set_now(f: String, s: int, keep := false) -> void:
	from = f
	power = s
	fixed = fixed or keep
	next = {}
	if changed.is_valid():
		changed.call()


## 한 라운드의 불이 번진 뒤에 부른다 (turn = 이제 시작하는 턴): 화면에 보이던 바람이 늘 그 라운드의 불을 민다.
func round_end(turn: int) -> void:
	if b == null:
		return
	var plan: Array = b.grid.rules.get("wind", {}).get("plan", [])
	if not plan.is_empty():
		for p in plan:
			if int(p["turn"]) == turn:
				set_now(String(p["from"]), int(p.get("strength", 1)))
				b._set_msg("바람이 바뀌었다 — " + label())
		for p in plan:
			if int(p["turn"]) == turn + 1:
				next = {"from": String(p["from"]), "strength": int(p.get("strength", 1))}
		return
	if fixed:
		return
	if turn >= change_at and not next.is_empty():
		set_now(String(next["from"]), int(next["strength"]))
		change_at = turn + _gap()
		b._set_msg("바람이 바뀌었다 — " + label())
	elif turn >= change_at - 1:
		change_at = turn + 1
		var i: int = FROM.find(from) + [-2, -1, -1, 0, 1, 1, 2][b.rng.randi_range(0, 6)]
		var s := clampi(power + b.rng.randi_range(-1, 1), 0, 2)
		if FROM[posmod(i, 8)] == from and s == power:
			i += 1
		if s == 0 and power == 0:
			s = 1
		next = {"from": FROM[posmod(i, 8)], "strength": s}


## 불이 d 쪽(이웃 칸)으로 번질 확률의 배수.
func mult(d: Vector2i) -> float:
	var s := strength()
	if s == 0 or d == Vector2i.ZERO:
		return 1.0
	var key := "strong" if s == 2 else "weak"
	var side := num(key + ".side", 0.6 if s == 2 else 0.8)
	var cos := Vector2(to()).normalized().dot(Vector2(d).normalized())
	if cos >= 0.0:
		return lerpf(side, num(key + ".down", 2.4 if s == 2 else 1.6), cos)
	return lerpf(side, num(key + ".up", 0.1 if s == 2 else 0.35), -cos)


## 강풍에 불씨가 건너뛰어 닿는 칸 (없으면 ZERO): 곧은 바람은 두 칸 앞, 비낀 바람은 대각선 칸.
func ember_step() -> Vector2i:
	if strength() < 2:
		return Vector2i.ZERO
	var d := to()
	return d if d.x != 0 and d.y != 0 else d * 2
