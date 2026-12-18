class_name HeroInk
extends RefCounted
## 시험: 장수 모형을 수묵 재질로 (--hero_style=ink). 정점색·원본 색을 먹 농담 3단 + 옅은 담채로,
## 외곽선은 굵기가 들쭉날쭉한 붓 선으로 바꾼다 (shaders/hero_ink*.gdshader). 기본 모습은 그대로.

const SH := preload("res://shaders/hero_ink.gdshader")
const LINE := preload("res://shaders/hero_ink_outline.gdshader")
static var enabled := false
static var style := ""
static var _mats := {}
static var _line: ShaderMaterial


static func apply(root: Node) -> void:
	if _line == null:
		_line = ShaderMaterial.new()
		_line.shader = LINE
	for n in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as BaseMaterial3D
			if src == null or src.emission_enabled:
				continue
			mi.set_surface_override_material(s, _ink(src))


static func _ink(src: BaseMaterial3D) -> ShaderMaterial:
	if _mats.has(src):
		return _mats[src]
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("albedo", src.albedo_color)
	if src.albedo_texture:
		m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("use_vertex", src.vertex_color_use_as_albedo)
	m.next_pass = _line
	_mats[src] = m
	return m
