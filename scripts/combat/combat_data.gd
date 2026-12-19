class_name CombatData
extends RefCounted
## Unit types, terrain types and rule numbers for battles, read from
## data/combat.json so they can be tuned without touching code.

const DEFAULT_PATH := "res://data/combat.json"

var terrain: Dictionary = {}
var units: Dictionary = {}
var sides: Dictionary = {}
var races: Dictionary = {}
var rules: Dictionary = {}

static var _cache: CombatData


static func load_default() -> CombatData:
	if _cache == null:
		_cache = load_from_file(DEFAULT_PATH)
	return _cache


static func load_from_file(path: String) -> CombatData:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var cd := CombatData.new()
	cd.terrain = d["terrain"]
	cd.units = d["units"]
	cd.sides = d["sides"]
	cd.races = d.get("races", {})
	cd.rules = d["rules"]
	return cd


func terrain_ids() -> Array:
	return terrain.keys()


func unit_ids() -> Array:
	return units.keys()


func unit_ids_for_side(side: String) -> Array[String]:
	var out: Array[String] = []
	for id in units:
		if units[id]["side"] == side:
			out.append(id)
	return out


func team_of_side(side: String) -> String:
	return sides[side]["team"]


func colour_of_side(side: String) -> Color:
	return Color.html(sides[side]["colour"])


func terrain_colour(id: String) -> Color:
	return Color.html(terrain[id]["colour"])


## Shape used to draw units of a type: from its race, square if unknown.
func unit_shape(type_id: String) -> String:
	var race: String = units[type_id].get("race", "")
	return races[race]["shape"] if races.has(race) else "square"


func race_name(type_id: String) -> String:
	var race: String = units[type_id].get("race", "")
	return races[race]["name"] if races.has(race) else ""


func rule(key: String) -> float:
	return float(rules[key])
