extends SceneTree
## 월드맵 행군 그림 굽기: 병사·장수·배 모형을 걷는 동작으로 찍어 assets/world/2d/march/<id>.png 로 낸다.
## 한 장 = 가로 FRAMES(걸음) × 세로 DIRS(방향: 남·남동·동·북동·북, 서쪽은 게임에서 뒤집는다), 칸 CELL px.
## 세력 색이 들어갈 천은 자홍색 명암으로 남기고 shaders/march_tint.gdshader 가 칠한다.
##   godot --path . --script tools/world/bake_march.gd [-- --only=spear,boat]

const OUT := "res://assets/world/2d/march/"
const CELL := 128
const FRAMES := 8
const DIRS := 5
const PITCH := 34.0                 # 고지도의 성 그림과 비슷한 내려다보는 각도
const T := "res://assets/units/troops/"
const H := "res://assets/units/heroes/"
const SHIP := "res://assets/structures/painted/"
## 모형 재질 바꾸기: 흰 전포 → 세력 색(자홍), 흰 말 → 갈색
const REMAP := {"M_e5e5e0": "cloth", "M_e0dbcc": "cloth", "M_335b8c": "cloth", "M_510f42": "cloth", "M_60144c": "cloth", "M_19515b": "cloth", "M_0f282d": "cloth",
	"M_white_h": "7a5434", "M_bfbcb2": "33231a", "M_8c1e0f": "8c2a18"}
