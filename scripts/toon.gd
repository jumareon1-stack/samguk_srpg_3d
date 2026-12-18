class_name Toon
extends RefCounted

const HULL := preload("res://shaders/outline_hull.gdshader")
## Turns imported glTF materials into a toon look: stepped diffuse, toon specular and an
## inverted-hull outline pass (front faces culled, grown along normals).
## 같은 원본 재질은 만든 재질 하나를 함께 쓴다 — 엔진이 같은 물체끼리 묶어 그리므로, 하나만 바꾸려면
## 재질을 고치지 말고 그 물체의 surface override 를 갈아 끼운다 (bare() 참고).

static var _outlines := {}       # [굵기, 색] -> 외곽선 재질
static var _toons := {}          # [원본, 외곽선] -> 툰 재질
static var _bare := {}           # 툰 재질 -> 외곽선 없는 짝


static func outline_material(width := 0.012, color := Color(0.06, 0.05, 0.05)) -> Material:
	var key := [width, color]
	if _outlines.has(key):
		return _outlines[key]
	var m := ShaderMaterial.new()
	_outlines[key] = m
	m.shader = HULL
	m.set_shader_parameter("grow", width)
	m.set_shader_parameter("ink", color)
	return m


static func apply(root: Node, outline: Material) -> void:
	for n in _meshes(root):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if not (src is BaseMaterial3D):
				continue
			mi.set_surface_override_material(s, _toon(src, outline))


static func _toon(src: BaseMaterial3D, outline: Material) -> BaseMaterial3D:
	var key := [src, outline]
	# 코드로 그때그때 만든 재질(깃발 등)은 담아 두지 않는다: 전투마다 쌓이기만 한다
	var keep := src.resource_path != "" or src == MeshMerge.flat
	if not _toons.has(key):
		var m := src.duplicate() as BaseMaterial3D
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_TOON
		m.roughness = 0.85
		# fire / emissive props keep their glow and get no outline
		if not m.emission_enabled and outline:
			m.next_pass = outline
		if not keep:
			return m
		_toons[key] = m
	return _toons[key]


## The same material without its outline pass (a see-through building, scripts/battle_xray.gd).
static func bare(m: Material) -> Material:
	if not _bare.has(m):
		var b := m.duplicate() as Material
		b.next_pass = null
		_bare[m] = b
	return _bare[m]


static func _meshes(n: Node, out: Array = []) -> Array:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)
	return out
