class_name TroopBlock
extends Node3D
## The troops of a unit. A named general leads a light squad whose formation shows the troop's
## character; a plain troop unit (no general) is a packed block: whole soldiers on the outer rank,
## only heads and weapon tips showing over a dark mass inside, with great banners (삼국지11 style).
## Soldiers are the low-poly models from tools/blender/build_soldiers.py (assets/units/troops), drawn
## with one MultiMesh per model; the magenta cloth in their vertex colours takes the army colour.
## The block follows the unit with a little lag, bobs while marching, jabs on attack, scatters when
## struck, and thins out from the rear as the unit loses HP.
## 병종 단계: level 2/3 soldiers use <model>_lv2 / _lv3 glbs (better armour, plumes, capes, back flags,
## barded horses), and the great banners grow; set_level() rebuilds the block on promotion.

const TROOP_DIR := "res://assets/units/troops/"
## size: soldier height in world units for [squad, block]. Optional fields:
##   base   nearest of the original eight kinds (visual/animation cases switch on base_kind())
##   kneel  model for pose 1 (front rank kneeling / crouching shooters; the block front rank uses it too)
##   escort model for pose 2 (escorts beside a vehicle or beast), escort2 for pose 4 (e.g. a banner guard)
##   block_slots  explicit [x, z, outer, pose] slots for the plain troop block instead of the cols x rows grid
const TROOPS := {
	"spear": {"name": "보병", "banner": Color(0.58, 0.16, 0.12), "cols": 5, "rows": 4, "dx": 0.135, "dz": 0.12, "size": [0.42, 0.3]},
	"heavy": {"name": "중보병", "banner": Color(0.30, 0.30, 0.34), "cols": 4, "rows": 3, "dx": 0.17, "dz": 0.15, "size": [0.46, 0.33]},
	"halberd": {"name": "도부수", "banner": Color(0.25, 0.52, 0.30), "cols": 5, "rows": 4, "dx": 0.135, "dz": 0.12, "size": [0.42, 0.3]},
	"bow": {"name": "궁병", "banner": Color(0.48, 0.30, 0.18), "cols": 5, "rows": 4, "dx": 0.135, "dz": 0.12, "size": [0.42, 0.3], "kneel": "bow_kneel"},
	"cavalry": {"name": "기병", "banner": Color(0.20, 0.27, 0.52), "cols": 3, "rows": 2, "dx": 0.24, "dz": 0.3, "size": [0.36, 0.3]},
	"horse_bow": {"name": "기마궁병", "banner": Color(0.55, 0.38, 0.16), "cols": 3, "rows": 2, "dx": 0.24, "dz": 0.3, "size": [0.36, 0.3]},
	"strategist": {"name": "책사", "banner": Color(0.85, 0.82, 0.72), "cols": 3, "rows": 2, "dx": 0.18, "dz": 0.16, "size": [0.42, 0.32]},
	"peasant": {"name": "농민군", "banner": Color(0.86, 0.72, 0.20), "cols": 5, "rows": 4, "dx": 0.13, "dz": 0.12, "size": [0.42, 0.3]},
	# ---- 특수 병과 (models: tools/blender/build_soldiers.py EXTRA_TYPES)
	"crossbow": {"name": "노병", "base": "bow", "banner": Color(0.40, 0.33, 0.22), "cols": 5, "rows": 4, "dx": 0.135, "dz": 0.12, "size": [0.42, 0.3], "kneel": "crossbow_kneel"},
	"liannu": {"name": "연노병", "base": "bow", "banner": Color(0.30, 0.42, 0.26), "cols": 5, "rows": 3, "dx": 0.14, "dz": 0.13, "size": [0.42, 0.3], "kneel": "liannu_kneel"},
	"xiandeng": {"name": "선등사", "base": "bow", "banner": Color(0.52, 0.44, 0.30), "cols": 5, "rows": 3, "dx": 0.15, "dz": 0.14, "size": [0.42, 0.3], "kneel": "xiandeng"},
	"tiger_cav": {"name": "호표기", "base": "cavalry", "banner": Color(0.85, 0.50, 0.12), "cols": 3, "rows": 2, "dx": 0.24, "dz": 0.3, "size": [0.36, 0.3]},
	"qingzhou": {"name": "청주병", "base": "spear", "banner": Color(0.80, 0.66, 0.18), "cols": 5, "rows": 4, "dx": 0.135, "dz": 0.12, "size": [0.42, 0.3]},
	"xianzhen": {"name": "함진영", "base": "heavy", "banner": Color(0.14, 0.14, 0.16), "cols": 5, "rows": 3, "dx": 0.15, "dz": 0.14, "size": [0.46, 0.33]},
	"daji": {"name": "대극사", "base": "halberd", "banner": Color(0.36, 0.40, 0.46), "cols": 4, "rows": 3, "dx": 0.17, "dz": 0.15, "size": [0.42, 0.3]},
	"baima": {"name": "백마의종", "base": "horse_bow", "banner": Color(0.90, 0.88, 0.82), "cols": 3, "rows": 2, "dx": 0.24, "dz": 0.3, "size": [0.36, 0.3]},
	"xiliang_cav": {"name": "서량철기", "base": "cavalry", "banner": Color(0.50, 0.12, 0.08), "cols": 3, "rows": 2, "dx": 0.25, "dz": 0.32, "size": [0.36, 0.3]},
	"wuhuan_cav": {"name": "오환돌기", "base": "horse_bow", "banner": Color(0.50, 0.40, 0.26), "cols": 3, "rows": 2, "dx": 0.24, "dz": 0.28, "size": [0.36, 0.3]},
	"baier": {"name": "백이병", "base": "spear", "banner": Color(0.88, 0.88, 0.86), "cols": 5, "rows": 4, "dx": 0.135, "dz": 0.12, "size": [0.42, 0.3]},
	"wudang": {"name": "무당비군", "base": "bow", "banner": Color(0.42, 0.50, 0.30), "cols": 4, "rows": 3, "dx": 0.17, "dz": 0.15, "size": [0.42, 0.3]},
	"danyang": {"name": "단양병", "base": "spear", "banner": Color(0.62, 0.30, 0.16), "cols": 5, "rows": 4, "dx": 0.14, "dz": 0.12, "size": [0.42, 0.3]},
	"naval": {"name": "수군", "base": "spear", "banner": Color(0.18, 0.40, 0.48), "cols": 5, "rows": 4, "dx": 0.135, "dz": 0.12, "size": [0.42, 0.3]},
	"rattan": {"name": "등갑병", "base": "heavy", "banner": Color(0.62, 0.46, 0.20), "cols": 4, "rows": 4, "dx": 0.15, "dz": 0.13, "size": [0.42, 0.3]},
	"elephant": {"name": "상병", "base": "cavalry", "banner": Color(0.46, 0.46, 0.50), "cols": 2, "rows": 1, "dx": 0.34, "dz": 0.6, "size": [0.36, 0.3], "escort": "rattan",
		"block_slots": [[-0.21, 0.04, true, 0], [0.21, -0.06, true, 0], [-0.4, 0.3, true, 2], [0.4, 0.3, true, 2], [0.0, -0.42, true, 2]]},
	"supply": {"name": "수송대", "base": "peasant", "banner": Color(0.66, 0.58, 0.38), "cols": 3, "rows": 1, "dx": 0.24, "dz": 0.5, "size": [0.36, 0.3], "escort": "spear",
		"block_slots": [[-0.25, 0.0, true, 0], [0.0, 0.08, true, 0], [0.25, 0.0, true, 0], [-0.3, 0.3, true, 2], [0.3, 0.3, true, 2], [0.0, -0.36, true, 2]]},
	"muniu": {"name": "목우유마", "base": "peasant", "banner": Color(0.42, 0.30, 0.18), "cols": 3, "rows": 2, "dx": 0.19, "dz": 0.42, "size": [0.42, 0.3]},
	"emperor": {"name": "황제 어가", "base": "strategist", "banner": Color(0.95, 0.80, 0.22), "cols": 1, "rows": 1, "dx": 0.3, "dz": 0.3, "size": [0.34, 0.3], "escort": "imperial_guard", "escort2": "imperial_banner",
		"block_slots": [[0.0, 0.0, true, 0], [-0.3, 0.3, true, 2], [0.3, 0.3, true, 2], [-0.3, -0.08, true, 2], [0.3, -0.08, true, 4], [-0.2, -0.4, true, 2], [0.2, -0.4, true, 2]]},
}
## Army colours, saturated so they survive the ink post (colour_keep): 아군 청(blue), 적군 적(red).
const ARMY := {"player": Color(0.10, 0.28, 0.78), "enemy": Color(0.80, 0.16, 0.10)}
static var _mesh_cache := {}

