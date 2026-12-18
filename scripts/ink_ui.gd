class_name InkUI
extends RefCounted
## 게임 화면 UI(타이틀·편성·결과 알림)의 먹·종이 모양. 색은 편집기(EdCommon)와 같다.

const GAME_TITLE := "삼국지 수묵전"
const PAPER := Color(0.93, 0.9, 0.82)
const PAPER_DARK := Color(0.86, 0.81, 0.7)
const INK := Color(0.16, 0.13, 0.1)
const INK_SOFT := Color(0.38, 0.32, 0.26)
const RED := Color(0.62, 0.2, 0.14)
const RARITY_COL := {"common": Color(0.35, 0.3, 0.25), "rare": Color(0.15, 0.35, 0.55),
	"epic": Color(0.45, 0.2, 0.5), "legendary": Color(0.62, 0.2, 0.14)}
const RARITY_NAME := {"common": "보통", "rare": "희귀", "epic": "영웅", "legendary": "전설"}
const KIND_NAME := {"weapon": "무기", "armor": "갑옷", "horse": "명마", "book": "병서", "seal": "인수", "treasure": "보물"}


static func font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Malgun Gothic", "맑은 고딕", "Noto Sans CJK KR", "sans-serif"])
	return f


const SERIF := "res://assets/world/2d/fonts/NotoSerifKR-VF.ttf"
static var _serifs := {}


## 제목용 명조 (굵기 400~900). 게임에 든 글꼴이라 어느 PC 에서나 같은 모양이다.
static func serif(weight := 600) -> Font:
	if _serifs.has(weight):
		return _serifs[weight]
	var f: Font
	if ResourceLoader.exists(SERIF):
		var v := FontVariation.new()
		v.base_font = load(SERIF)
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		f = v
	else:
		var s := SystemFont.new()
		s.font_names = PackedStringArray(["Noto Serif KR", "Batang", "바탕", "serif"])
		s.font_weight = weight
		f = s
	_serifs[weight] = f
	return f


## 그림자 있는 종이 판.
static func paper(pad := 16, alpha := 0.97) -> StyleBoxFlat:
	var s := box(Color(PAPER.r, PAPER.g, PAPER.b, alpha), INK, 2, 5, pad)
	s.shadow_color = Color(0, 0, 0, 0.32)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 3)
	return s


static func rule(col := Color(0.16, 0.13, 0.1, 0.45)) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 주홍 인주 단추 (그 화면의 으뜸 행동 하나에만).
static func seal(b: Button) -> void:
	b.set_meta("snd", "ui_seal")
	var n := box(Color(0.66, 0.19, 0.12, 0.97), Color(0.36, 0.08, 0.05), 2, 4, 8)
	n.shadow_color = Color(0, 0, 0, 0.28)
	n.shadow_size = 5
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.78, 0.25, 0.16)
	var d := box(Color(0.5, 0.42, 0.37, 0.75), Color(0.36, 0.3, 0.26, 0.8), 2, 4, 8)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("disabled", d)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color(0.99, 0.95, 0.87))
	b.add_theme_color_override("font_disabled_color", Color(0.9, 0.86, 0.78, 0.8))


## 둥근 장수 얼굴 (없으면 이름 첫 글자).
static func face(display_name: String, px := 40) -> Control:
	var t: Texture2D = Portraits.face_for(display_name)
	if t:
		var r := TextureRect.new()
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.custom_minimum_size = Vector2(px, px)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return r
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(PAPER_DARK, INK_SOFT, 1, int(px / 2.0), 0))
	p.custom_minimum_size = Vector2(px, px)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(display_name.left(1), int(px * 0.48), INK_SOFT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


static func toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)


static func box(bg: Color, border: Color, bw := 2, radius := 4, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 17
	t.set_stylebox("panel", "PanelContainer", box(PAPER, INK, 2, 6, 16))
	t.set_stylebox("panel", "Panel", box(PAPER, INK, 2, 6, 16))
	t.set_stylebox("normal", "Button", box(Color(PAPER.r, PAPER.g, PAPER.b, 0.92), INK_SOFT, 2, 4, 8))
	t.set_stylebox("hover", "Button", box(PAPER_DARK, INK, 2, 4, 8))
	t.set_stylebox("pressed", "Button", box(Color(0.78, 0.72, 0.6), INK, 2, 4, 8))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), RED, 2, 4, 8))
	t.set_stylebox("disabled", "Button", box(Color(0.85, 0.82, 0.76, 0.6), Color(0.6, 0.56, 0.5), 1, 4, 8))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "Button", INK)
	t.set_color("font_hover_color", "Button", RED)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.5, 0.45))
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_stylebox("background", "ProgressBar", box(Color(0.8, 0.75, 0.64), INK_SOFT, 1, 2, 0))
	t.set_stylebox("fill", "ProgressBar", box(Color(0.3, 0.24, 0.18), Color(0.3, 0.24, 0.18), 0, 2, 0))
	var rail := box(Color(0.8, 0.75, 0.64), INK_SOFT, 1, 3, 3)
	t.set_stylebox("slider", "HSlider", rail)
	var fill := box(RED, RED, 0, 3, 3)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_stylebox("panel", "TooltipPanel", box(PAPER, INK, 1, 3, 8))
	t.set_color("font_color", "TooltipLabel", INK)
	return t


static func label(text: String, size := 17, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


## "무력 +2 · 이동 +1 · HP +10%" and traits/abilities by name.
static func bonus_text(item_id: String) -> String:
	TroopRules.load_data()
	var e: Dictionary = TroopRules.items.get(item_id, {})
	var parts: Array[String] = []
	const STAT := {"lead": "통솔", "war": "무력", "int": "지력", "pol": "정치", "cha": "매력",
		"def": "방어", "move": "이동", "range": "사거리"}
	const PCT := {"hp": "HP", "atk": "공격", "crit": "필살", "def": "방어", "pierce": "관통", "evade": "회피", "status_resist": "상태 저항",
		"skill_power": "스킬 위력", "fire_taken": "받는 불 피해", "arrow_taken": "받는 화살 피해"}
	var b: Dictionary = e.get("bonus", {})
	for k in ["lead", "war", "int", "pol", "cha", "hp", "atk", "def", "move", "range", "crit", "pierce", "evade", "status_resist", "skill_power", "fire_taken", "arrow_taken"]:
		if not b.has(k):
			continue
		var v := float(b[k])
		if PCT.has(k):
			parts.append("%s %+d%%" % [PCT[k], int(round(v * 100))])
		else:
			parts.append("%s %s" % [STAT[k], ("%+d" % int(v)) if v == floor(v) else ("%+.1f" % v)])
	for t in e.get("traits", []):
		parts.append("특성 " + String(TroopRules.traits.get(String(t), {}).get("name", t)))
	var ab: Dictionary = TroopRules.types.get("_abilities", {})
	for a in e.get("abilities", {}):
		parts.append("능력 " + String(ab.get(String(a), {}).get("name", a)))
	return " · ".join(parts) if not parts.is_empty() else "효과 없음"


static func item_name(item_id: String) -> String:
	TroopRules.load_data()
	return String(TroopRules.items.get(item_id, {}).get("name", item_id))


static func gen_name(gid: String) -> String:
	TroopRules.load_data()
	return String(TroopRules.gens.get(gid, {}).get("name", gid))
