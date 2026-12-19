class_name Ship
extends RefCounted
## A ship of the order's fleet. Ships move between worlds; cohorts only travel
## aboard them, loading and unloading where a ship is in orbit.

## Warriors a ship can carry: two regular cohorts, or the First Cohort.
const CAPACITY := 120

const NAMES := [
	"Long Watch", "Ashen Vow", "Steadfast", "Unbowed", "Ember Tide",
	"Grey Wake", "Last Light", "Patience", "Far Herald", "Seventh Dawn",
	"Quiet Blade", "Cold Mercy", "Iron Answer", "Lantern", "Old Promise",
]

var id: int = 0
var name: String = ""
var capacity: int = CAPACITY
## World id where the ship is in orbit, or where it left from while travelling.
var location: String = ""
var destination: String = ""
var months_to_arrive: int = 0
## Total months of the current journey, for drawing progress on the map.
var travel_total: int = 0


func is_travelling() -> bool:
	return destination != ""


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "capacity": capacity, "location": location,
		"destination": destination, "months_to_arrive": months_to_arrive,
		"travel_total": travel_total,
	}


static func from_dict(d: Dictionary) -> Ship:
	var s := Ship.new()
	s.id = int(d["id"])
	s.name = d["name"]
	s.capacity = int(d["capacity"])
	s.location = d["location"]
	s.destination = d["destination"]
	s.months_to_arrive = int(d["months_to_arrive"])
	s.travel_total = int(d["travel_total"])
	return s