var troop := "spear"
var level := 1
var army := Color(0.17, 0.22, 0.42)
var _led := true
var unit: Node3D
var offset := Vector3(0, 0, -0.2)   # block centre behind the general (unit space, +Z = forward)
var follow := 9.0                    # how quickly the block catches up
var march := 0.0                     # 0..1, drives bob / lean / banner
var _sent := -1.0                    # 셰이더에 마지막으로 보낸 march
var charging := false
var _mats: Array[ShaderMaterial] = []
var _banners: Array[ShaderMaterial] = []
var _parts: Array = []               # [{mmi, owners: PackedInt32Array}]
var _mass: MeshInstance3D
var _count := 0
var _shown := -1
var _last := Vector3.ZERO
var _streaks: CPUParticles3D
var _fresh := true
## world positions of the soldiers (for arrow volleys)
var _slots_local: Array[Vector3] = []


## The soldier model of `kind` at troop level `lv` (<kind>_lv2/_lv3.glb), falling back to the
## next lower level when a variant is missing.
static func soldier_mesh(kind: String, lv := 1) -> Mesh:
	if lv >= 2:
		var v := _load_mesh(kind + "_lv%d" % lv)
		return v if v != null else soldier_mesh(kind, lv - 1)
	return _load_mesh(kind)


