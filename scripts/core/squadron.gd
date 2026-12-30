class_name Squadron
extends RefCounted
## Ships of the Concord Navy that travel and fight together. See Navy for what
## makes them go where they go.

var id: String = ""
var name: String = ""
## World it is based at, where it is repaired.
var base: String = ""
## The types of ships it should have, biggest first.
var establishment: Array[String] = []
## It only goes where a threat is at least this big.
var from_threat: float = 0.0

## The ships it has: [{"type": key into SpaceData.ships, "name", "hull"}].
var ships: Array[Dictionary] = []
## World it is at, or left last.
var location: String = ""
## World at the end of the lane it is on, or "".
var next_stop: String = ""
var months_left: int = 0
## Length of that lane.
var lane_months: int = 0
## World it means to reach, or "" for none in particular.
var goal: String = ""
## Whether the order called it there.
var called := false
## Under repair, or on its way to be.
var refitting := false
## Months spent building the next ship it lacks.
var yard_months: int = 0


func is_travelling() -> bool:
	return next_stop != ""


func is_at(world_id: String) -> bool:
	return location == world_id and not is_travelling()


## At a world and fit to fight there.
func holds(world_id: String) -> bool:
	return is_at(world_id) and not refitting and not ships.is_empty()


## Types of the ships it has lost and not yet had replaced, smallest first.
func missing() -> Array[String]:
	var out := establishment.duplicate()
	for entry in ships:
		out.erase(entry["type"])
	out.reverse()
	return out


func max_hull(entry: Dictionary) -> int:
	return int(SpaceData.load_default().ships[entry["type"]]["hull"])


## How much of its hulls is left, 0 to 1.
func condition() -> float:
	var whole := 0.0
	for type in establishment:
		whole += float(SpaceData.load_default().ships[type]["hull"])
	var left := 0.0
	for entry in ships:
		left += entry["hull"]
	return left / whole


func to_dict() -> Dictionary:
	return {
		"id": id, "ships": ships, "location": location, "next_stop": next_stop, "months_left": months_left,
		"lane_months": lane_months, "goal": goal, "called": called, "refitting": refitting, "yard_months": yard_months,
	}


func load_state(d: Dictionary) -> void:
	ships.clear()
	for entry in d["ships"]:
		if SpaceData.load_default().ships.has(entry["type"]):
			ships.append({"type": entry["type"], "name": entry["name"], "hull": int(entry["hull"])})
	location = d["location"]
	next_stop = d["next_stop"]
	months_left = int(d["months_left"])
	lane_months = int(d["lane_months"])
	goal = d["goal"]
	called = bool(d["called"])
	refitting = bool(d["refitting"])
	yard_months = int(d["yard_months"])
