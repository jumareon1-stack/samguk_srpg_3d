class_name EdJson
extends RefCounted
## JSON helpers for the data editors on top of EdCommon.
## Godot's JSON parser turns every number into a float, so a plain read → write would rewrite 98 as 98.0.
## read() puts the integers back: it scans the number tokens of the source text (in document order — the
## parsed Dictionaries keep key order) and converts the floats whose token had no '.'/'e' to int.

const _TOKEN := "\"(?:[^\"\\\\]|\\\\.)*\"|-?\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?"


## Parsed JSON with integers kept as int. null when missing or broken.
static func read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return parse(FileAccess.get_file_as_string(path), path)


static func parse(text: String, where := "", quiet := false) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		if not quiet:
			push_error("%s:%d %s" % [where, j.get_error_line(), j.get_error_message()])
		return null
	var re := RegEx.new()
	re.compile(_TOKEN)
	var ints: Array[bool] = []
	for m in re.search_all(text):
		var s := m.get_string()
		if s.begins_with("\""):
			continue
		ints.append(not ("." in s or "e" in s or "E" in s))
	var st := [0]
	return _retype(j.data, ints, st)


static func _retype(v: Variant, ints: Array[bool], st: Array) -> Variant:
	if v is Dictionary:
		var d: Dictionary = v
		for k in d.keys():
			d[k] = _retype(d[k], ints, st)
		return d
	if v is Array:
		var a: Array = v
		for i in a.size():
			a[i] = _retype(a[i], ints, st)
		return a
	if typeof(v) == TYPE_FLOAT:
		var i: int = st[0]
		st[0] = i + 1
		if i < ints.size() and ints[i]:
			return int(v)
	return v


## Atomic write (EdCommon.write_json, keeps <file>.bak). "" on success.
static func write(path: String, data: Variant) -> String:
	return EdCommon.write_json(path, data, " ")


## Text form that tells 1 from 1.0 (for comparisons and dirty checks).
static func key(v: Variant) -> String:
	return JSON.stringify(v, "", false)


static func same(a: Variant, b: Variant) -> bool:
	return key(a) == key(b)


## Replace dst's contents with src's, keeping dst's key order for keys both have (new keys go last).
static func assign(dst: Dictionary, src: Dictionary) -> void:
	for k in dst.keys():
		if not src.has(k):
			dst.erase(k)
	for k in src:
		dst[k] = src[k]


## Value at a key path (["gen", "name"]), or dflt.
static func get_at(root: Variant, path: Array, dflt: Variant = null) -> Variant:
	var cur: Variant = root
	for k in path:
		if cur is Dictionary and (cur as Dictionary).has(k):
			cur = cur[k]
		elif cur is Array and typeof(k) == TYPE_INT and int(k) >= 0 and int(k) < (cur as Array).size():
			cur = cur[k]
		else:
			return dflt
	return cur


## Set a value at a key path, creating dictionaries on the way.
static func set_at(root: Variant, path: Array, v: Variant) -> void:
	var cur: Variant = root
	for i in path.size() - 1:
		var k: Variant = path[i]
		if cur is Dictionary:
			if not (cur as Dictionary).has(k) or not (cur[k] is Dictionary or cur[k] is Array):
				cur[k] = {}
			cur = cur[k]
		elif cur is Array:
			cur = cur[k]
	cur[path[path.size() - 1]] = v


## JSON text of a value for a one-line field (strings quoted).
static func short(v: Variant) -> String:
	return JSON.stringify(v, "", false)


## [ok, value] for text typed into a field (no error spam; "null" parses to [true, null]).
static func try_parse(text: String) -> Array:
	var t := text.strip_edges()
	if t == "null":
		return [true, null]
	var v: Variant = parse(t, "", true)
	return [v != null, v]