static func _load_mesh(kind: String) -> Mesh:
	if _mesh_cache.has(kind):
		return _mesh_cache[kind]
	var m: Mesh = null
	var path := TROOP_DIR + kind + ".glb"
	if ResourceLoader.exists(path):
		var n := (load(path) as PackedScene).instantiate()
		var mi := _first_mesh(n)
		if mi:
			m = mi.mesh
		n.free()
	_mesh_cache[kind] = m
	return m


static func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _first_mesh(c)
		if r:
			return r
	return null


static func troop_for(d: Dictionary) -> String:
	if d.has("troop"):
		return String(d["troop"])
	var glb := String(d.get("glb", ""))
	if int(d.get("range", 1)) >= 2:
		return "horse_bow" if int(d.get("move", 4)) >= 6 else "bow"
	if glb.contains("yellowturban"):
		return "peasant"
	if glb.contains("guanyu"):
		return "halberd"
	if glb.contains("caocao"):
		return "cavalry"
	return "spear"


## The original kind (spear/heavy/halberd/bow/cavalry/horse_bow/strategist/peasant) a troop kind
## looks and animates like. Visual switches use this; battle rules still read the kind itself.
static func base_kind(kind: String) -> String:
	var T: Dictionary = TROOPS.get(kind, {})
	return String(T.get("base", kind)) if not T.is_empty() else "spear"


static func is_mounted(kind: String) -> bool:
	return base_kind(kind) in ["cavalry", "horse_bow"]


## Model for a slot pose (0 stand, 1 kneel, 2 escort, 3 flag bearer, 4 second escort).
static func pose_mesh(kind: String, pose: int) -> String:
	var T: Dictionary = TROOPS.get(kind, TROOPS["spear"])
	match pose:
		1: return String(T.get("kneel", kind))
		2: return String(T.get("escort", kind))
		4: return String(T.get("escort2", T.get("escort", kind)))
	return kind


