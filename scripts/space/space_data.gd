class_name SpaceData
extends RefCounted
## Ship types, terrain and rule numbers for battles in space, read from
## data/space.json so they can be tuned without touching code. It has the
## sides of ground battles, and those that only have ships.

const PATH := "res://data/space.json"

var ships: Dictionary = {}
var terrain: Dictionary = {}
var fittings: Dictionary = {}
var rules: Dictionary = {}
## Human sides without an army: id -> "name" and "colour".
var sides: Dictionary = {}

static var _cache: SpaceData


static func load_default() -> SpaceData:
	if _cache == null:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_cache = SpaceData.new()
		_cache.ships = d["ships"]
		_cache.terrain = d["terrain"]
		_cache.fittings = d["fittings"]
		_cache.rules = d["rules"]
		_cache.sides = d["sides"]
	return _cache


func ship_ids_for_side(side: String) -> Array[String]:
	var out: Array[String] = []
	for id in ships:
		if ships[id]["side"] == side:
			out.append(id)
	return out


func rule(key: String) -> float:
	return float(rules[key])


## Every side there is, with the enemy last.
static func side_ids() -> Array:
	var out := CombatData.load_default().sides.keys()
	out.erase("enemy")
	return out + load_default().sides.keys() + ["enemy"]


## The team a side fights for unless told otherwise.
static func team_of_side(side: String) -> String:
	if load_default().sides.has(side):
		return Battle.TEAM_PLAYER
	return CombatData.load_default().team_of_side(side)


static func colour_of_side(side: String) -> Color:
	if load_default().sides.has(side):
		return Color.html(load_default().sides[side]["colour"])
	return CombatData.load_default().colour_of_side(side)


static func side_name(side: String) -> String:
	if load_default().sides.has(side):
		return load_default().sides[side]["name"]
	return CombatData.load_default().sides[side]["name"]
