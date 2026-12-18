class_name InkWipe
extends CanvasLayer
## 장면 전환. 전투·월드맵으로 갈 때는 먹이 번지며 로딩 그림(assets/ui/loading)이 드러나고, 뒤에서 장면을 미리 읽는 동안
## 붓 획이 그어진다 (LoadJobs). 타이틀처럼 가벼운 장면은 먹만 스쳐 간다.
##   InkWipe.go(tree, "res://scenes/battle.tscn", "박망파 화공")
## headless·자동 전투·화면 찍기(--autoplay, --shot …)에서는 곧바로 바꾼다.

const DIRECT := ["autoplay", "shot", "wshot", "go", "replay", "autowin", "autolose", "demo", "strike"]
const ART_DIR := "res://assets/ui/loading/"
const SHOW_MIN := 1.6             # 로딩 그림을 적어도 이만큼은 보인다 (초)
static var busy := false

var bar: ColorRect                # 붓 획 (진행)
var status: Label
var _mat: ShaderMaterial
var _box: Control


static func go(tree: SceneTree, scene: String, title := "") -> void:
	var direct := DisplayServer.get_name() == "headless"
	for a in OS.get_cmdline_user_args():
		direct = direct or a.trim_prefix("--").get_slice("=", 0) in DIRECT
	tree.paused = false
	if direct:
		tree.change_scene_to_file(scene)
		return
	if busy:
		return
	busy = true
	var w := InkWipe.new()
	w.layer = 120
	tree.root.add_child(w)
	await w._run(tree, scene, title)
	busy = false
	w.queue_free()


static func data() -> Dictionary:
	var d: Variant = BattleGrid.read_json("res://data/loading.json")
	return d if d is Dictionary else {}


## 이 장면의 로딩 그림 ("" = 먹만).
static func art_for(scene: String) -> String:
	var d := data()
	var id := ""
	if scene.ends_with(LoadJobs.BATTLE):
		id = String((d.get("art", {}) as Dictionary).get(LoadJobs.battle_map(), d.get("default", "")))
	elif scene.ends_with(LoadJobs.WORLD):
		id = String(d.get("world", ""))
	var p := ART_DIR + id + ".png"
	return p if id != "" and ResourceLoader.exists(p) else ""


func _run(tree: SceneTree, scene: String, title: String) -> void:
	Sfx.play("brush")
	var art := art_for(scene)
	build(art, title, _chapter_tag())
	var tw := create_tween()
	tw.tween_method(_cover, 0.0, 1.0, 0.75 if art != "" else 0.45)
	if _box:
		tw.parallel().tween_property(_box, "modulate:a", 1.0, 0.45).set_delay(0.45)
	await tw.finished
	if art == "":
		tree.change_scene_to_file(scene)
	else:
		var jobs := LoadJobs.start(scene)
		status.text = jobs.label
		var t0 := Time.get_ticks_msec()
		var p := 0.0
		while not jobs.done() or (Time.get_ticks_msec() - t0) < SHOW_MIN * 1000.0:
			await tree.process_frame
			var t := (Time.get_ticks_msec() - t0) / 1000.0
			# 실제 진행을 따르되 멈춰 보이지 않게 조금씩 기어간다
			var to := maxf(jobs.progress() * 0.9, 0.82 * (1.0 - exp(-t * 0.7)))
			p = maxf(p, lerpf(p, to, 1.0 - exp(-5.0 * get_process_delta_time())))
			set_progress(p)
		jobs.collect()
		status.text = "군사를 세우는 중" if scene.ends_with(LoadJobs.BATTLE) else status.text
		set_progress(maxf(p, 0.92))
		await tree.process_frame
		await tree.process_frame
		tree.change_scene_to_file(scene)
		await tree.process_frame
		await tree.process_frame
		jobs.release()
		set_progress(1.0)
	for i in 4:                                      # 새 장면이 서고 첫 화면이 그려질 때까지
		await tree.process_frame
	var tw2 := create_tween()
	if _box:
		tw2.tween_property(_box, "modulate:a", 0.0, 0.25)
	tw2.parallel().tween_method(_cover, 1.0, 0.0, 0.7)
	for c in get_children():
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	await tw2.finished


func _cover(x: float) -> void:
	_mat.set_shader_parameter("p", x)


func set_progress(x: float) -> void:
	if bar:
		(bar.material as ShaderMaterial).set_shader_parameter("p", clampf(x, 0.0, 1.0))


## "제 3 장" (이야기를 하는 중이 아니면 "").
static func _chapter_tag() -> String:
	var c: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Campaign")
	return "제 %d 장" % (c.chapter + 1) if c and c.active and not c.finished() else ""


