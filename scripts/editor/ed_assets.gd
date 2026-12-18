class_name EdAssets
extends RefCounted
## 편집기가 넣는 그림·만화·소리·모형: 목록 읽기와 파일 쓰기 (화면은 asset_editor.gd). 파일은 ModStore 를 거쳐
## 열린 모드(빌드)나 프로젝트(소스)에 들어간다. 만화 쪽은 게임이 찾는 이름(page_01.png …)으로 바꿔 쓴다.

const STORY := "res://assets/story/"
const PORTRAITS := "res://assets/portraits/"
const MUSIC := "res://assets/audio/music/"
const SFX := "res://assets/audio/sfx/"
const KINDS := "res://data/structure_kinds.json"
const FACE := 128
const PORTRAIT := Vector2i(520, 760)
const PAGE_MAX := 2400                     # 이보다 긴 쪽은 줄인다
const PAPER := Color(0.925, 0.878, 0.784)


## 폴더의 파일 이름 (빌드에서는 .import·.remap 만 보인다).
static func names(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		var n := f.trim_suffix(".import").trim_suffix(".remap")
		if not n in out:
			out.append(n)
	out.sort()
	return out


static func page_dir(folder: String) -> String:
	var b := folder.path_join("book")
	return b if not _pages_in(b).is_empty() or _pages_in(folder).is_empty() else folder


static func _pages_in(dir: String) -> Array[String]:
	return names(dir).filter(func(n): return n.begins_with("page_") and n.ends_with(".png"))


## 만화의 쪽 파일 경로들 (순서대로).
static func pages(folder: String) -> Array[String]:
	var d := page_dir(folder)
	var out: Array[String] = []
	for n in _pages_in(d):
		out.append(d.path_join(n))
	return out


## 만화가 든 폴더들 (res://assets/story/ 아래 어디든).
static func comics(dir := "res://assets/story") -> Array[String]:
	var out: Array[String] = []
	for d in DirAccess.get_directories_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		var p := dir.path_join(d)
		if d == "book":
			continue
		if not pages(p).is_empty():
			out.append(p)
		out.append_array(comics(p))
	out.sort()
	return out


## 이야기 삽화로 쓸 수 있는 그림 (만화 쪽은 빼고).
static func scenes(dir := "res://assets/story") -> Array[String]:
	var out: Array[String] = []
	for n in names(dir):
		if n.get_extension().to_lower() in ModStore.IMAGES and not n.begins_with("page_"):
			out.append(dir.path_join(n))
	for d in DirAccess.get_directories_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		if d != "book":
			out.append_array(scenes(dir.path_join(d)))
	return out


## 게임이 이 자리에 쓰는 그림 (없으면 null).
static func texture(path: String) -> Texture2D:
	return ComicBookViewer._tex(path) if path != "" else null


static func image_of(path: String) -> Image:
	var t := texture(path)
	var img := t.get_image() if t else null
	if img and img.is_compressed():
		img.decompress()
	return img


## PC 의 그림 파일 읽기. null = 못 읽음.
static func read_image(file: String) -> Image:
	return ModStore.image_from(FileAccess.get_file_as_bytes(file))


static func save_png(path: String, img: Image) -> String:
	return ModStore.write_bytes(path, img.save_png_to_buffer())


## 영문 소문자·숫자·밑줄 이름만 ("" = 된다).
static func check_name(n: String) -> String:
	if n == "" or n.length() > 40 or RegEx.create_from_string("^[a-z0-9_]+$").search(n) == null:
		return "이름은 영문 소문자·숫자·밑줄(_) 1~40자입니다"
	return ""


# ------------------------------------------------------------------ 만화

static func page_path(folder: String, i: int) -> String:
	return page_dir(folder).path_join("page_%02d.png" % (i + 1))


static func _fit(img: Image) -> Image:
	if img.get_height() > PAGE_MAX:
		img.resize(maxi(1, roundi(img.get_width() * PAGE_MAX / float(img.get_height()))), PAGE_MAX, Image.INTERPOLATE_LANCZOS)
	return img


## 새 만화 또는 있는 만화 뒤에 쪽을 더한다. {"error", "count"}
static func add_pages(folder: String, files: PackedStringArray) -> Dictionary:
	var dir := page_dir(folder) if not pages(folder).is_empty() else folder.path_join("book")
	var n := pages(folder).size()
	var done: Array[String] = []
	var err := ""
	for f in files:
		var img := read_image(f)
		if img == null:
			err = "그림을 읽지 못했습니다: " + f.get_file()
			break
		var p := dir.path_join("page_%02d.png" % (n + done.size() + 1))
		err = save_png(p, _fit(img))
		if err != "":
			break
		done.append(p)
	ModStore.saved(done)
	return {"error": err, "count": done.size()}


static func replace_page(path: String, file: String) -> String:
	var img := read_image(file)
	if img == null:
		return "그림을 읽지 못했습니다: " + file.get_file()
	var e := save_png(path, _fit(img))
	if e == "":
		ModStore.saved([path])
	return e


static func swap_pages(a: String, b: String) -> String:
	var ia := image_of(a)
	var ib := image_of(b)
	if ia == null or ib == null:
		return "쪽 그림을 읽지 못했습니다"
	var e := save_png(a, ib)
	if e == "":
		e = save_png(b, ia)
	ModStore.saved([a, b])
	return e


## 쪽 하나를 빼고 뒤를 당긴다. 게임에 원래 있던 쪽은 모드로 없앨 수 없다 (복제해서 고친다).
static func delete_page(folder: String, i: int) -> String:
	var ps := pages(folder)
	if has_base(ps):
		return "게임에 원래 있던 만화라 쪽을 뺄 수 없습니다. '복제'로 새 만화를 만들어 고치세요"
	var b: Array = ps.map(func(p): return FileAccess.get_file_as_bytes(ModStore.write_path(p)))
	for k in range(i, ps.size() - 1):
		var e := ModStore.write_bytes(ps[k], b[k + 1])
		if e != "":
			return e
	ModStore.saved(ps.slice(i, ps.size() - 1))
	ModStore.remove([ps[ps.size() - 1]])
	return ""


static func has_base(paths: Array) -> bool:
	return ModStore.editing != "" and paths.any(func(p): return not FileAccess.file_exists(ModStore.write_path(p)) or ModStore.over_base.has(String(p).trim_prefix("res://")))


static func copy_comic(from: String, to: String) -> String:
	var done: Array[String] = []
	var i := 0
	for p in pages(from):
		var img := image_of(p)
		if img == null:
			return "쪽 그림을 읽지 못했습니다: " + p
		i += 1
		var q := to.path_join("book/page_%02d.png" % i)
		var e := save_png(q, img)
		if e != "":
			return e
		done.append(q)
	ModStore.saved(done)
	return ""


# ------------------------------------------------------------------ 초상

## 초상(520×760)과 머리 위 동그란 얼굴(128×128). face = 얼굴 가운데와 지름 (원본 폭에 대한 비율).
static func save_portrait(id: String, src: Image, face: Vector3) -> String:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var k := maxf(PORTRAIT.x / float(img.get_width()), PORTRAIT.y / float(img.get_height()))
	img.resize(maxi(PORTRAIT.x, roundi(img.get_width() * k)), maxi(PORTRAIT.y, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	var bust := img.get_region(Rect2i((img.get_width() - PORTRAIT.x) / 2, 0, PORTRAIT.x, PORTRAIT.y))
	var a := PORTRAITS + id + ".png"
	var b := PORTRAITS + "face/" + id + ".png"
	var e := save_png(a, bust)
	if e == "":
		e = save_png(b, face_icon(src, face))
	ModStore.saved([a, b])
	Portraits._cache.erase(id)
	Portraits._face_cache.erase(id)
	return e


static func face_icon(src: Image, f: Vector3) -> Image:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var w := float(img.get_width())
	var side := maxi(8, roundi(f.z * w))
	var crop := Image.create(side, side, false, Image.FORMAT_RGBA8)
	crop.fill(PAPER)
	crop.blend_rect(img, Rect2i(roundi(f.x * w - side / 2.0), roundi(f.y * img.get_height() - side / 2.0), side, side), Vector2i.ZERO)
	crop.resize(FACE, FACE, Image.INTERPOLATE_LANCZOS)
	for y in FACE:
		for x in FACE:
			var r := Vector2((x + 0.5) / FACE - 0.5, (y + 0.5) / FACE - 0.5).length()
			var c := crop.get_pixel(x, y)
			c.a = clampf((0.5 - r) / 0.03, 0.0, 1.0)
			crop.set_pixel(x, y, c)
	return crop


# ------------------------------------------------------------------ 소리·모형

static func sounds(dir: String) -> Array[String]:
	var out: Array[String] = []
	for n in names(dir):
		if n.ends_with(".wav"):
			out.append(n.get_basename())
	return out


static func save_sound(path: String, file: String) -> String:
	var b := FileAccess.get_file_as_bytes(file)
	if ModStore.sound_from(b) == null:
		return "소리를 읽지 못했습니다 (wav·ogg·mp3): " + file.get_file()
	var e := ModStore.write_bytes(path, b)
	if e == "":
		ModStore.saved([path])
	return e


## 맵에 놓는 물건으로 등록한다 (data/structure_kinds.json 에 종류 id 를 더한다).
static func save_structure(id: String, file: String, kind: Dictionary) -> String:
	var b := FileAccess.get_file_as_bytes(file)
	var node := ModStore.scene_from(b)
	if node == null:
		return "모형을 읽지 못했습니다 (.glb): " + file.get_file()
	node.free()
	var all: Variant = EdJson.read(KINDS)
	if not all is Dictionary:
		return "structure_kinds.json 을 읽지 못했습니다"
	if all.has(id) and not String(all[id].get("glb", "")).begins_with("added/"):
		return "게임에 이미 있는 종류 이름입니다: " + id
	var p := "res://assets/structures/added/%s.glb" % id
	var e := ModStore.write_bytes(p, b)
	if e != "":
		return e
	ModStore.saved([p])
	var k := kind.duplicate()
	k["glb"] = "added/%s.glb" % id
	all[id] = k
	e = EdJson.write(KINDS, all)
	MapModel.load_catalogs(true)
	return e


static func save_hero(id: String, file: String) -> String:
	var b := FileAccess.get_file_as_bytes(file)
	var node := ModStore.scene_from(b)
	if node == null:
		return "모형을 읽지 못했습니다 (.glb): " + file.get_file()
	node.free()
	var p := "res://assets/units/heroes/%s.glb" % id
	if ResourceLoader.exists(p) and not FileAccess.file_exists(ModStore.write_path(p)):
		return "게임에 이미 있는 모형 이름입니다: " + id
	var e := ModStore.write_bytes(p, b)
	if e == "":
		ModStore.saved([p])
	return e
