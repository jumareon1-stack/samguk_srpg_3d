class_name Portraits
## Ink-wash bust portraits of generals (assets/portraits/<id>.png) and their round head icons
## (assets/portraits/face/<id>.png).  The roster (data/generals.json: id, name, faction, role, age,
## fictional) comes from tools/roster/build_roster.py; portraits are NovelAI text-to-image, edges
## faded by tools/fx/make_portraits.py, icons cut by tools/fx/make_faces.py.

const ROSTER_PATH := "res://data/generals.json"
const FACTION_NAME := {
	"wei": "위", "shu": "촉", "wu": "오", "han": "한 황실", "dong": "동탁군", "lvbu": "여포군", "yuanshao": "원소군",
	"yuanshu": "원술군", "liubiao": "유표군", "liuzhang": "유장군", "xiliang": "서량", "zhanglu": "한중 장로",
	"gongsun": "공손찬군", "liaodong": "요동", "lords": "군웅", "nanman": "남만", "yellow": "황건적", "jin": "진", "hermit": "재야",
}

## Generals whose name is also a common noun: "위군 정병"(elite troops), "보병 장수"(an officer) are not them.
const NOUN_NAMES := ["정병", "장수"]

static var _by_name := {}
static var _cache := {}
static var _face_cache := {}


static func _load() -> void:
	if not _by_name.is_empty():
		return
	var f := FileAccess.open(ROSTER_PATH, FileAccess.READ)
	if f == null:
		return
	for g in JSON.parse_string(f.get_as_text()):
		_by_name[String(g["name"])] = g


## Roster entry for a unit name: "황개(화공)" → 황개, "황건 두목 장보" → 장보. {} for nameless troops
## ("위군 정병" is not the general 정병, see NOUN_NAMES).
static func info(display_name: String) -> Dictionary:
	_load()
	var key := display_name.strip_edges()
	if _by_name.has(key):
		return _by_name[key]
	key = key.get_slice("(", 0).strip_edges()
	if _by_name.has(key):
		return _by_name[key]
	var last := key.get_slice(" ", key.get_slice_count(" ") - 1)
	if last != key and _by_name.has(last) and not (last in NOUN_NAMES):
		return _by_name[last]
	return {}


static func id_for(display_name: String) -> String:
	return String(info(display_name).get("id", ""))


static func faction_name(display_name: String) -> String:
	return String(FACTION_NAME.get(String(info(display_name).get("faction", "")), ""))


## File of a portrait ("" = none): a .png (hand-picked, or saved by the editor / a mod) wins over the
## compressed .webp made by tools/fx/make_roster_portraits.py.  dir = "" or "face/".
static func path_of(id: String, dir := "") -> String:
	if id != "":
		for ext in ["png", "webp"]:
			var p := "res://assets/portraits/%s%s.%s" % [dir, id, ext]
			if ResourceLoader.exists(p):
				return p
	return ""


static func _tex(cache: Dictionary, dir: String, id: String) -> Texture2D:
	if id == "":
		return null
	if not cache.has(id):
		var p := path_of(id, dir)
		cache[id] = load(p) if p != "" else null
	return cache[id]


static func for_name(display_name: String) -> Texture2D:
	return _tex(_cache, "", id_for(display_name))


## Round head icon for the overhead marker.
static func face_for(display_name: String) -> Texture2D:
	return _tex(_face_cache, "face/", id_for(display_name))
