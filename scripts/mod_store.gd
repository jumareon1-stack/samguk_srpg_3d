class_name ModStore
extends RefCounted
## 모드: 실행 파일 옆 mods/<폴더>/ 나 mods/<이름>.zip 의 파일이 게임의 res:// 파일을 덮는다.
##   mods/내모드/mod.json                  {"name", "author", "version", "description"} (없어도 된다)
##   mods/내모드/data/campaign/liubei.json   게임과 같은 자리·같은 이름이면 바꾸고, 새 이름이면 더한다
##   mods/내모드/assets/story/…/page_01.png
## 켜진 모드의 파일을 검사해 user://mods_cache/ 에 묶음(zip) 하나로 만들고 load_resource_pack 으로 얹는다. 그래서 게임 코드는
## 늘 res:// 만 읽는다. 그림·소리·모형은 여기서 리소스(.res)로 바꾸고 <파일>.remap 으로 잇는다.
## JSON·그림·소리·모형만 받는다. 스크립트·장면(.gd .tscn .tres .res .pck)은 받지 않는다: 남이 만든 코드가 돌 수 있다.
## 소스에서 돌릴 때(from_source)는 쓰지 않는다: 프로젝트 파일을 바로 고친다.
## 편집기(타이틀의 「편집기」)는 모드 하나(editing)를 열어 그 폴더에 저장한다. 형식은 docs/모드.md.

const GAME := "samguk_srpg_3d"
const CFG := "user://mods.cfg"
const CACHE := "user://mods_cache/"
const IMAGES := ["png", "jpg", "jpeg", "webp"]
const SOUNDS := ["wav", "ogg", "mp3"]

static var active: Array[String] = []        # 얹은 모드 id (폴더·zip 이름), 뒤가 이긴다
static var problems: Array[String] = []      # 걸러 낸 파일과 까닭
static var editing := ""                     # 편집기가 고치는 모드 폴더 이름
static var root_dir := ""                    # 실행 파일이 있는 폴더 (시험에서 바꾼다)
static var active_files := {}                # 편집기: 열린 모드에 든 파일
static var over_base := {}                   # 편집기: 열린 모드가 덮은 게임 파일 {상대 경로: true}
static var _serial := 0


## 소스에서 (Godot 으로 프로젝트를 열어) 돌리는 중인가. 빌드에는 project.godot 이 없다.
static func from_source() -> bool:
	return FileAccess.file_exists("res://project.godot")


## 편집기로 켜는 중인가 (--edit, 또는 --mod=<모드>). 편집기는 켜 둔 모드 없이 원래 게임에서 시작해 고칠 모드 하나만 얹는다.
static func edit_start() -> bool:
	return Array(OS.get_cmdline_user_args()).any(func(a): return a == "--edit" or a.begins_with("--mod="))


## 이 게임의 실행 파일 (시험에서는 SAMGUK_ROOT 폴더의 것).
static func exe() -> String:
	return base().path_join(GAME + ".exe") if OS.has_environment("SAMGUK_ROOT") else OS.get_executable_path()


## 다시 켠다: 얹은 모드는 실행 중에 뺄 수 없다.
static func restart(args: Array) -> void:
	OS.create_process(exe(), (["--"] + args) if not args.is_empty() else [])
	(Engine.get_main_loop() as SceneTree).quit()


static func base() -> String:
	if root_dir == "":                                    # SAMGUK_ROOT: tests/manual/mods_e2e.gd 가 쓴다
		root_dir = OS.get_environment("SAMGUK_ROOT") if OS.has_environment("SAMGUK_ROOT") else OS.get_executable_path().get_base_dir()
	return root_dir


static func mods_dir() -> String:
	return base().path_join("mods")


## Autoload "Mods" 가 다른 무엇보다 먼저 부른다.
static func boot() -> void:
	if from_source():
		return
	_clean()
	if edit_start():
		return
	active = wanted()
	if not active.is_empty():
		apply(active)


# ------------------------------------------------------------------ 목록·켜고 끄기

## [{id, name, author, version, description, zip, on}] — 이름순. 폴더와 zip 이 같은 이름이면 폴더만.
static func list() -> Array:
	var out: Array = []
	var off: Array = _cfg().get_value("mods", "off", [])
	var seen := {}
	for d in DirAccess.get_directories_at(mods_dir()) if DirAccess.dir_exists_absolute(mods_dir()) else PackedStringArray():
		seen[d] = true
		out.append(_entry(d, false, off))
	for f in DirAccess.get_files_at(mods_dir()) if DirAccess.dir_exists_absolute(mods_dir()) else PackedStringArray():
		if f.get_extension().to_lower() == "zip" and not seen.has(f.get_basename()):
			out.append(_entry(f, true, off))
	out.sort_custom(func(a, b): return String(a["id"]).naturalnocasecmp_to(String(b["id"])) < 0)
	return out


