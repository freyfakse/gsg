class_name Ship
extends RefCounted
## A ship of the order's fleet. Ships move between worlds; cohorts only travel
## aboard them, loading and unloading where a ship is in orbit.

## Warriors a standard hull can carry: two regular cohorts, or the First Cohort.
const CAPACITY := 120
## Fittings a hull has room for. The same fitting can be taken more than once.
const SLOTS := 3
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
		"about": "Ship-killing torpedoes. No effect until space combat arrives.",
	},
	EXTRA_STOWAGE: {
		"name": "Extra stowage", "credits": 150, "materiel": 40, "months": 2,
		"about": "Room for 60 more warriors: one more regular cohort.",
	},
	DROP_PODS: {
		"name": "Drop pods", "credits": 250, "materiel": 60, "months": 2,
		"about": "In each battle, 3 squads from cohorts aboard can land anywhere on the map.",
	},
	STORMCRAFT_BAY: {
		"name": "Stormcraft bay", "credits": 400, "materiel": 120, "months": 3,
		"about": "A Stormcraft joins each battle fought by cohorts aboard. If it is shot down, the bay is lost with it.",
	},
}

const NAMES := [
	"Long Watch", "Ashen Vow", "Steadfast", "Unbowed", "Ember Tide",
	"Grey Wake", "Last Light", "Patience", "Far Herald", "Seventh Dawn",
	"Quiet Blade", "Cold Mercy", "Iron Answer", "Lantern", "Old Promise",
]

var id: int = 0
var name: String = ""
## Keys of FITTINGS, at most SLOTS of them.
var fittings: Array[String] = []
var capacity: int:
	get:
		return CAPACITY + STOWAGE_CAPACITY * fittings.count(EXTRA_STOWAGE)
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


func is_travelling() -> bool:
	return destination != ""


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
		"id": id, "name": name, "fittings": fittings, "location": location,
		"destination": destination, "months_to_arrive": months_to_arrive,
		"travel_total": travel_total, "route": route,
		"yard_months": yard_months, "refitting": refitting,
	}


static func from_dict(d: Dictionary) -> Ship:
	var s := Ship.new()
	s.id = int(d["id"])
	s.name = d["name"]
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
	return s
