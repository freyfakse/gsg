class_name CombatData
extends RefCounted
## Unit types, terrain types and rule numbers for battles, read from
## data/combat.json so they can be tuned without touching code.

const DEFAULT_PATH := "res://data/combat.json"
const WARGEAR_PATH := "res://data/wargear.json"

var terrain: Dictionary = {}
var units: Dictionary = {}
var sides: Dictionary = {}
var races: Dictionary = {}
var rules: Dictionary = {}
## Squad type -> {weapon id -> weapon}, besides the type's standard arms.
var weapons: Dictionary = {}
## Specialists that can be attached to a squad.
var specialists: Dictionary = {}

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
	var gear: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WARGEAR_PATH))
	cd.weapons = gear["weapons"]
	cd.specialists = gear["specialists"]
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


func weapons_for(type_id: String) -> Dictionary:
	return weapons.get(type_id, {})


func weapon(weapon_id: String) -> Dictionary:
	for type_id in weapons:
		if weapons[type_id].has(weapon_id):
			return weapons[type_id][weapon_id]
	return {}


## Warrior.Role of a specialist, or -1 if there is no such specialist.
func specialist_role(specialist_id: String) -> int:
	if not specialists.has(specialist_id):
		return -1
	return Warrior.Role[specialists[specialist_id]["role"]]


func team_of_side(side: String) -> String:
	return sides[side]["team"]


const FRIENDLY := Color(0.35, 0.65, 1.0)
## How far apart two colours must be, as red, green and blue from 0 to 1.
const TOO_ALIKE := 0.35

## The colours of the player's order while a campaign is open. Clear outside one,
## where the order's side has the colour from the data.
static var order_colour := Color.TRANSPARENT


func colour_of_side(side: String) -> Color:
	if side == "order" and order_colour != Color.TRANSPARENT:
		return order_colour
	return Color.html(sides[side]["colour"])


## The colour under a side's units and ships that tells friend from foe. The same
## as theirs, except for an order whose colours are too like the enemy's.
func ground_colour_of_side(side: String) -> Color:
	var own := colour_of_side(side)
	if side != "order":
		return own
	var foe := colour_of_side("enemy")
	var apart := Vector3(own.r - foe.r, own.g - foe.g, own.b - foe.b).length()
	return FRIENDLY if apart < TOO_ALIKE else own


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