static func _entry(id: String, zip: bool, off: Array) -> Dictionary:
	var info: Variant = null
	if zip:
		var z := ZIPReader.new()
		if z.open(mods_dir().path_join(id)) == OK:
			var top := _zip_top(z.get_files())
			if z.file_exists(top + "mod.json"):
				info = JSON.parse_string(z.read_file(top + "mod.json").get_string_from_utf8())
			z.close()
	else:
		info = read_info(mods_dir().path_join(id))
	var d: Dictionary = info if info is Dictionary else {}
	return {"id": id, "zip": zip, "on": not id in off, "name": String(d.get("name", id.get_basename() if zip else id)),
		"author": String(d.get("author", "")), "version": String(d.get("version", "")), "description": String(d.get("description", ""))}


static func read_info(dir: String) -> Dictionary:
	var p := dir.path_join("mod.json")
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
	return v if v is Dictionary else {}


## 이번 실행에 얹을 모드: --mods=a,b (빈 값이면 없음)이 먼저, 아니면 꺼 두지 않은 것 모두.
static func wanted() -> Array[String]:
	var out: Array[String] = []
	var ids := list().map(func(m): return String(m["id"]))
	for a in OS.get_cmdline_user_args():
		if a == "--mods" or a.begins_with("--mods="):
			for x in a.get_slice("=", 1).split(",", false) if "=" in a else PackedStringArray():
				if x in ids:
					out.append(x)
			return out
	for m in list():
		if m["on"]:
			out.append(String(m["id"]))
	return out


static func set_on(id: String, on: bool) -> void:
	var cfg := _cfg()
	var off: Array = cfg.get_value("mods", "off", [])
	off.erase(id)
	if not on:
		off.append(id)
	cfg.set_value("mods", "off", off)
	cfg.save(CFG)


static func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(CFG)
	return c


## 모드를 켠 진행은 따로 저장한다 (원래 진행이 망가지지 않게).
static func save_dir() -> String:
	if active.is_empty():
		return "user://saves/"
	var n := "+".join(active.map(func(x): return String(x).trim_suffix(".zip"))).validate_filename()
	return "user://saves/mod_%s/" % (n if n.length() <= 60 else n.left(40) + "_" + n.md5_text().left(8))


# ------------------------------------------------------------------ 모으기·검사

## 모드 안 상대 경로 "" = 받는다, 아니면 안 받는 까닭.
static func check_path(rel: String) -> String:
	var ext := rel.get_extension().to_lower()
	if rel.begins_with("/") or ":" in rel or "\\" in rel or ".." in rel.split("/") or "." in rel.split("/"):
		return "쓸 수 없는 경로"
	if rel.begins_with("data/"):
		return "" if ext == "json" else "data 에는 .json 만 둘 수 있습니다"
	if rel.begins_with("assets/"):
		return "" if ext in IMAGES or ext in SOUNDS or ext in ["glb", "json"] else "그림·소리·모형(.glb)이 아닙니다"
	return "data/ 나 assets/ 밖의 파일"


## JSON 이 게임 밖의 파일을 가리키는지 (모드는 res:// 안만 쓴다).
static func outside_ref(v: Variant) -> String:
	if v is String or v is StringName:
		var s := String(v).strip_edges()
		var low := s.to_lower()
		if low.begins_with("user://") or low.begins_with("uid://") or low.begins_with("file:") or low.begins_with("//") or low.begins_with("\\\\") \
				or (low.length() > 2 and low[1] == ":" and low[2] in ["/", "\\"]) or "../" in low or "..\\" in low:
			return s
		return ""
	if v is Dictionary:
		for k in v:
			var r := outside_ref(k)
			if r == "":
				r = outside_ref(v[k])
			if r != "":
				return r
	elif v is Array:
		for x in v:
			var r := outside_ref(x)
			if r != "":
				return r
	return ""


## 모드 하나의 파일 {상대 경로: 바이트를 주는 Callable}. 걸러 낸 것은 problems 에 적는다.
static func collect(id: String) -> Dictionary:
	var out := {}
	var p := mods_dir().path_join(id)
	if id.get_extension().to_lower() == "zip":
		var z := ZIPReader.new()
		if z.open(p) != OK:
			problems.append("%s: zip 을 열 수 없습니다" % id)
			return out
		var files := z.get_files()
		var top := _zip_top(files)
		for f in files:
			if f.ends_with("/") or not f.begins_with(top):
				continue
			_take(out, id, f.substr(top.length()), func(): return z.read_file(f))
		return out
	for rel in _walk(p):
		_take(out, id, rel, func(): return FileAccess.get_file_as_bytes(p.path_join(rel)))
	return out


