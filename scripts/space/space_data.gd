class_name SpaceData
extends RefCounted
## Ship types, terrain and rule numbers for battles in space, read from
## data/space.json so they can be tuned without touching code. Besides the Order
## and the enemy, who also fight on the ground, it has sides of its own.

const PATH := "res://data/space.json"

var ships: Dictionary = {}
var terrain: Dictionary = {}
var fittings: Dictionary = {}
## Guns on the ground that fire into orbit, laid out like ships.
var batteries: Dictionary = {}
## Kind of threat -> the fleet it has over a world at each level it grows to,
## and the threat at which each level begins.
var threat_fleets: Dictionary = {}
var threat_levels: Array = []
## What the Navy pays for a captured ship: credits by size, times how much it
## wants a ship of that side.
var bounties: Dictionary = {}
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
		_cache.batteries = d["batteries"]
		_cache.threat_fleets = d["threat_fleets"]
		_cache.threat_levels = d["threat_levels"]
		_cache.bounties = d["bounties"]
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


## Credits the Navy pays for a captured ship, whatever state it is in.
func bounty(type: String) -> int:
	return roundi(bounties["size"].get(ships[type].get("class", ""), 0) * bounties["interest"].get(ships[type]["side"], 1.0))


## The level a threat has grown to, from 1.
func threat_level(threat: float) -> int:
	return maxi(1, threat_levels.filter(func(from): return threat >= from).size())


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


static func ground_colour_of_side(side: String) -> Color:
	return colour_of_side(side) if load_default().sides.has(side) else CombatData.load_default().ground_colour_of_side(side)


static func side_name(side: String) -> String:
	if load_default().sides.has(side):
		return load_default().sides[side]["name"]
	return CombatData.load_default().sides[side]["name"]