## 화면을 짓는다. 시험(tests/manual)에서는 이것만 불러 모양을 본다.
func build(art: String, title: String, tag: String) -> void:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float p = 0.0;
uniform bool has_art = false;
uniform sampler2D art : source_color, filter_linear;
uniform float art_aspect = 1.75;
float h(vec2 v){ uint x = uint(int(v.x) + 4096) * 374761393u + uint(int(v.y) + 4096) * 668265263u; x = (x ^ (x >> 13u)) * 1274126177u; return float((x ^ (x >> 16u)) & 65535u) / 65535.0; }
float n(vec2 v){ vec2 i = floor(v); vec2 f = fract(v); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment(){
	vec2 v = UV * vec2(16.0, 9.0);
	float k = 0.0;                         // 층마다 돌려서 모눈이 드러나지 않게 겹친 노이즈
	vec2 u = v * 0.45 + 3.0;
	float w = 0.5;
	for (int i = 0; i < 6; i++) { k += n(u) * w; u = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * u + 11.3; w *= 0.5; }
	k = mix(k, UV.x, 0.45);
	vec3 ink = vec3(0.085, 0.07, 0.058);
	float a = smoothstep(k - 0.12, k + 0.12, p * (has_art ? 1.75 : 1.3) - 0.13);
	vec3 c = ink;
	if (has_art) {                         // 먹이 앞서 가고 그림이 뒤따라 드러난다
		float scr = abs(dFdx(UV).x / dFdy(UV).y);      // 화면 높이 ÷ 너비
		float want = 1.0 / (scr * art_aspect);       // 화면비가 달라도 꽉 채운다 (오른쪽 아래 기준)
		vec2 q = want > 1.0 ? vec2(UV.x, 1.0 - (1.0 - UV.y) / want) : vec2(1.0 - (1.0 - UV.x) * want, UV.y);
		q = (q - vec2(1.0)) / (1.0 + 0.03 * sin(TIME * 0.12)  + 0.03) + vec2(1.0);
		c = mix(ink, texture(art, q).rgb, smoothstep(k - 0.05, k + 0.16, p * 1.75 - 0.55));
	}
	COLOR = vec4(c, a);
}"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("p", 0.0)
	r.material = _mat
	add_child(r)
	if art == "":
		return
	var tex: Texture2D = load(art)
	_mat.set_shader_parameter("has_art", true)
	_mat.set_shader_parameter("art", tex)
	_mat.set_shader_parameter("art_aspect", float(tex.get_width()) / tex.get_height())
	_box = Control.new()
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.modulate.a = 0.0
	add_child(_box)
	var v := VBoxContainer.new()
	v.position = Vector2(96, 150)
	v.add_theme_constant_override("separation", 16)
	_box.add_child(v)
	if tag != "":
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", InkUI.box(InkUI.RED, Color(0.45, 0.12, 0.08), 2, 4, 6))
		p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var l := InkUI.label(" %s " % tag, 22, Color(0.98, 0.93, 0.86))
		l.add_theme_font_override("font", InkUI.serif(700))
		p.add_child(l)
		v.add_child(p)
	var t := InkUI.label(title if title != "" else "천하를 펼치다", 68, InkUI.INK)
	t.add_theme_font_override("font", InkUI.serif(900))
	v.add_child(t)
	var mist := TextureRect.new()                   # 글 밑에 깔리는 옅은 안개
	var gt := GradientTexture2D.new()
	gt.gradient = Gradient.new()
	gt.gradient.colors = PackedColorArray([Color(0.95, 0.91, 0.81, 0.0), Color(0.95, 0.91, 0.81, 0.9)])
	gt.fill_to = Vector2(0, 1)
	mist.texture = gt
	mist.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	mist.offset_top = -210
	mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(mist)
	var foot := VBoxContainer.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 96
	foot.offset_right = -96
	foot.offset_top = -132
	foot.offset_bottom = -44
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 10)
	_box.add_child(foot)
	var tips: Array = data().get("tips", [])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	foot.add_child(row)
	var tl := InkUI.label("병법", 20, InkUI.RED)
	tl.add_theme_font_override("font", InkUI.serif(800))
	var tip := InkUI.label(String(tips[randi() % tips.size()]) if not tips.is_empty() else "", 20, InkUI.INK)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status = InkUI.label("", 18, InkUI.INK)
	for l in [tl, tip, status]:                      # 그림 위에서도 읽히게 종이빛 테를 두른다
		l.add_theme_constant_override("outline_size", 8)
		l.add_theme_color_override("font_outline_color", Color(0.94, 0.9, 0.8, 0.85))
		row.add_child(l)
	bar = ColorRect.new()
	bar.custom_minimum_size = Vector2(0, 22)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bs := Shader.new()
	bs.code = """shader_type canvas_item;
uniform float p = 0.0;
float h(vec2 v){ uint x = uint(int(v.x) + 4096) * 374761393u + uint(int(v.y) + 4096) * 668265263u; x = (x ^ (x >> 13u)) * 1274126177u; return float((x ^ (x >> 16u)) & 65535u) / 65535.0; }
float n(vec2 v){ vec2 i = floor(v); vec2 f = fract(v); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment(){                           // 왼쪽에서 오른쪽으로 긋는 마른 붓 획
	float y = abs(UV.y - 0.5) * 2.0;
	float body = 0.62 + 0.22 * n(vec2(UV.x * 26.0, 3.0)) - 0.2 * UV.x;
	float hair = n(vec2(UV.x * 18.0, UV.y * 22.0));
	float tip = p - UV.x + (hair - 0.5) * 0.035;
	float a = smoothstep(body, body - 0.22, y) * smoothstep(0.0, 0.006, tip) * step(0.001, p);
	a *= mix(1.0, smoothstep(0.3, 0.55, hair + 0.25 * (1.0 - y)), smoothstep(0.35, 1.0, UV.x) * 0.7 + 0.3 * smoothstep(0.08, 0.0, tip));
	float line = smoothstep(0.09, 0.0, y) * 0.28;       // 아직 긋지 않은 길
	vec3 c = mix(vec3(0.12, 0.1, 0.08), vec3(0.62, 0.2, 0.14), smoothstep(0.05, 0.0, tip) * step(p, 0.995));
	COLOR = vec4(c, max(a * 0.95, line));
}"""
	var bm := ShaderMaterial.new()
	bm.shader = bs
	bar.material = bm
	foot.add_child(bar)