## Named generals lead a light squad (few whole soldiers in a formation that shows the troop's
## character); a generic troop unit has no general and is drawn as the full packed block.
static func is_general(d: Dictionary) -> bool:
	if d.has("general"):
		return bool(d["general"])
	if d.get("boss", false):
		return true
	var n := String(d.get("name", "")).get_slice("(", 0).strip_edges()   # 채모(수군도독): 괄호는 직함
	if TroopRules.is_troop_name(n):                                           # "호표기" 같은 병종 이름 = 일반 부대
		return false
	if TroopRules.by_name.has(n):                                             # 명단의 이름 그대로면 장수: 정병·마대·진군
		return true
	for w in ["병", "척후", "궁수", "군", "대", "졸", "적", "수비", "친위", "교관"]:
		if n.contains(w):
			return false
	return true


## Soldier slots [x, z, outer, pose] for each layout. pose: 0 stand, 1 kneel, 2 escort, 3 flag
## bearer, 4 second escort (see pose_mesh).
func _layout(T: Dictionary, led: bool) -> Array:
	var out := []
	if not led and T.has("block_slots"):
		for s in T["block_slots"]:
			out.append(s.duplicate())
		return out
	if not led:
		var cols := int(T["cols"])
		var rows := int(T["rows"])
		var dx := float(T["dx"])
		var dz := float(T["dz"])
		for r in rows:
			for c in cols:
				var outer := r == 0 or r == rows - 1 or c == 0 or c == cols - 1 or cols * rows <= 6
				out.append([(c - (cols - 1) * 0.5) * dx + (0.03 if r % 2 else 0.0), -(r - (rows - 1) * 0.5) * dz, outer,
					1 if r == 0 and T.has("kneel") else 0])
		return out
	match troop:
		"cavalry", "horse_bow":   # riders fanned out behind the general
			for s in [[-0.2, 0.02, 3], [0.2, 0.02, 0], [-0.32, -0.26, 0], [0.32, -0.26, 0]]:
				out.append([s[0], s[1], true, s[2]])
		"spear", "heavy":         # front rank, second rank staggered
			for x in [-0.22, -0.075, 0.075, 0.22]:
				out.append([x, 0.08, true, 0])
			for x in [-0.15, 0.0, 0.15]:
				out.append([x, -0.09, true, 3 if x == 0.0 else 0])
		"halberd":                # two files and a banner bearer between them
			for x in [-0.2, 0.2]:
				for z in [0.06, -0.1]:
					out.append([x, z, true, 0])
			out.append([0.0, -0.14, true, 3])
		"bow":                    # front rank kneeling, rear standing, staggered
			for x in [-0.22, -0.07, 0.08, 0.23]:
				out.append([x, 0.06, true, 1])
			for x in [-0.14, 0.01, 0.16]:
				out.append([x, -0.1, true, 0])
		"crossbow":               # 삼단 사격: kneeling front rank, two standing ranks staggered
			for x in [-0.15, 0.0, 0.15]:
				out.append([x, 0.09, true, 1])
				out.append([x + 0.07, -0.04, true, 0])
				out.append([x, -0.17, true, 3 if x == 0.0 else 0])
		"liannu":                 # a tight kneeling line, loaders behind
			for x in [-0.2, -0.1, 0.0, 0.1, 0.2]:
				out.append([x, 0.07, true, 1])
			for s in [[-0.15, -0.1, 0], [0.15, -0.1, 0], [0.0, -0.13, 3]]:
				out.append([s[0], s[1], true, s[2]])
		"xiandeng":               # pavise line: shields edge to edge, a standard behind
			for x in [-0.28, -0.14, 0.0, 0.14, 0.28]:
				out.append([x, 0.08, true, 1])
			out.append([0.0, -0.14, true, 3])
		"tiger_cav":              # filled wedge, the general riding at its point
			for s in [[-0.15, 0.0, 0], [0.15, 0.0, 0], [-0.3, -0.24, 0], [0.0, -0.24, 3], [0.3, -0.24, 0]]:
				out.append([s[0], s[1], true, s[2]])
		"xiliang_cav":            # dense charging line, knee to knee, second rank close behind
			for s in [[-0.2, 0.06, 0], [0.0, 0.06, 0], [0.2, 0.06, 0], [-0.1, -0.24, 3], [0.1, -0.24, 0]]:
				out.append([s[0], s[1], true, s[2]])
		"baima":                  # open line abreast of horse archers
			for s in [[-0.45, 0.0, 0], [-0.15, 0.05, 3], [0.15, 0.0, 0], [0.45, 0.05, 0]]:
				out.append([s[0], s[1], true, s[2]])
		"wuhuan_cav":             # loose steppe swarm
			var rw := RandomNumberGenerator.new()
			rw.seed = 31
			for i in 5:
				out.append([rw.randf_range(-0.42, 0.42), rw.randf_range(-0.3, 0.15), true, 3 if i == 2 else 0])
		"qingzhou":               # drilled checkerboard
			for x in [-0.2, 0.0, 0.2]:
				out.append([x, 0.07, true, 0])
			for x in [-0.3, -0.1, 0.1, 0.3]:
				out.append([x, -0.08, true, 3 if x == 0.1 else 0])
		"xianzhen":               # tight shield wall, second rank pressed behind
			for x in [-0.2, -0.1, 0.0, 0.1, 0.2]:
				out.append([x, 0.07, true, 0])
			for x in [-0.15, -0.05, 0.05, 0.15]:
				out.append([x, -0.05, true, 0])
			out.append([0.0, -0.16, true, 3])
		"daji":                   # wide-spaced ranks (room to swing the 극)
			for x in [-0.24, 0.0, 0.24]:
				out.append([x, 0.06, true, 0])
			for s in [[-0.12, -0.12, 0], [0.12, -0.12, 3]]:
				out.append([s[0], s[1], true, s[2]])
		"baier":                  # guards ringed around the standard
			for s in [[-0.15, 0.11, 0], [0.15, 0.11, 0], [-0.3, -0.01, 0], [0.3, -0.01, 0], [-0.15, -0.13, 0], [0.15, -0.13, 0], [0.0, -0.01, 3]]:
				out.append([s[0], s[1], true, s[2]])
		"wudang":                 # loose skirmish line
			for s in [[-0.42, 0.02, 0], [-0.21, 0.09, 0], [0.0, -0.02, 3], [0.21, 0.08, 0], [0.42, -0.01, 0]]:
				out.append([s[0], s[1], true, s[2]])
		"danyang":                # rushing wedge
			for s in [[0.0, 0.13, 0], [-0.14, 0.05, 0], [0.14, 0.05, 0], [-0.28, -0.03, 0], [0.28, -0.03, 0], [0.0, -0.08, 3]]:
				out.append([s[0], s[1], true, s[2]])
		"naval":                  # boarding party: two files
			for z in [0.12, 0.0, -0.12]:
				for x in [-0.09, 0.09]:
					out.append([x, z, true, 3 if z == -0.12 and x > 0.0 else 0])
		"rattan":                 # crescent bulging forward
			for s in [[-0.3, -0.02, 0], [-0.15, 0.06, 0], [0.0, 0.1, 0], [0.15, 0.06, 0], [0.3, -0.02, 0], [0.0, -0.1, 3]]:
				out.append([s[0], s[1], true, s[2]])
		"elephant":               # one war elephant behind the general, an escort at each flank
			for s in [[0.0, -0.2, 0], [-0.34, 0.02, 2], [0.34, 0.02, 2]]:
				out.append([s[0], s[1], true, s[2]])
		"supply":                 # two carts side by side, spearmen marching ahead at the flanks
			for s in [[-0.22, -0.06, 0], [0.22, -0.1, 0], [-0.44, 0.2, 2], [0.44, 0.16, 2]]:
				out.append([s[0], s[1], true, s[2]])
		"muniu":                  # wooden oxen in pairs
			for s in [[-0.15, -0.02, 0], [0.15, -0.02, 0], [0.0, -0.4, 0]]:
				out.append([s[0], s[1], true, s[2]])
		"emperor":                # the carriage, four guards, one with the dragon banner
			for s in [[0.0, -0.3, 0], [-0.34, 0.02, 2], [0.34, 0.02, 2], [-0.34, -0.42, 2], [0.34, -0.42, 4]]:
				out.append([s[0], s[1], true, s[2]])
		"strategist":             # a few robed aides around a standard
			for s in [[-0.2, 0.0, 0], [0.2, 0.0, 0], [0.0, -0.14, 3]]:
				out.append([s[0], s[1], true, s[2]])
		_:                        # rabble: irregular crowd
			var rng := RandomNumberGenerator.new()
			rng.seed = 77
			for i in 7:
				out.append([rng.randf_range(-0.26, 0.26), rng.randf_range(-0.16, 0.1), true, 3 if i == 3 else 0])
	return out


