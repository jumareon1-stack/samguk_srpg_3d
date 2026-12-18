class_name BattleGrid
extends RefCounted
## Grid data and pathfinding for a battle map. Pure logic, no nodes, so it can be tested headless.
## Cells are Vector2i(col, row); row 0 is the far (north) side. The centre of a tile in world space is
## (col + 0.5, h, row + 0.5) * tile_size + origin.

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const TERRAIN_PATH := "res://data/terrain_types.json"
const KINDS_PATH := "res://data/structure_kinds.json"
const EDGE_YAW := {"N": 0.0, "W": PI / 2, "S": PI, "E": -PI / 2}

var cols := 0
var rows := 0
var tile_size := 1.0
var origin := Vector3.ZERO
## tiles[row][col] = {type, ground_h, h (where units stand), pass, cost, defense, structures: [indices]}
var tiles: Array = []
var terrain_types: Dictionary = {}    # 1단계 필드 규칙
var structure_kinds: Dictionary = {}  # 2단계 구조물 종류
var structures: Array = []            # 2단계 배치
var backdrop := ""                    # 3단계 배경 프리셋 이름
var units: Array = []
var map_name := ""
var objective := ""
## closed gates: cell -> {hp, max, index (into structures), name}. Attacked like a unit; when broken
## the cell opens (open_gate).
var gates: Dictionary = {}
## map rules: turn_limit (0 = none), gate_bonus (turns added per broken gate)
var rules: Dictionary = {}
## optional start view: {focus: [col, row], zoom}
var camera: Dictionary = {}
## regional building style for the whole map (see MapLayers.styled)
var region := ""
## the part of the map in play; units cannot leave it. Events widen it ("reveal").
var active := Rect2i()
## {"chunk": 16, "radius": 44}: render only chunks near the camera (huge fields)
var streaming: Dictionary = {}
## scripted events: [{trigger: [c0, r0, c1, r1] | turn: N, reveal?: [c0, r0, c1, r1], spawn?: [unit ids], message?}] — trigger = 아군이 그 칸에 들어설 때, turn = 그 턴이 시작될 때 (예정된 증원)
var events: Array = []
## built walkways drawn over the ground: [{kind: "zhandao", cells: [[c, r], ...]}] (잔도 planks + railings)
var paths: Array = []


static func read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("json not found: %s" % path)
		return null
	return JSON.parse_string(f.get_as_text())


## Loads a map (field + structures + backdrop) and merges the rules into one tile table:
## pass = terrain pass AND no blocking structure; a bridge makes an impassable tile walkable.
static func load_map(path: String) -> BattleGrid:
	var data: Variant = read_json(path)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("map json invalid: %s" % path)
		return null
	return from_data(data)


