class_name Hq
extends RefCounted
## The order's headquarters: rooms in the slots of a cutaway view.
##
## A homeworld order has one section, dug ever deeper into the rock. A
## fleet-based one has a hull per section: its hearthship, and whatever is
## docked beside it. Rooms only help their neighbours in the same section.

const HALL := "hall"
const QUARTERS := "quarters"
const BONDING := "bonding"
const VAULT := "vault"
const TRAINING := "training"
const FORGE := "forge"
const SHIPYARD := "shipyard"
const INFIRMARY := "infirmary"
const COUNTING := "counting"

const MAX_LEVEL := 3
## What each room does. "output" is per level, and "unit" says of what. Each
## neighbour listed in "beside" adds "bonus" to it. Upkeep is per level too.
const ROOMS := {
	HALL: {
		"name": "Great hall", "about": "Where the order is ruled from. Its crews dig, repair, build and upgrade.",
		"output": 2, "unit": "%d work crews", "beside": [], "bonus": 0,
		"credits": 300, "materiel": 50, "months": 4, "upkeep": 0,
	},
	QUARTERS: {
		"name": "Quarters", "about": "Berths for the order's warriors. Every cohort needs its own.",
		"output": 60, "unit": "%d berths", "beside": [], "bonus": 0,
		"credits": 200, "materiel": 30, "months": 3, "upkeep": 4,
	},
	BONDING: {
		"name": "Bonding chamber", "about": "Where candidates take the Vael. Nobody can be bonded without one.",
		"output": 3, "unit": "%d bondings a month", "beside": [INFIRMARY], "bonus": 1,
		"credits": 250, "materiel": 30, "months": 3, "upkeep": 6,
	},
	VAULT: {
		"name": "Vael vault", "about": "Grows Vael cultures beside those the Strainkeepers draw from the living.",
		"output": 6, "unit": "%d cultures a year", "beside": [BONDING], "bonus": 2,
		"credits": 200, "materiel": 40, "months": 3, "upkeep": 6,
	},
	TRAINING: {
		"name": "Training ground", "about": "Where novices become warriors. Nobody is bonded without a place here.",
		"output": 12, "unit": "%d novices", "beside": [QUARTERS], "bonus": 3,
		"credits": 150, "materiel": 20, "months": 2, "upkeep": 5,
	},
	FORGE: {
		"name": "Forge", "about": "Makes the materiel that weapons, ships and rooms are built from.",
		"output": 8, "unit": "%d materiel a month", "beside": [FORGE, SHIPYARD], "bonus": 3,
		"credits": 200, "materiel": 30, "months": 3, "upkeep": 6,
	},
	SHIPYARD: {
		"name": "Shipyard", "about": "Builds, refits and repairs ships, one at a time for each level.",
		"output": 1, "unit": "yard space for %d", "beside": [], "bonus": 0,
		"credits": 300, "materiel": 60, "months": 4, "upkeep": 8,
	},
	INFIRMARY: {
		"name": "Infirmary", "about": "The wounded of cohorts at home recover twice as fast.",
		"output": 8, "unit": "%d patients", "beside": [QUARTERS], "bonus": 3,
		"credits": 150, "materiel": 20, "months": 2, "upkeep": 5,
	},
	COUNTING: {
		"name": "Counting house", "about": "Clerks who see to it that what the Concord owes is paid.",
		"output": 35, "unit": "%d credits a month", "beside": [HALL], "bonus": 15,
		"credits": 150, "materiel": 10, "months": 2, "upkeep": 3,
	},
}

const GROUND_COLS := 6
## Digging costs more the deeper it goes, and deep rooms cost more to keep.
const DIG_CREDITS := 50
const DIG_CREDITS_PER_LEVEL := 30
const DEPTH_UPKEEP := 1
## Clearing a wrecked slot aboard a ship.
const CLEAR_COST := {"credits": 60, "materiel": 15, "months": 2}
const HULL_UPKEEP := 12
## Hulls that can be docked. "wrecked" is how many of their slots need clearing.
const HULLS := {
	"derelict": {
		"name": "Old freighter", "about": "Cheap and soon here, but most of it is wrecked.",
		"cols": 4, "rows": 2, "wrecked": 6, "credits": 300, "materiel": 30, "months": 2,
	},
	"new": {
		"name": "New hull", "about": "Built for the purpose, with every slot ready for a room.",
		"cols": 4, "rows": 2, "wrecked": 0, "credits": 800, "materiel": 120, "months": 6,
	},
}
## Each hull already docked makes the next this much dearer.
const HULL_PRICE_GROWTH := 0.25

const SOLID := "solid"  # rock, or a wrecked part of a ship
const OPEN := "open"
const ROOM := "room"

var is_fleet := false
## [{"name", "cols", "rows", "slots": [slot], "arrives": months}], slots row by
## row. A slot is {"state", "room", "level", "work", "months", "whole"}:
## "work" is a room's id while that room is being built or upgraded, SOLID
## while the slot is being cleared, or "". "whole" is how long that takes.
var sections: Array[Dictionary] = []
## Bondings done this month.
var bonded: int = 0