func setup(u: Node3D, kind: String, led := true, colour = null, lv := 1) -> void:
	unit = u
	troop = kind if TROOPS.has(kind) else "spear"
	level = clampi(lv, 1, 3)
	_led = led
	if colour != null:
		army = colour
	top_level = true
	var T: Dictionary = TROOPS[troop]
	var cols := int(T["cols"])
	var rows := int(T["rows"])
	var dx := float(T["dx"])
	var dz := float(T["dz"])
	var mounted := is_mounted(troop)
	if not led:
		offset = Vector3(0, 0, 0.02)
	var slots := _layout(T, led)
	var height: float = T["size"][0 if led else 1]
	var K := height / 1.8                       # the models are ~1.8 m tall
	var spread := 1.3 if led else 1.0
	var groups := {}                            # mesh kind -> [[owner, xform, phase]]
	var flags := []
	_count = slots.size()
	for i in slots.size():
		var x: float = slots[i][0] * spread
		var z: float = slots[i][1] * spread
		var outer: bool = slots[i][2]
		var pose: int = slots[i][3]
		var mk := pose_mesh(troop, pose)
		# inside a packed block only the heads show above the mass
		var sink := 0.0 if outer else -height * (0.45 if not mounted else 0.3)
		var yaw := randf_range(-0.12, 0.12)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * K), Vector3(x, sink, z))
		if not groups.has(mk):
			groups[mk] = []
		groups[mk].append([i, xf, randf()])
		_slots_local.append(Vector3(x, height * 0.7, z))
		if pose == 3:
			flags.append([i, Vector3(x + 0.05, height * 1.15, z - 0.02)])
	var shader := load("res://shaders/troop.gdshader") as Shader
	var oshader := load("res://shaders/troop_outline.gdshader") as Shader
	for mk in groups:
		var mesh := soldier_mesh(mk, level)
		if mesh == null:
			mesh = _capsule(0.03 / K, 0.2 / K)
		_add_multimesh(mesh, groups[mk], shader, oshader)
	if not flags.is_empty():   # squad pennants: small cloth on a pole
		var fl := []
		for f in flags:
			fl.append([f[0], Transform3D(Basis().scaled(Vector3.ONE * K), f[1]), 0.0])
		var pm := BoxMesh.new()
		pm.size = Vector3(0.006, 0.09, 0.12) * (1.0 + 0.25 * (level - 1)) / K
		_add_multimesh(pm, fl, shader, oshader, army)       # back flags carry the army colour
	_mass = MeshInstance3D.new()
	# inner soldiers are sunk into the ground (the terrain hides their bodies), so no mass box is needed
	if false:
		var mh := height * 0.5
		_mass.mesh = _box(Vector3((cols - 2) * dx + 0.08, mh, (rows - 2) * dz + 0.08))
		_mass.position.y = mh * 0.5
		var mm2 := StandardMaterial3D.new()
		mm2.albedo_color = army.darkened(0.45)
		mm2.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mm2.next_pass = Toon.outline_material(0.006)
		_mass.material_override = mm2
	if not led:
		# great banners over the block: taller and larger at 2·3단계, a third (centre) one at 3단계
		var grow := [1.0, 1.15, 1.4][level - 1] as float
		var nb := (2 if cols >= 4 else 1) + (1 if level >= 3 else 0)
		for b in nb:
			var pole := MeshInstance3D.new()
			var ph := height * 1.8 * grow
			pole.mesh = _cyl(0.007 * grow, ph)
			var bx := (b - 0.5) * dx * 2.0 if cols >= 4 else 0.0
			if b == 2 or (cols < 4 and b == 1):          # the 3단계 extra banner: centre / beside
				bx = 0.0 if cols >= 4 else dx * 0.9
			pole.position = Vector3(bx, ph * 0.5, -dz * 0.5 - (0.06 if b == 2 else 0.0))
			var pm2 := StandardMaterial3D.new()
			pm2.albedo_color = Color(0.2, 0.15, 0.1)
			pole.material_override = pm2
			add_child(pole)
			var flag := MeshInstance3D.new()
			var q := PlaneMesh.new()
			q.size = Vector2(0.3, 0.2) * grow
			q.orientation = PlaneMesh.FACE_X
			q.subdivide_depth = 6
			flag.mesh = q
			var fm := ShaderMaterial.new()
			fm.shader = load("res://shaders/banner.gdshader")
			fm.set_shader_parameter("color", T["banner"])     # troop colour: the border
			fm.set_shader_parameter("team", army)             # army colour: the field
			flag.material_override = fm
			flag.position = Vector3(pole.position.x, ph * (1.6 / 1.8), pole.position.z - 0.15 * grow)
			add_child(flag)
			_banners.append(fm)
			if level >= 2:      # gilt finial on the pole top
				var fin := MeshInstance3D.new()
				fin.mesh = _sphere(0.016 * grow)
				fin.position = pole.position + Vector3(0, ph * 0.5 + 0.01, 0)
				var gm := StandardMaterial3D.new()
				gm.albedo_color = Color(0.9, 0.68, 0.15)
				fin.material_override = gm
				add_child(fin)
	if _mass.mesh == null:
		_mass.visible = false
	add_child(_mass)
	_streaks = Fx.streaks()
	add_child(_streaks)
	snap()