static func _take(out: Dictionary, id: String, rel: String, read: Callable) -> void:
	if rel == "mod.json" or rel.get_extension().to_lower() in ["bak", "tmp", "md", "txt"]:
		return
	var why := check_path(rel)
	if why != "":
		problems.append("%s: %s — %s" % [id, rel, why])
	else:
		out[rel] = read


static func _walk(dir: String, at := "") -> Array[String]:
	var out: Array[String] = []
	var here := dir if at == "" else dir.path_join(at)
	for f in DirAccess.get_files_at(here):
		out.append(f if at == "" else at.path_join(f))
	for d in DirAccess.get_directories_at(here):
		out.append_array(_walk(dir, d if at == "" else at.path_join(d)))
	return out


## zip 을 폴더째 묶었으면 그 폴더 이름("내모드/"), 아니면 "".
static func _zip_top(files: PackedStringArray) -> String:
	for f in files:
		if f.get_file() == "mod.json" and f.count("/") <= 1:
			return f.substr(0, f.length() - 8)
	var top := ""
	for f in files:
		var a := f.get_slice("/", 0) + "/"
		if not "/" in f or (top != "" and top != a):
			return ""
		top = a
	return "" if top in ["data/", "assets/"] else top


# ------------------------------------------------------------------ 얹기

## 모드들을 묶음 하나로 만들어 얹는다. 빠진 파일은 problems 에. 얹은 파일 수를 돌려준다.
static func apply(ids: Array) -> int:
	problems.clear()
	var files := {}
	for id in ids:
		var f := collect(String(id))
		for rel in f:                                      # 뒤의 모드가 이긴다. 같은 JSON 은 바뀐 항목만 합친다
			files[rel] = _merged(rel, files[rel], f[rel]) if files.has(rel) and String(rel).get_extension().to_lower() == "json" else f[rel]
	active_files = files.duplicate()
	return _apply_files(files)


static func _merged(rel: String, first: Callable, second: Callable) -> Callable:
	var j := JSON.new()
	if j.parse((second.call() as PackedByteArray).get_string_from_utf8()) != OK:
		return first if JSON.parse_string((first.call() as PackedByteArray).get_string_from_utf8()) != null else second
	var mod: Variant = j.data
	if j.parse((first.call() as PackedByteArray).get_string_from_utf8()) != OK:
		return second
	var p := "res://" + rel
	var base_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
	var b := JSON.stringify(ModMerge.merge(base_v, j.data, mod), " ", false).to_utf8_buffer()
	return func(): return b


static func _apply_files(files: Dictionary) -> int:
	if files.is_empty():
		return 0
	DirAccess.make_dir_recursive_absolute(CACHE + "res")
	_serial += 1
	var zip := CACHE + "overlay_%d_%d.zip" % [OS.get_process_id(), _serial]
	var n := build(files, zip)
	if n > 0 and not ProjectSettings.load_resource_pack(zip, true):
		problems.append("모드 묶음을 얹지 못했습니다")
		return 0
	for m in problems:
		push_warning("모드: " + m)
	return n


static func build(files: Dictionary, zip: String) -> int:
	var z := ZIPPacker.new()
	if z.open(zip) != OK:
		problems.append("모드 묶음을 쓰지 못했습니다: " + zip)
		return 0
	var n := 0
	var put := {}
	for rel in files:
		var b: PackedByteArray = (files[rel] as Callable).call()
		if String(rel).get_extension().to_lower() == "json":
			var j := JSON.new()
			if j.parse(b.get_string_from_utf8()) != OK:
				problems.append("%s — %d째 줄: %s" % [rel, j.get_error_line() + 1, j.get_error_message()])
				continue
			var bad := outside_ref(j.data)
			if bad != "":
				problems.append("%s — 게임 밖의 파일을 가리킵니다: %s" % [rel, bad.left(80)])
				continue
			_add(z, rel, b)
		else:
			var res := _convert(String(rel), b)
			if res == "":
				problems.append("%s — 읽을 수 없는 파일입니다" % rel)
				continue
			if not put.has(res):
				put[res] = true
				_add(z, "mods_res/" + res, FileAccess.get_file_as_bytes(CACHE + "res/" + res))
			_add(z, rel, PackedByteArray([0]))            # 폴더 목록에 이름이 보이게 (내용은 .remap 이 가리킨다)
			_add(z, rel + ".remap", ("[remap]\n\npath=\"res://mods_res/%s\"\n" % res).to_utf8_buffer())
		n += 1
	z.close()
	return n