## 이미 읽은 맵 자료로 만든다 (계책이 덧씌운 자료: scripts/battle_plan.gd)
static func from_data(data: Dictionary) -> BattleGrid:
	var g := BattleGrid.new()
	g.terrain_types = read_json(TERRAIN_PATH)
	g.structure_kinds = read_json(KINDS_PATH)
	g.map_name = String(data.get("name", ""))
	g.cols = int(data["cols"])
	g.rows = int(data["rows"])
	g.tile_size = float(data.get("tile_size", 1.0))
	var o: Array = data.get("origin", [0, 0, 0])
	g.origin = Vector3(o[0], o[1], o[2])
	var legend: Dictionary = data["field"]["legend"]
	var ascii: Array = data["field"]["rows"]
	for r in g.rows:
		var row := []
		for c in g.cols:
			var lg: Array = legend[String(ascii[r])[c]]
			var t: Dictionary = g.terrain_types[lg[0]]
			# a terrain's fixed render height (water surface, low rubble) applies near the ground only:
			# the same terrain placed high on a mountain keeps the map's height
			var gh := float(t["ground_h"]) if t.has("ground_h") and float(lg[1]) <= 0.5 else float(lg[1])
			row.append({"type": lg[0], "ground_h": gh, "h": float(lg[1]), "pass": bool(t["pass"]),
				"cost": int(t["cost"]), "defense": float(t.get("defense", 0.0)), "structures": []})
		g.tiles.append(row)
	g.structures = data.get("structures", [])
	for i in g.structures.size():
		var s: Dictionary = g.structures[i]
		var k: Dictionary = g.structure_kinds[s["kind"]]
		var fp := footprint(k, s)
		for dy in fp.y:
			for dx in fp.x:
				var tl: Dictionary = g.tiles[int(s["cell"][1]) + dy][int(s["cell"][0]) + dx]
				tl["structures"].append(i)
				if k.get("blocks", false):
					tl["pass"] = false
				if k.get("bridge", false) or k.get("passage", false):
					tl["pass"] = true
					tl["cost"] = int(k.get("cost", 1))
				if k.has("stand_h"):
					tl["h"] = float(k["stand_h"])
				if k.get("deck", false):
					tl["deck"] = true
				if k.has("defense"):
					tl["defense"] = float(k["defense"])
				if k.has("range_bonus"):
					tl["range_bonus"] = int(k["range_bonus"])
				if s.get("flammable", k.get("flammable", false)):
					tl["flammable"] = i
				if k.get("oneway", false):
					tl["exit"] = EXIT_DIR[String(s.get("exit", "S"))]
	for i in g.structures.size():
		var s: Dictionary = g.structures[i]
		var k: Dictionary = g.structure_kinds[s["kind"]]
		if k.has("gate_hp"):
			# one shared entry for every cell of the gate (2-tile gates take damage as one)
			var hp := int(s.get("hp", k["gate_hp"]))
			var fp := footprint(k, s)
			var entry := {"hp": hp, "max": hp, "index": i, "name": String(s.get("label", k["name"])), "cells": []}
			for dy in fp.y:
				for dx in fp.x:
					var cc := Vector2i(int(s["cell"][0]) + dx, int(s["cell"][1]) + dy)
					entry["cells"].append(cc)
					g.gates[cc] = entry
	g.rules = data.get("rules", {})
	g.camera = data.get("camera", {})
	g.region = String(data.get("region", ""))
	g.streaming = data.get("streaming", {})
	g.events = data.get("events", [])
	g.paths = data.get("paths", [])
	var ar: Array = data.get("active", [0, 0, g.cols - 1, g.rows - 1])
	g.active = Rect2i(int(ar[0]), int(ar[1]), int(ar[2]) - int(ar[0]) + 1, int(ar[3]) - int(ar[1]) + 1)
	g.backdrop = String(data.get("backdrop", ""))
	g.units = data.get("units", [])
	g.objective = String(data.get("objective", ""))
	return g


## Cells covered by a structure: kind "size" [w, h] (default 1x1), swapped when placed at rot 90/270.
## The structure's "cell" is the covered cell with the smallest col/row.
static func footprint(k: Dictionary, s: Dictionary) -> Vector2i:
	var sz: Array = k.get("size", [1, 1])
	var fp := Vector2i(int(sz[0]), int(sz[1]))
	if int(round(float(s.get("rot", 0.0)) / 90.0)) % 2 != 0:
		fp = Vector2i(fp.y, fp.x)
	return fp


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows


func tile(c: Vector2i) -> Dictionary:
	return tiles[c.y][c.x]


func height(c: Vector2i) -> float:
	return float(tile(c)["h"]) if in_bounds(c) else 0.0


func passable(c: Vector2i) -> bool:
	return in_bounds(c) and active.has_point(c) and bool(tile(c)["pass"])


func cost(c: Vector2i) -> int:
	return int(tile(c)["cost"])


func defense(c: Vector2i) -> float:
	return float(tile(c)["defense"])


func world_pos(c: Vector2i) -> Vector3:
	return origin + Vector3((c.x + 0.5) * tile_size, height(c), (c.y + 0.5) * tile_size)