## Promotion (병종 단계 승급): rebuild the soldiers and banners at the new level, keeping the losses.
func set_level(n: int) -> void:
	n = clampi(n, 1, 3)
	if n == level or unit == null:
		return
	var frac := float(_shown) / float(_count) if _shown >= 0 and _count > 0 else 1.0
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_mats.clear()
	_sent = -1.0
	_banners.clear()
	_parts.clear()
	_slots_local.clear()
	_shown = -1
	setup(unit, troop, _led, army, n)
	if frac < 1.0:
		set_strength(frac)


func _add_multimesh(mesh: Mesh, list: Array, shader: Shader, oshader: Shader, fixed = null) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	var owners := PackedInt32Array()
	var c: Color = fixed if fixed != null else army
	for j in list.size():
		mm.set_instance_transform(j, list[j][1])
		mm.set_instance_custom_data(j, Color(list[j][2], c.r, c.g, c.b))
		owners.append(list[j][0])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("solid", fixed != null)
	var om := ShaderMaterial.new()
	om.shader = oshader
	m.next_pass = om
	mmi.material_override = m
	_mats.append(m)
	_mats.append(om)
	add_child(mmi)
	_parts.append({"mmi": mmi, "owners": owners})


## A stand-alone figure from a soldier model (for leaders without their own glb, e.g. 책사):
## one-instance MultiMesh so it shares the troop shader and the army colour.
static func leader_model(kind: String, colour: Color, height := 0.75) -> Node3D:
	var root := Node3D.new()
	var mesh := soldier_mesh(kind)
	if mesh == null:
		return root
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis().scaled(Vector3.ONE * height / 1.8), Vector3.ZERO))
	mm.set_instance_custom_data(0, Color(0.3, colour.r, colour.g, colour.b))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/troop.gdshader")
	var om := ShaderMaterial.new()
	om.shader = load("res://shaders/troop_outline.gdshader")
	m.next_pass = om
	mmi.material_override = m
	root.add_child(mmi)
	return root


