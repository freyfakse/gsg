class_name SquadDesign
extends RefCounted
## A kind of squad the player has designed: a base type, the weapons it carries
## and a specialist attached to it. Cohorts plan their makeup out of these.

## Squad types that can be designed. A Captain and their retinue come with
## every cohort and are not planned.
const TYPES := ["line", "assault", "heavy", "scout"]
const TYPE_ROLES := {
	"line": Warrior.Role.LINE,
	"assault": Warrior.Role.ASSAULT,
	"heavy": Warrior.Role.HEAVY,
	"scout": Warrior.Role.SCOUT,
}

var id: int = 0
var name: String = ""
## Key into CombatData.units.
var type: String = "line"
## Key into the type's weapons in data/wargear.json, or "" for standard arms.
var weapon: String = ""
## Key into the specialists in data/wargear.json, or "" for none.
var specialist: String = ""


static func create(design_id: int, design_name: String, squad_type: String) -> SquadDesign:
	var d := SquadDesign.new()
	d.id = design_id
	d.name = design_name
	d.type = squad_type
	return d


## The plain squads every order knows.
static func defaults() -> Array[SquadDesign]:
	var out: Array[SquadDesign] = []
	for t in TYPES:
		out.append(create(out.size() + 1, CombatData.load_default().units[t]["name"], t))
	return out


## The role of the attached specialist, or -1 without one.
func specialist_role() -> int:
	return CombatData.load_default().specialist_role(specialist)


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "type": type, "weapon": weapon, "specialist": specialist}


static func from_dict(d: Dictionary) -> SquadDesign:
	if d["type"] == "strainkeeper":
		# Older saves had Strainkeepers as a squad type of their own.
		d = d.duplicate()
		d["type"] = "line"
		d["weapon"] = ""
		d["specialist"] = "strainkeeper"
		if d["name"] == "Strainkeepers":
			d["name"] = "Line squad with Strainkeeper"
	var s := create(int(d["id"]), d["name"], d["type"])
	# Wargear may have been removed from the data since the save was made.
	var data := CombatData.load_default()
	if data.weapons_for(s.type).has(d.get("weapon", "")):
		s.weapon = d["weapon"]
	if data.specialists.has(d.get("specialist", "")):
		s.specialist = d["specialist"]
	return s