static func _add(z: ZIPPacker, rel: String, b: PackedByteArray) -> void:
	z.start_file(rel)
	z.write_file(b)
	z.close_file()


## 그림·소리·모형을 게임이 읽는 .res 로 (내용이 같으면 다시 만들지 않는다). 파일 이름 또는 "".
static func _convert(rel: String, b: PackedByteArray) -> String:
	var ext := rel.get_extension().to_lower()
	var mip := ext in IMAGES and (rel.begins_with("assets/structures/") or rel.begins_with("assets/units/") or rel.begins_with("assets/field/"))
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(b)
	var f := "%s_%s%s.res" % [h.finish().hex_encode().left(40), ext, "_m" if mip else ""]
	if FileAccess.file_exists(CACHE + "res/" + f):
		return f
	var r := _to_resource(ext, b, mip)
	if r == null:
		return ""
	var tmp := CACHE + "res/%d_%s" % [OS.get_process_id(), f]
	if ResourceSaver.save(r, tmp, ResourceSaver.FLAG_COMPRESS) != OK:
		return ""
	DirAccess.rename_absolute(tmp, CACHE + "res/" + f)
	return f


static func _to_resource(ext: String, b: PackedByteArray, mip: bool) -> Resource:
	if ext in IMAGES:
		var img := image_from(b)
		if img == null:
			return null
		if mip:
			img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	if ext in SOUNDS:
		return sound_from(b)
	var node := scene_from(b)
	if node == null:
		return null
	var ps := PackedScene.new()
	var ok := ps.pack(node) == OK
	node.free()
	return ps if ok else null


## 게임은 music/<곡>.wav 로만 찾으므로 이름은 wav 여도 내용은 ogg·mp3 일 수 있다.
static func sound_from(b: PackedByteArray) -> AudioStream:
	var head := b.slice(0, 4).get_string_from_ascii() if b.size() > 44 else ""
	if head == "RIFF":
		return AudioStreamWAV.load_from_buffer(b)
	if head == "OggS":
		return AudioStreamOggVorbis.load_from_buffer(b)
	if head.begins_with("ID3") or (b.size() > 44 and b[0] == 0xFF and (b[1] & 0xE0) == 0xE0):
		var m := AudioStreamMP3.new()
		m.data = b
		return m if m.get_length() > 0.0 else null
	return null


## 내용으로 형식을 알아본다 (이름만 png 인 jpg 도 읽는다).
static func image_from(b: PackedByteArray) -> Image:
	var img := Image.new()
	var e := ERR_FILE_UNRECOGNIZED
	if b.size() > 12:
		if b[0] == 0x89 and b[1] == 0x50:
			e = img.load_png_from_buffer(b)
		elif b[0] == 0xFF and b[1] == 0xD8:
			e = img.load_jpg_from_buffer(b)
		elif b.slice(8, 12).get_string_from_ascii() == "WEBP":
			e = img.load_webp_from_buffer(b)
	return img if e == OK and not img.is_empty() else null


static func scene_from(b: PackedByteArray) -> Node:
	if b.slice(0, 4).get_string_from_ascii() != "glTF":
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_buffer(b, "", st) != OK:
		return null
	return doc.generate_scene(st)


static func _clean() -> void:
	for f in DirAccess.get_files_at(CACHE) if DirAccess.dir_exists_absolute(CACHE) else PackedStringArray():
		if f.begins_with("overlay_"):
			DirAccess.remove_absolute(CACHE + f)             # 다른 창이 쓰는 것은 지워지지 않는다


# ------------------------------------------------------------------ 편집기

## 새 모드 폴더. "" = 됐다, 아니면 까닭.
static func create(id: String, info: Dictionary) -> String:
	var e := check_id(id)
	if e != "":
		return e
	var d := mods_dir().path_join(id)
	if DirAccess.dir_exists_absolute(d):
		return "같은 이름의 모드가 있습니다"
	if DirAccess.make_dir_recursive_absolute(d) != OK:
		return "폴더를 만들지 못했습니다: " + d
	return write_info(d, info)


static func check_id(id: String) -> String:
	if id.strip_edges() != id or id == "" or id.length() > 40:
		return "모드 이름은 1~40자입니다"
	if not id.is_valid_filename() or "," in id or id.begins_with(".") or id.ends_with(".") or id.get_extension().to_lower() == "zip":
		return "폴더 이름으로 쓸 수 없는 글자가 있습니다"
	return ""