# --- Making one --------------------------------------------------------------

static func founded(fleet: bool, ship_name := "") -> Hq:
	var hq := Hq.new()
	hq.is_fleet = fleet
	hq._add_section(ship_name if fleet else "", 5 if fleet else GROUND_COLS, 2)
	for col in [1, 4]:
		hq.slot(0, col, 0)["state"] = OPEN
	hq._put(0, 2, 0, HALL, 1)
	hq._put(0, 3, 0, QUARTERS, 1)
	return hq


## The seat of an order that has stood for a long time.
static func established(fleet: bool, berths_needed: int, ship_name := "") -> Hq:
	var hq := Hq.new()
	hq.is_fleet = fleet
	var rooms := [BONDING, INFIRMARY, HALL, COUNTING, COUNTING, FORGE, BONDING, VAULT, TRAINING, TRAINING, SHIPYARD]
	for i in ceili((berths_needed + 60) / 180.0):
		rooms.append(QUARTERS)
	var cols := 5 if fleet else GROUND_COLS
	hq._add_section(ship_name if fleet else "", cols, 1 + ceili(rooms.size() / float(cols)))
	for i in rooms.size():
		hq._put(0, i % cols, floori(i / float(cols)), rooms[i], 1 if rooms[i] in [VAULT, FORGE] else MAX_LEVEL)
	return hq


func _add_section(section_name: String, cols: int, rows: int) -> Dictionary:
	var s := {"name": section_name, "cols": cols, "rows": 0, "slots": [], "arrives": 0}
	sections.append(s)
	for i in rows:
		_add_row(s)
	return s


func _add_row(s: Dictionary) -> void:
	for i in s["cols"]:
		s["slots"].append({"state": SOLID, "room": "", "level": 0, "work": "", "months": 0, "whole": 0})
	s["rows"] += 1


func _put(section: int, col: int, row: int, room: String, level: int) -> void:
	var s := slot(section, col, row)
	s["state"] = ROOM
	s["room"] = room
	s["level"] = level


# --- Looking around ----------------------------------------------------------

## The slot at a place, or an empty dictionary if there is none.
func slot(section: int, col: int, row: int) -> Dictionary:
	if section < 0 or section >= sections.size():
		return {}
	var s := sections[section]
	if col < 0 or row < 0 or col >= s["cols"] or row >= s["rows"]:
		return {}
	return s["slots"][row * s["cols"] + col]