## World positions of the soldiers still standing (arrow volleys start from these).
func soldier_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := _shown if _shown >= 0 else _count
	for i in mini(n, _slots_local.size()):
		out.append(global_transform * _slots_local[i])
	return out


func snap() -> void:
	global_transform = _target()
	_last = global_position


func _target() -> Transform3D:
	return unit.global_transform * Transform3D(Basis(), offset)


func set_strength(frac: float) -> void:
	var n := int(ceil(_count * clampf(frac, 0.0, 1.0)))
	if n == _shown:
		return
	_shown = n
	for p in _parts:
		var owners: PackedInt32Array = p["owners"]
		var v := 0
		for o in owners:
			if o < n:
				v += 1
		(p["mmi"] as MultiMeshInstance3D).multimesh.visible_instance_count = v
	if _mass.mesh:
		_mass.visible = n > _count / 2
	for b in get_children():
		if b is MeshInstance3D and b != _mass and n == 0:
			b.visible = false


## Pulse a shader param on every soldier material: up in `rise`, back down in `fall`.
func _pulse(param: String, rise: float, fall: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float): for m in _mats: m.set_shader_parameter(param, v), 0.0, 1.0, rise).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): for m in _mats: m.set_shader_parameter(param, v), 1.0, 0.0, fall).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)