## id -> 모형, 몸을 흔드는 방식(foot 걷기 · horse 말 · cart 수레 · hero 모형의 walk · ship 물결), 화면 높이(m)
const KINDS := {
	"spear": [T + "spear.glb", "foot", 2.9], "halberd": [T + "halberd.glb", "foot", 2.9], "heavy": [T + "heavy.glb", "foot", 2.9],
	"bow": [T + "bow.glb", "foot", 2.9], "peasant": [T + "peasant.glb", "foot", 2.9], "civilian": [T + "peasant.glb", "foot", 2.9],
	"cavalry": [T + "cavalry.glb", "horse", 3.9], "tiger_cav": [T + "tiger_cav.glb", "horse", 3.9],
	"xiliang_cav": [T + "xiliang_cav.glb", "horse", 3.9], "baima": [T + "baima.glb", "horse", 3.9],
	"supply": [T + "supply.glb", "cart", 4.2],
	"hero_foot": [H + "hero_foot_spear.glb", "hero", 1.95], "hero_fan": [H + "hero_foot_fan.glb", "hero", 1.95],
	"hero_horse": [H + "hero_horse_spear.glb", "hero", 2.65], "hero_halberd": [H + "hero_horse_halberd.glb", "hero", 2.65],
	"boat": [SHIP + "boat.glb", "ship", 3.0], "warship": [SHIP + "jiangdong/warship.glb", "ship", 3.2],
}
const BODY := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform float ph = 0.0; uniform int gait = 0; uniform vec4 flat_col : source_color = vec4(0.0);
uniform sampler2D tex : source_color, filter_linear_mipmap; uniform bool use_tex = false; uniform bool use_flat = false;
uniform float grow = 0.0; uniform bool line = false; uniform bool hair = false; uniform vec3 wood = vec3(1.0);
varying vec3 vc; varying vec3 wn;
vec3 gait_move(vec3 v) {
	if (gait == 1 && v.y < 0.8 && abs(v.z) < 0.42) {            // 사람 다리: 엉덩이를 축으로 앞뒤로
		v.z += sin(ph + (v.x > 0.0 ? 0.0 : PI)) * (0.8 - v.y) * 0.55;
		v.y += max(0.0, cos(ph + (v.x > 0.0 ? 0.0 : PI))) * 0.12 * (0.8 - v.y);
	}
	if (gait == 2 && v.y < 0.85 && abs(v.z) < 0.95) {           // 말 다리: 대각선 짝
		float s = (v.x > 0.0) == (v.z > 0.0) ? 0.0 : PI;
		v.z += sin(ph + s) * (0.85 - v.y) * 0.5;
	}
	return v;
}
void vertex() {
	vc = COLOR.rgb;
	VERTEX = gait_move(VERTEX) + NORMAL * grow;
	if (gait == 1) VERTEX.y += abs(sin(ph)) * 0.06;
	if (gait == 2) VERTEX.y += abs(sin(ph)) * 0.08;
	if (gait == 3) VERTEX.y += abs(sin(ph)) * 0.03;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 c = use_tex ? texture(tex, UV).rgb : (use_flat ? flat_col.rgb : vc);
	if (hair && c.r > 0.6 && c.g > 0.5 && c.b < c.r * 0.65) c = vec3(0.2, 0.16, 0.14);       // 노란 두건 → 검은 머리
	c *= wood;
	float l = dot(normalize(wn), normalize(vec3(-0.5, 0.9, 0.55)));
	float sh = l > 0.45 ? 1.0 : (l > -0.05 ? 0.82 : 0.6);
	if (c.r > 0.8 && c.g < 0.2 && c.b > 0.8) c = vec3(1.0, 0.0, 1.0);
	ALBEDO = line ? vec3(0.09, 0.07, 0.06) : c * sh;
}
"""

var _vp: SubViewport
var _cam: Camera3D


func _init() -> void:
	_run.call_deferred()


func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)


func _run() -> void:
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.trim_prefix("--only=").split(","))
	_vp = SubViewport.new()
	_vp.size = Vector2i(CELL, CELL) * 2          # 두 배로 찍어 줄인다
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var body := Shader.new()
	body.code = BODY
	var line := Shader.new()
	line.code = BODY.replace("cull_back", "cull_front")
	for id in KINDS:
		if not only.is_empty() and not id in only:
			continue
		await _bake(id, KINDS[id], body, line)
	quit()


func _bake(id: String, k: Array, body: Shader, line: Shader) -> void:
	var holder := Node3D.new()
	_vp.add_child(holder)
	var model := (load(k[0]) as PackedScene).instantiate() as Node3D
	holder.add_child(model)
	var mode := String(k[1])
	if mode == "ship":                                    # 배는 x 축이 앞 → +Z 로
		model.rotation.y = -PI / 2.0
	var ms := []
	_meshes(model, ms)
	var mats: Array[ShaderMaterial] = []
	var gait: int = {"foot": 1, "horse": 2, "cart": 3}.get(mode, 0)
	for m: MeshInstance3D in ms:
		for s in m.mesh.get_surface_count():
			var src := m.get_active_material(s) as BaseMaterial3D
			var mat := ShaderMaterial.new()
			mat.shader = body
			mat.set_shader_parameter("hair", id == "civilian")
			if mode == "ship" and String(m.name).begins_with("sail") or String(m.name) == "flag":      # 돛과 배의 깃발은 세력 색
				mat.set_shader_parameter("use_flat", true)
				mat.set_shader_parameter("flat_col", Color(1, 0, 1))
			elif src and src.albedo_texture:
				if mode == "ship":                         # 옅은 배 그림을 나무색으로 진하게
					mat.set_shader_parameter("wood", Vector3(0.82, 0.6, 0.42) if String(m.name) in ["hull", "cabin", "deckhouse"] or String(m.name).begins_with("oar") else Vector3(0.75, 0.72, 0.7))
				mat.set_shader_parameter("use_tex", true)
				mat.set_shader_parameter("tex", src.albedo_texture)
			elif m.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR == 0:
				mat.set_shader_parameter("use_flat", true)
				var fc: Color = src.albedo_color if src else Color.GRAY
				var to := String(REMAP.get(src.resource_name, "")) if src else ""
				if to != "":
					fc = Color(1, 0, 1) if to == "cloth" else Color(to)
				mat.set_shader_parameter("flat_col", fc)
			var ol := ShaderMaterial.new()
			ol.shader = line
			ol.set_shader_parameter("line", true)
			ol.set_shader_parameter("grow", float(k[2]) * (0.0085 if mode != "ship" else 0.0065))
			mat.next_pass = ol
			for q in [mat, ol]:
				q.set_shader_parameter("gait", gait)
				mats.append(q)
			m.set_surface_override_material(s, mat)
	var ap: AnimationPlayer = null
	var l := model.find_children("*", "AnimationPlayer", true, false)
	if mode == "hero" and not l.is_empty():
		ap = l[0]
		ap.play("walk")
		ap.pause()
	var span := float(k[2])
	_cam.size = span
	var dir := Vector3(0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH)))
	var target := Vector3(0, span * 0.5 / cos(deg_to_rad(PITCH)) - span * (0.16 if mode != "ship" else 0.3), 0)       # 발이 칸 아래쪽 16% 에 온다
	_cam.look_at_from_position(target + dir * 20.0, target, Vector3.UP)
	var sheet := Image.create(CELL * FRAMES, CELL * DIRS, false, Image.FORMAT_RGBA8)
	for d in DIRS:
		holder.rotation.y = d * PI / 4.0                   # 0 남(화면 앞) · 1 남동 · 2 동 · 3 북동 · 4 북
		for f in FRAMES:
			var ph := TAU * f / FRAMES
			for q in mats:
				q.set_shader_parameter("ph", ph)
			if ap:
				ap.seek(ap.get_animation("walk").length * f / FRAMES, true)
			if mode == "ship":
				model.rotation.z = sin(ph) * 0.035
				model.position.y = sin(ph + 0.8) * 0.02
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := _vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i(f * CELL, d * CELL))
	sheet.save_png(OUT + id + ".png")
	print("baked ", id)
	holder.queue_free()
	await process_frame
