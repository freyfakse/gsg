class_name Ship
extends RefCounted
## A ship of the order's fleet. Ships move between worlds; cohorts only travel
## aboard them, loading and unloading where a ship is in orbit.

## Saves know the frigate and the Commandery by their old names.
const FRIGATE := "corvette"
const CRUISER := "cruiser"
const CAPITAL := "capital"
## The types of ship. "capacity" is in warriors: a regular cohort is 60, the
## First Cohort 120. "slots" is how many fittings it has room for; the same
## fitting can be taken more than once. "speed" is that of its own drive, which
## counts on lanes without gates. "length" is how long it is drawn, next to a
## cruiser.
const HULLS := {
	FRIGATE: {
		"name": "Frigate", "credits": 300, "materiel": 50, "months": 3,
		"capacity": 60, "slots": 1, "speed": 2.0, "length": 0.75,
		"about": "Small and quick. Crosses drive lanes in half the time, but has no room for the First Cohort.",
	},
	CRUISER: {
		"name": "Cruiser", "credits": 600, "materiel": 100, "months": 6,
		"capacity": 120, "slots": 3, "speed": 1.0, "length": 1.0,
		"about": "The order's workhorse, for two regular cohorts or the First Cohort.",
	},
	CAPITAL: {
		"name": "Commandery", "credits": 1400, "materiel": 260, "months": 12,
		"capacity": 240, "slots": 5, "speed": 0.7, "length": 1.35,
		"about": "The order's battleship. Carries four regular cohorts and the most fittings, but is slow on drive lanes.",
	},
}
## Extra warriors each stowage bay carries: one regular cohort.
const STOWAGE_CAPACITY := 60
## Squads each drop pod bay can land anywhere on the battle map, per battle.
const PODS_PER_BAY := 3

const TORPEDO_TUBES := "torpedo_tubes"
const EXTRA_STOWAGE := "extra_stowage"
const DROP_PODS := "drop_pods"
const STORMCRAFT_BAY := "stormcraft_bay"
## What each fitting adds to the price and building time of a ship.
const FITTINGS := {
	TORPEDO_TUBES: {
		"name": "Torpedo tubes", "credits": 200, "materiel": 60, "months": 2,
		"about": "Ship-killing torpedoes, for battles in orbit.",
	},
	EXTRA_STOWAGE: {
		"name": "Extra stowage", "credits": 150, "materiel": 40, "months": 2,
		"about": "Room for 60 more warriors: one more regular cohort.",
	},
	DROP_PODS: {
		"name": "Drop pods", "credits": 250, "materiel": 60, "months": 2,
		"about": "In each battle, 3 squads from cohorts aboard can land anywhere on the map, or board a ship from further away.",
	},
	STORMCRAFT_BAY: {
		"name": "Stormcraft bay", "credits": 400, "materiel": 120, "months": 3,
		"about": "A Stormcraft joins each battle fought by cohorts aboard. If it is shot down, the bay is lost with it.",
	},
}

var id: int = 0
var name: String = ""
## Key of HULLS.
var hull: String = CRUISER
## Keys of FITTINGS, at most slots() of them.
var fittings: Array[String] = []
var capacity: int:
	get:
		return capacity_of(hull, fittings)
## World id where the ship is in orbit, or where its route starts while travelling.
var location: String = ""
var destination: String = ""
## Worlds it passes on its journey, from `location` to `destination`. A ship
## turned round between two worlds counts as having come from the far one.
var route: Array[String] = []
var months_to_arrive: int = 0
## Total months of the current journey, for drawing progress on the map.
var travel_total: int = 0
## Months until the ship leaves the yard, while it is in Order.shipyard.
var yard_months: int = 0
## In the yard to change its fittings, rather than being built.
var refitting: bool = false
## In the yard for repairs.
var repairing: bool = false
## Share of its hull that is sound, above 0 and up to 1.
var condition: float = 1.0
## The world it last came from, where it falls back to.
var came_from: String = ""


static func capacity_of(hull_id: String, fitted: Array[String]) -> int:
	return HULLS[hull_id]["capacity"] + STOWAGE_CAPACITY * fitted.count(EXTRA_STOWAGE)


func hull_name() -> String:
	return HULLS[hull]["name"]


func slots() -> int:
	return HULLS[hull]["slots"]


func speed() -> float:
	return HULLS[hull]["speed"]


func is_travelling() -> bool:
	return destination != ""


func is_damaged() -> bool:
	return condition < 0.995


## Months of the route already behind it.
func months_travelled() -> int:
	return travel_total - months_to_arrive


## Squads the ship can land by drop pod in one battle.
func drop_pods() -> int:
	return PODS_PER_BAY * fittings.count(DROP_PODS)


func stormcraft() -> int:
	return fittings.count(STORMCRAFT_BAY)


func fittings_text() -> String:
	return describe(fittings)


static func describe(list: Array[String]) -> String:
	var parts: Array[String] = []
	for id in FITTINGS:
		var n := list.count(id)
		if n > 0:
			parts.append(FITTINGS[id]["name"] + (" ×%d" % n if n > 1 else ""))
	return ", ".join(parts) if not parts.is_empty() else "No fittings"


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "hull": hull, "fittings": fittings, "location": location,
		"destination": destination, "months_to_arrive": months_to_arrive,
		"travel_total": travel_total, "route": route,
		"yard_months": yard_months, "refitting": refitting,
		"repairing": repairing, "condition": condition, "came_from": came_from,
	}


static func from_dict(d: Dictionary) -> Ship:
	var s := Ship.new()
	s.id = int(d["id"])
	s.name = d["name"]
	if HULLS.has(d.get("hull", "")):
		s.hull = d["hull"]
	for f in d.get("fittings", []):
		if FITTINGS.has(f):
			s.fittings.append(f)
	s.location = d["location"]
	s.destination = d["destination"]
	s.months_to_arrive = int(d["months_to_arrive"])
	s.travel_total = int(d["travel_total"])
	s.route.assign(d.get("route", []))
	s.yard_months = int(d.get("yard_months", 0))
	s.refitting = bool(d.get("refitting", false))
	s.repairing = bool(d.get("repairing", false))
	s.condition = float(d.get("condition", 1.0))
	s.came_from = d.get("came_from", "")
	return s