## Archers draw: the whole line leans back a touch, then looses.
func draw_bows() -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float): for m in _mats: m.set_shader_parameter("lunge", v), 0.0, -0.6, 0.18)
	tw.tween_method(func(v: float): for m in _mats: m.set_shader_parameter("lunge", v), -0.6, 0.3, 0.06)
	tw.tween_method(func(v: float): for m in _mats: m.set_shader_parameter("lunge", v), 0.3, 0.0, 0.3)


func thrust() -> void:
	_pulse("lunge", 0.09, 0.3)
	_streaks.restart()
	_streaks.emitting = true


## Struck from `dir` (world): the soldiers are thrown apart and the packed mass reels, then they regroup.
func scatter(dir: Vector3, strength := 1.0) -> void:
	dir.y = 0.0
	for m in _mats:
		m.set_shader_parameter("hit_dir", dir.normalized() * strength)
		m.set_shader_parameter("centre", global_position)
	_pulse("scatter", 0.08, 0.9)
	if _mass.visible:
		var home := _mass.position
		var tw := create_tween()
		tw.tween_property(_mass, "position", home + global_basis.inverse() * dir.normalized() * 0.08, 0.08)
		tw.tween_property(_mass, "position", home, 0.6).set_trans(Tween.TRANS_SINE)


func _process(delta: float) -> void:
	if unit == null:
		return
	if _fresh:
		_fresh = false
		snap()
	var t := _target()
	# 제자리에 선 부대는 할 일이 없다 (부대가 수십이면 이 갱신만으로 1 ms 가 든다)
	if not charging and march == 0.0 and _sent == 0.0 and global_position.distance_squared_to(t.origin) < 1e-6 and global_basis.z.dot(t.basis.z.normalized()) > 0.99999:
		_last = global_position
		return
	var k := 1.0 - exp(-(follow * (0.55 if charging else 1.0)) * delta)
	global_position = global_position.lerp(t.origin, k)
	global_basis = global_basis.slerp(t.basis.orthonormalized(), 1.0 - exp(-10.0 * delta))
	var speed := (global_position - _last).length() / maxf(delta, 0.0001)
	_last = global_position
	march = lerpf(march, clampf(speed / 2.2, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	if charging:
		march = 1.0
	elif march < 0.002 and speed < 0.002:
		march = 0.0
	if march != _sent:
		_sent = march
		for m in _mats:
			m.set_shader_parameter("moving", march)
		for m in _banners:
			m.set_shader_parameter("moving", march)
	if march > (0.35 if base_kind(troop) == "cavalry" else 0.75):
		_streaks.emitting = true


# ---- tiny procedural meshes
static func _capsule(r: float, h: float) -> Mesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 8
	m.rings = 2
	return m


static func _sphere(r: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	return m


static func _cyl(r: float, h: float) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 6
	return m


static func _box(s: Vector3) -> Mesh:
	var m := BoxMesh.new()
	m.size = s
	return m
