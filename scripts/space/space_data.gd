class_name SpaceData
extends RefCounted
## Ship types, terrain and rule numbers for battles in space, read from
## data/space.json so they can be tuned without touching code. Sides and their
## colours are those of ground battles.

const PATH := "res://data/space.json"

var ships: Dictionary = {}
var terrain: Dictionary = {}
var fittings: Dictionary = {}
var rules: Dictionary = {}

static var _cache: SpaceData


static func load_default() -> SpaceData:
	if _cache == null:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_cache = SpaceData.new()
		_cache.ships = d["ships"]
		_cache.terrain = d["terrain"]
		_cache.fittings = d["fittings"]
		_cache.rules = d["rules"]
	return _cache


func ship_ids_for_side(side: String) -> Array[String]:
	var out: Array[String] = []
	for id in ships:
		if ships[id]["side"] == side:
			out.append(id)
	return out


func rule(key: String) -> float:
	return float(rules[key])


static func team_of_side(side: String) -> String:
	return CombatData.load_default().team_of_side(side)


static func colour_of_side(side: String) -> Color:
	return CombatData.load_default().colour_of_side(side)


static func side_name(side: String) -> String:
	return CombatData.load_default().sides[side]["name"]