func neighbours(section: int, col: int, row: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n := slot(section, col + d.x, row + d.y)
		if not n.is_empty():
			out.append(n)
	return out


## Calls `visit` with the section, column, row and slot of every finished room.
func _each_room(visit: Callable) -> void:
	for i in sections.size():
		for at in sections[i]["slots"].size():
			var s: Dictionary = sections[i]["slots"][at]
			if s["state"] == ROOM and s["level"] > 0:
				var cols: int = sections[i]["cols"]
				visit.call(i, at % cols, floori(at / float(cols)), s)


## How many of its neighbours help a room of this kind here.
func helpers(section: int, col: int, row: int, room: String) -> int:
	return neighbours(section, col, row).filter(func(n):
		return n["state"] == ROOM and n["level"] > 0 and ROOMS[room]["beside"].has(n["room"])).size()


## What a room of this kind and level gives here.
func room_output(section: int, col: int, row: int, room: String, level: int) -> int:
	return ROOMS[room]["output"] * level + ROOMS[room]["bonus"] * helpers(section, col, row, room)


## What all rooms of a kind give together.
func output(room: String) -> int:
	var total := [0]
	_each_room(func(i, col, row, s):
		if s["room"] == room:
			total[0] += room_output(i, col, row, room, s["level"]))
	return total[0]


func room_upkeep(row: int, room: String, level: int) -> int:
	return ROOMS[room]["upkeep"] * level + (0 if is_fleet or room == HALL else row * DEPTH_UPKEEP)


func upkeep() -> int:
	var total := [0]
	_each_room(func(_i, _col, row, s): total[0] += room_upkeep(row, s["room"], s["level"]))
	return total[0] + HULL_UPKEEP * (sections.size() - 1)


func has_room(room: String) -> bool:
	return output(room) > 0


## Jobs under way, each of which keeps a crew busy.
func jobs() -> int:
	var n := 0
	for s in sections:
		n += 1 if s["arrives"] > 0 else 0
		n += s["slots"].filter(func(x): return x["work"] != "").size()
	return n


func free_crews() -> int:
	return maxi(0, output(HALL) - jobs())


# --- What work costs ---------------------------------------------------------

func clear_cost(row: int) -> Dictionary:
	if is_fleet:
		return CLEAR_COST
	return {"credits": DIG_CREDITS + DIG_CREDITS_PER_LEVEL * row, "materiel": 0, "months": 1 + floori(row / 2.0)}


## Building is level 1. Each level after it costs that many times as much.
static func room_cost(room: String, level := 1) -> Dictionary:
	var r: Dictionary = ROOMS[room]
	return {"credits": r["credits"] * level, "materiel": r["materiel"] * level, "months": r["months"] + level - 1}


func hull_cost(kind: String) -> Dictionary:
	var more := 1.0 + HULL_PRICE_GROWTH * (sections.size() - 1)
	return {"credits": roundi(HULLS[kind]["credits"] * more), "materiel": roundi(HULLS[kind]["materiel"] * more), "months": HULLS[kind]["months"]}


# --- Work --------------------------------------------------------------------

## Why a slot can't be cleared, or "" if it can. Money is up to the caller.
func clear_problem(section: int, col: int, row: int) -> String:
	var s := slot(section, col, row)
	if s.is_empty() or s["state"] != SOLID:
		return "There is nothing to clear."
	if s["work"] != "":
		return "Work is under way."
	if sections[section]["arrives"] > 0:
		return "The hull has not arrived yet."
	if not neighbours(section, col, row).any(func(n): return n["state"] != SOLID):
		return "Nothing next to it is open yet."
	return _crew_problem()


## Why a room can't be built here, or "" if it can.
func build_problem(section: int, col: int, row: int, room: String) -> String:
	var s := slot(section, col, row)
	if s.is_empty() or s["state"] != OPEN:
		return "There is no space for it."
	if s["work"] != "":
		return "Work is under way."
	if room == HALL:
		return "There is only one Great hall."
	if sections[section]["arrives"] > 0:
		return "The hull has not arrived yet."
	return _crew_problem()


func upgrade_problem(section: int, col: int, row: int) -> String:
	var s := slot(section, col, row)
	if s.is_empty() or s["state"] != ROOM:
		return "There is no room here."
	if s["work"] != "":
		return "Work is under way."
	if s["level"] >= MAX_LEVEL:
		return "It is as good as it gets."
	return _crew_problem()


func _crew_problem() -> String:
	return "" if free_crews() > 0 else "Every work crew is busy."


func start_work(section: int, col: int, row: int, what: String, months: int) -> void:
	var s := slot(section, col, row)
	s["work"] = what
	s["months"] = months
	s["whole"] = months


## A hull on its way. The first slot of its top row is always sound.
func dock_hull(kind: String, ship_name: String) -> void:
	var h: Dictionary = HULLS[kind]
	var s := _add_section(ship_name, h["cols"], h["rows"])
	s["arrives"] = h["months"]
	for i in s["slots"].size() - h["wrecked"]:
		s["slots"][i]["state"] = OPEN


func remove_room(section: int, col: int, row: int) -> void:
	var s := slot(section, col, row)
	s.merge({"state": OPEN, "room": "", "level": 0, "work": "", "months": 0, "whole": 0}, true)


## A month of work. Returns what was finished, for the chronicle.
func advance() -> Array[String]:
	bonded = 0
	var done: Array[String] = []
	for section in sections:
		if section["arrives"] > 0:
			section["arrives"] -= 1
			if section["arrives"] == 0:
				done.append("The %s docks beside the hearthship." % section["name"])
		for s: Dictionary in section["slots"]:
			if s["work"] == "":
				continue
			s["months"] -= 1
			if s["months"] > 0:
				continue
			if s["work"] == SOLID:
				s["state"] = OPEN
				done.append("A wrecked part of the %s is fit for use again." % section["name"] if is_fleet else "A new space is dug out at headquarters.")
			else:
				s["state"] = ROOM
				s["room"] = s["work"]
				s["level"] += 1
				var room_name: String = ROOMS[s["room"]]["name"]
				done.append("The %s at headquarters is finished." % room_name.to_lower() if s["level"] == 1 \
					else "The %s at headquarters is raised to level %d." % [room_name.to_lower(), s["level"]])
			s["work"] = ""
	_reach_deeper()
	return done


## There is always untouched rock below the deepest space.
func _reach_deeper() -> void:
	if is_fleet:
		return
	var s := sections[0]
	while s["slots"].slice(-s["cols"]).any(func(x): return x["state"] != SOLID):
		_add_row(s)


# --- Saving ------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"is_fleet": is_fleet, "bonded": bonded, "sections": sections.duplicate(true)}


static func from_dict(d: Dictionary) -> Hq:
	var hq := Hq.new()
	hq.is_fleet = bool(d["is_fleet"])
	hq.bonded = int(d["bonded"])
	for sd: Dictionary in d["sections"]:
		var s := {"name": sd["name"], "cols": int(sd["cols"]), "rows": int(sd["rows"]), "arrives": int(sd["arrives"]), "slots": []}
		for x: Dictionary in sd["slots"]:
			s["slots"].append({"state": x["state"], "room": x["room"], "level": int(x["level"]),
				"work": x["work"], "months": int(x["months"]), "whole": int(x["whole"])})
		hq.sections.append(s)
	return hq
