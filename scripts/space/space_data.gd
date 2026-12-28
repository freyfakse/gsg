class_name SpaceData
extends RefCounted
## Ship types, terrain and rule numbers for battles in space, read from
## data/space.json so they can be tuned without touching code. Besides the Order
## and the enemy, who also fight on the ground, it has sides of its own.

const PATH := "res://data/space.json"

var ships: Dictionary = {}
var terrain: Dictionary = {}
var fittings: Dictionary = {}
var rules: Dictionary = {}
## Who defends a ship against boarders, by side or, for the enemy, race: the
## unit types, and how many units there are to each point of crew.
var garrisons: Dictionary = {}
var garrison_size: Dictionary = {}
## Sides besides the Order and the enemy: id -> "name" and "colour".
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
		_cache.garrisons = d["garrisons"]
		_cache.garrison_size = d["garrison_size"]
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


## Every side with ships of its own, with the enemy last.
static func side_ids() -> Array:
	return (["order"] + load_default().sides.keys() + ["enemy"]).filter(func(side):
		return not load_default().ship_ids_for_side(side).is_empty())


## How big a type of ship is, such as "Cruiser class". Empty for alien ships,
## and for those whose name says it already.
func class_text(type: String) -> String:
	var size: String = ships[type].get("class", "")
	return "" if size == "" or String(ships[type]["name"]).to_lower().contains(size.to_lower()) else size + " class"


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
