class_name Treasures
extends RefCounted
## 이름난 보물(data/items.json 의 명품 — grade 없는 것)의 도감 자료: 늘어놓는 순서, 캠페인에서 얻는 곳, 그림.
## 그림은 assets/items/<id>.png 나 .webp 를 넣으면 저절로 쓰인다. 없으면 먹 고리 안에 한자 한 글자로 대신한다.

const ART_DIR := "res://assets/items/"
const GROUPS := [["weapon", "무기"], ["armor", "갑옷"], ["horse", "명마"], ["book", "병서"], ["seal", "인수"], ["treasure", "보물"]]
const SIGIL := {"armor": "甲", "horse": "馬", "book": "書", "seal": "印", "treasure": "寶"}


## 도감 차례: 종류 → 등급 높은 것 → 자료 차례. kind "" = 모두.
static func ids(kind := "") -> Array:
	TroopRules.load_data()
	var out: Array = []
	for g in GROUPS:
		if kind != "" and kind != g[0]:
			continue
		for rank in [3, 2, 1, 0]:
			for id in TroopRules.items:
				if Growth.is_named(id) and String(TroopRules.items[id].get("kind", "")) == g[0] and Growth.rarity_rank(id) == rank:
					out.append(String(id))
	return out


## 이 캠페인에서 처음 얻는 장 (0부터). -1 = 얻을 길이 없다. 이야기·보상으로 주는 것이 먼저, 다음이 주인의 합류.
static func source(data: Dictionary, id: String) -> int:
	var chapters: Array = data.get("chapters", [])
	for i in chapters.size():
		for g in gifts(chapters[i]):
			for it in g.get("items", []):
				if String(it.get("id", "")) == id:
					return i
	var who := String(TroopRules.items.get(id, {}).get("owner", ""))
	if who == "":
		return -1
	if who in data.get("roster_start", []):
		return 0
	for i in chapters.size():
		if who in chapters[i].get("recruit", []):
			return i
		for g in gifts(chapters[i]):
			if who in g.get("join", []):
				return i
	return -1


## 장이 주는 것들: 이야기 중의 합류 단계 {"join": […], "items": […]} 와 승리 보상.
static func gifts(ch: Dictionary) -> Array:
	var out: Array = []
	for part in ["intro", "win"]:
		for st in ch.get(part, []):
			if st.has("join"):
				out.append(st)
	out.append(ch.get("rewards", {}))
	return out


static func art(id: String) -> Texture2D:
	for ext in [".png", ".webp"]:
		if ResourceLoader.exists(ART_DIR + id + ext):
			return load(ART_DIR + id + ext)
	return null


## 그림이 없을 때 대신 쓰는 글자: 무기는 한자 이름의 끝 글자(刀 矛 戟 …), 나머지는 종류.
static func sigil(id: String) -> String:
	var e: Dictionary = TroopRules.items.get(id, {})
	return String(SIGIL.get(String(e.get("kind", "")), String(e.get("hanja", "寶")).right(1)))


static func color(id: String) -> Color:
	return InkUI.RARITY_COL.get(String(TroopRules.items.get(id, {}).get("rarity", "common")), InkUI.INK)


## 보물 그림 px×px. known=false 면 먹 그림자(그림이 있으면 검게, 없으면 "?").
static func picture(id: String, px := 120, known := true) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var t := art(id)
	if t:
		c.add_child(_pic(t, Color.WHITE if known else Color(0.1, 0.08, 0.06, 0.8)))
		return c
	var col := color(id) if known else Color(0.3, 0.26, 0.22, 0.5)
	var ring: Texture2D = load("res://assets/fx/ring_brush.png")
	c.add_child(_pic(ring, Color(col, 0.85 if known else 0.4)))
	var l := InkUI.label(sigil(id) if known else "?", int(px * 0.46), col)
	l.add_theme_font_override("font", InkUI.serif(800))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(l)
	return c


static func _pic(t: Texture2D, col: Color) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.modulate = col
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 특성 설명 줄 (bbcode), 도감·장비 탭이 함께 쓴다.
static func trait_lines(id: String) -> String:
	var out := ""
	for t in TroopRules.items.get(id, {}).get("traits", []):
		var td: Dictionary = TroopRules.traits.get(String(t), {})
		out += "\n[color=#a3271c]%s[/color] — %s" % [String(td.get("name", t)), String(td.get("description", ""))]
	return out


static func fits_line(id: String) -> String:
	var fits: Array = TroopRules.items.get(id, {}).get("fits", [])
	if fits.is_empty():
		return ""
	return "맞는 계열: %s (아니면 효과 절반)" % ", ".join(fits.map(func(f): return String(TroopRules.APT_FAMILY_NAME.get(f, f))))