func world_to_cell(p: Vector3) -> Vector2i:
	var q := (p - origin) / tile_size
	return Vector2i(int(floor(q.x)), int(floor(q.z)))


## Opens a broken gate: walkable at ground level, gate-house defense.
func open_gate(c: Vector2i) -> void:
	var cells: Array = gates[c]["cells"] if gates.has(c) else [c]
	for cc in cells:
		var tl: Dictionary = tile(cc)
		tl["pass"] = true
		tl["cost"] = 1
		tl["h"] = float(tl["ground_h"])
		tl["defense"] = 0.3
		gates.erase(cc)


## Largest height step a unit can take between neighbouring cells (hills are fine; a city wall
## needs stairs).
const CLIMB := 0.65


const EXIT_DIR := {"N": Vector2i(0, -1), "S": Vector2i(0, 1), "E": Vector2i(1, 0), "W": Vector2i(-1, 0)}


## Height rule, plus one-way posterns: a tile with "exit" can only be entered and left moving
## in that direction (out of the city), never back in.
func can_step(a: Vector2i, b: Vector2i) -> bool:
	var ta: Dictionary = tile(a)
	var tb: Dictionary = tile(b)
	if absf(height(a) - height(b)) > CLIMB and not _boards(ta, tb) and not _boards(tb, ta):
		return false
	if tb.has("exit") and b - a != tb["exit"]:
		return false
	if ta.has("exit") and b - a != ta["exit"]:
		return false
	return true


## 열린 물에서 배로 오르기: 갑판이 높아도 된다. 물 칸에는 도하(swim)하는 병종만 들어가므로(move_cost) 여기서 병종은 따지지 않는다.
static func _boards(water: Dictionary, ship: Dictionary) -> bool:
	return ship.has("deck") and String(water["type"]) in ["river", "sea", "moat"] and (water["structures"] as Array).is_empty()


func range_bonus(c: Vector2i) -> int:
	# towers give it per structure; high ground (동산 마루, 대지) per terrain type
	return int(tile(c).get("range_bonus", terrain_types[tile(c)["type"]].get("range_bonus", 0)))


static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Dijkstra over move costs. `blocked` cells (enemy units) cannot be entered or passed through;
## Friendly units can be passed through; filter stop cells with `destinations`.
## Returns {cell: {"cost": int, "prev": Vector2i}} including the start cell.
## cost_fn(cell) -> int: per-unit move cost (troop terrain, abilities, traits), -1 = can't enter.
func reachable(start: Vector2i, move: int, blocked: Dictionary = {}, cost_fn := Callable()) -> Dictionary:
	var best := {start: {"cost": 0, "prev": start}}
	var open: Array[Vector2i] = [start]
	while not open.is_empty():
		# small grids: linear pick of the cheapest open cell is fine
		var bi := 0
		for i in range(1, open.size()):
			if best[open[i]]["cost"] < best[open[bi]]["cost"]:
				bi = i
		var cur: Vector2i = open[bi]
		open.remove_at(bi)
		for d in DIRS:
			var n := cur + d
			var cn := (int(cost_fn.call(n)) if passable(n) or in_bounds(n) else -1) if cost_fn.is_valid() else (cost(n) if passable(n) else -1)
			if cn < 0 or blocked.has(n) or not can_step(cur, n):
				continue
			var nc: int = best[cur]["cost"] + cn
			if nc > move:
				continue
			if not best.has(n) or nc < best[n]["cost"]:
				best[n] = {"cost": nc, "prev": cur}
				open.append(n)
	return best


## Cells of a `reachable` result a unit may stop on (not on another unit, except its own start).
static func destinations(reach: Dictionary, start: Vector2i, occupied: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in reach.keys():
		if c == start or not occupied.has(c):
			out.append(c)
	return out


## Path from the start of a `reachable` result to `goal`, start excluded.
func path_to(reach: Dictionary, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not reach.has(goal):
		return path
	var c := goal
	while reach[c]["prev"] != c:
		path.push_front(c)
		c = reach[c]["prev"]
	return path
