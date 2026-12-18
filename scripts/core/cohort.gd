class_name Cohort
extends RefCounted
## A company-sized unit of the order. The First Cohort is double strength.

const REGULAR_CAPACITY := 60
const FIRST_CAPACITY := 120

var number: int = 1
var capacity: int = REGULAR_CAPACITY
var warriors: Array[Warrior] = []
## World id where the cohort is, or where it left from while travelling.
var location: String = ""
var destination: String = ""
var months_to_arrive: int = 0
## Total months of the current journey, for drawing progress on the map.
var travel_total: int = 0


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


func is_travelling() -> bool:
	return destination != ""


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
		"destination": destination, "months_to_arrive": months_to_arrive,
		"travel_total": travel_total, "warriors": ws,
	}


static func from_dict(d: Dictionary) -> Cohort:
	var c := Cohort.new()
	c.number = int(d["number"])
	c.capacity = int(d["capacity"])
	c.location = d["location"]
	c.destination = d["destination"]
	c.months_to_arrive = int(d["months_to_arrive"])
	c.travel_total = int(d["travel_total"])
	for wd in d["warriors"]:
		c.warriors.append(Warrior.from_dict(wd))
	return c
