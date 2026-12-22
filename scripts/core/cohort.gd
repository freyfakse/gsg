class_name Cohort
extends RefCounted
## A company-sized unit of the order. The First Cohort is double strength.

const REGULAR_CAPACITY := 60
const FIRST_CAPACITY := 120

var number: int = 1
var capacity: int = REGULAR_CAPACITY
var warriors: Array[Warrior] = []
## World id where the cohort stands, when it is not aboard a ship.
var location: String = ""
## Id of the ship carrying the cohort, or 0 when it is on the ground.
var ship_id: int = 0
## Planned squads: SquadDesign id -> how many. Empty means no plan.
var makeup: Dictionary = {}
## Weapon sets the cohort owns: weapon id -> how many squads it can arm.
var equipment: Dictionary = {}


static func create(cohort_number: int, world_id: String) -> Cohort:
	var c := Cohort.new()
	c.number = cohort_number
	c.capacity = FIRST_CAPACITY if cohort_number == 1 else REGULAR_CAPACITY
	c.location = world_id
	return c


func display_name() -> String:
	return "%s Cohort" % ordinal(number)


func strength() -> int:
	return warriors.size()


func fit_strength() -> int:
	var n := 0
	for w in warriors:
		if w.is_fit():
			n += 1
	return n


func free_places() -> int:
	return capacity - warriors.size()


func planned_squads() -> int:
	var n := 0
	for id in makeup:
		n += makeup[id]
	return n


func is_aboard() -> bool:
	return ship_id != 0


func count_role(role: Warrior.Role) -> int:
	var n := 0
	for w in warriors:
		if w.role == role and w.is_fit():
			n += 1
	return n


static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]


func to_dict() -> Dictionary:
	var ws: Array = []
	for w in warriors:
		ws.append(w.to_dict())
	return {
		"number": number, "capacity": capacity, "location": location,
		"ship_id": ship_id, "warriors": ws, "makeup": makeup, "equipment": equipment,
	}


static func from_dict(d: Dictionary) -> Cohort:
	var c := Cohort.new()
	c.number = int(d["number"])
	c.capacity = int(d["capacity"])
	c.location = d["location"]
	c.ship_id = int(d.get("ship_id", 0))
	# JSON turns whole numbers into floats and number keys into text.
	for id in d.get("makeup", {}):
		c.makeup[int(id)] = int(d["makeup"][id])
	for id in d.get("equipment", {}):
		c.equipment[id] = int(d["equipment"][id])
	for wd in d["warriors"]:
		c.warriors.append(Warrior.from_dict(wd))
	return c
