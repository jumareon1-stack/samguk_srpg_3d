class_name StoryStyle
extends RefCounted
## 스토리 뷰어(ComicBookViewer · WebtoonViewer · StoryScene) 공통 도트 화풍 및 페이지 탐색 도구.
##   - 원본 PNG 를 건드리지 않고 수묵-도트 셰이더(shaders/story_pixel.gdshader)로 실시간 변환한다.
##   - list_pages() 는 이미지를 메모리에 올리지 않고 폴더 목록만 읽어 존재 여부를 빠르게 확인한다.

const SHADER_PATH := "res://shaders/story_pixel.gdshader"

enum Mode { ORIGINAL = 0, HD_DOT = 1, CLASSIC_DOT = 2 }

static var mode: int = Mode.ORIGINAL
static var pixel_mode: bool:
	get:
		return mode != Mode.ORIGINAL
	set(v):
		mode = Mode.HD_DOT if v else Mode.ORIGINAL
static var _shader: Shader = null


static func cycle_mode() -> int:
	if mode == Mode.HD_DOT:
		mode = Mode.CLASSIC_DOT
	elif mode == Mode.CLASSIC_DOT:
		mode = Mode.ORIGINAL
	else:
		mode = Mode.HD_DOT
	return mode


static func dot_px_for_mode() -> float:
	if mode == Mode.CLASSIC_DOT:
		return 3.0
	if mode == Mode.HD_DOT:
		return 2.0
	return 1.0


static func make_material(protect_text := true, top_protect := 0.0) -> ShaderMaterial:
	if _shader == null and ResourceLoader.exists(SHADER_PATH):
		_shader = load(SHADER_PATH) as Shader
	var mat := ShaderMaterial.new()
	if _shader != null:
		mat.shader = _shader
	mat.set_shader_parameter("enabled", 1.0 if mode != Mode.ORIGINAL else 0.0)
	mat.set_shader_parameter("protect_text", 1.0 if protect_text else 0.0)
	mat.set_shader_parameter("top_protect", top_protect)
	mat.set_shader_parameter("dot_px", dot_px_for_mode())
	return mat


static func apply(rect: TextureRect, protect_text := true, top_protect := 0.0) -> ShaderMaterial:
	var mat := make_material(protect_text, top_protect)
	rect.material = mat
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if protect_text else CanvasItem.TEXTURE_FILTER_LINEAR
	rect.resized.connect(func(): sync_size(rect))
	sync_size(rect)
	return mat


static func sync_size(rect: TextureRect) -> void:
	if not is_instance_valid(rect):
		return
	var mat := rect.material as ShaderMaterial
	if mat != null and rect.size.x > 1.0 and rect.size.y > 1.0:
		mat.set_shader_parameter("display_size", rect.size)


static func sync_material(mat: ShaderMaterial, allow_dot := true) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("enabled", 1.0 if (allow_dot and mode != Mode.ORIGINAL) else 0.0)
	mat.set_shader_parameter("dot_px", dot_px_for_mode())


static func set_enabled(mat: ShaderMaterial, on: bool) -> void:
	if mat != null:
		mat.set_shader_parameter("enabled", 1.0 if on else 0.0)


static func is_text_only_page(file_name: String) -> bool:
	return file_name.to_lower() == "end.png"


static func make_toggle_button(host: Node, on_toggle: Callable) -> Button:
	var b := Button.new()
	b.name = "StyleToggle"
	b.theme = InkUI.theme()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", InkUI.box(Color(0.93, 0.89, 0.8, 0.88), InkUI.INK_SOFT, 2, 4, 7))
	b.set_anchors_preset(Control.PRESET_TOP_LEFT)
	b.offset_left = 20
	b.offset_top = 20
	update_toggle_button(b)
	b.pressed.connect(on_toggle)
	host.add_child(b)
	return b


static func update_toggle_button(b: Button) -> void:
	if not is_instance_valid(b):
		return
	if mode == Mode.HD_DOT:
		b.text = "화풍: 선명 도트 (P)"
	elif mode == Mode.CLASSIC_DOT:
		b.text = "화풍: 클래식 도트 (P)"
	else:
		b.text = "화풍: 원본 (P)"


static func over(b: Button, e: InputEvent) -> bool:
	return is_instance_valid(b) and b.visible and e is InputEventMouse and b.get_global_rect().has_point((e as InputEventMouse).position)


static func _file_present(dir: DirAccess, file_name: String, dir_path: String) -> bool:
	if dir.file_exists(file_name) or dir.file_exists(file_name + ".import"):
		return true
	var p := dir_path.path_join(file_name)
	return ResourceLoader.exists(p) or FileAccess.file_exists(p)


## 텍스처를 메모리에 로드하지 않고 폴더의 page_*.png, cover.png, end.png 목록만 돌려준다.
static func list_pages(folder: String, prefer_book := true) -> Dictionary:
	var candidates: Array[String] = []
	if prefer_book:
		candidates.append(folder.path_join("book"))
		candidates.append(folder)
	else:
		candidates.append(folder)
		candidates.append(folder.path_join("book"))
	for dir_path in candidates:
		var d := DirAccess.open(dir_path)
		if d == null:
			continue
		var names: Array[String] = []
		for f in d.get_files():
			var n := f.trim_suffix(".import")
			if n.begins_with("page_") and n.ends_with(".png") and not n in names:
				names.append(n)
		if names.is_empty():
			continue
		names.sort()
		return {
			"dir": dir_path,
			"names": names,
			"has_cover": _file_present(d, "cover.png", dir_path),
			"has_end": _file_present(d, "end.png", dir_path),
		}
	return {"dir": "", "names": [] as Array[String], "has_cover": false, "has_end": false}


static func has_pages(folder: String) -> bool:
	return not (list_pages(folder, true)["names"] as Array).is_empty()


static func load_tex(path: String) -> Texture2D:
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	if t == null and FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img:
			t = ImageTexture.create_from_image(img)
	return t