static func write_info(dir: String, info: Dictionary) -> String:
	var f := FileAccess.open(dir.path_join("mod.json"), FileAccess.WRITE)
	if f == null:
		return "mod.json 을 쓰지 못했습니다: " + error_string(FileAccess.get_open_error())
	f.store_string(JSON.stringify(info, " ", false) + "\n")
	return ""


## 편집할 모드를 연다. 한 번 얹은 묶음은 뺄 수 없어서, 다른 모드를 열려면 편집기를 다시 켠다.
static func open(id: String) -> void:
	editing = id
	active = [id]
	over_base.clear()
	_clean()
	for rel in collect(id):
		_note_base(rel)
	apply([id])


static func mod_dir() -> String:
	return mods_dir().path_join(editing)


## 편집기가 res:// 파일을 실제로 쓰는 곳: 소스에서는 프로젝트, 빌드에서는 열린 모드 폴더.
static func write_path(path: String) -> String:
	if editing == "" or not path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	return mod_dir().path_join(path.trim_prefix("res://"))


static func _note_base(rel: String) -> void:
	if ResourceLoader.exists("res://" + rel) or FileAccess.file_exists("res://" + rel):
		over_base[rel] = true


## 저장한 뒤: 바뀐 파일들만 묶어 다시 얹는다. res:// 가 새 내용을 본다.
static func saved(paths: Array) -> void:
	if editing == "" or paths.is_empty():
		return
	problems.clear()
	var files := {}
	for p in paths:
		var rel := String(p).trim_prefix("res://")
		if not active_files.has(rel):
			_note_base(rel)
		active_files[rel] = true
		_take(files, editing, rel, func(): return FileAccess.get_file_as_bytes(mod_dir().path_join(rel)))
	_apply_files(files)
	for p in paths:                                      # 화면에 떠 있는 옛 그림·소리를 새것으로
		if ResourceLoader.has_cached(String(p)):
			ResourceLoader.load(String(p), "", ResourceLoader.CACHE_MODE_REPLACE)


## 편집기가 만든 그림·소리·모형 파일을 쓴다. "" = 됐다.
static func write_bytes(path: String, b: PackedByteArray) -> String:
	var p := write_path(path)
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return "쓰기 실패: %s (%s)" % [p, error_string(FileAccess.get_open_error())]
	f.store_buffer(b)
	return ""


## 모드에서 파일을 뺀다. true = 편집기를 다시 켜야 게임의 원래 파일이 보인다.
static func remove(paths: Array) -> bool:
	var again := false
	var pk := PCKPacker.new()
	var pck := CACHE + "overlay_%d_r%d.pck" % [OS.get_process_id(), _serial]
	_serial += 1
	if editing != "":
		DirAccess.make_dir_recursive_absolute(CACHE)
		pk.pck_start(pck)
	for p in paths:
		var rel := String(p).trim_prefix("res://")
		DirAccess.remove_absolute(write_path("res://" + rel))
		again = again or over_base.has(rel)
		active_files.erase(rel)
		if editing != "":
			pk.add_file_removal("res://" + rel)
			if not rel.begins_with("data/"):
				pk.add_file_removal("res://" + rel + ".remap")
	if editing != "":
		pk.flush()
		ProjectSettings.load_resource_pack(pck, true)
	return again


## 모드 폴더를 나눠 줄 zip 으로. "" = 됐다.
static func export_zip(id: String, to: String) -> String:
	problems.clear()
	var files := collect(id)
	if files.is_empty():
		return "모드에 바뀐 파일이 없습니다"
	var z := ZIPPacker.new()
	if z.open(to) != OK:
		return "zip 을 쓰지 못했습니다: " + to
	_add(z, id + "/mod.json", JSON.stringify(read_info(mods_dir().path_join(id)), " ", false).to_utf8_buffer())
	for rel in files:
		_add(z, "%s/%s" % [id, rel], (files[rel] as Callable).call())
	z.close()
	return ""


## 게임을 따로 띄운다 (편집기의 시험 플레이). 소스에서는 프로젝트를, 빌드에서는 게임을 하나 더, 이 모드만 켜서.
static func launch_game(args: Array) -> int:
	if from_source():
		return OS.create_process(OS.get_executable_path(), ["--path", ProjectSettings.globalize_path("res://"), "--"] + args)
	return OS.create_process(exe(), ["--", "--mods=" + editing, "--trial"] + args)


## 편집기만 다시 켠다. id = "" 이면 모드 고르기부터.
static func restart_editor(id := "") -> void:
	restart(["--mod=" + id] if id != "" else ["--edit"])
