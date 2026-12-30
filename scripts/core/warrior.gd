class_name Warrior
extends RefCounted
## One person in the order: a candidate, a novice, or a full Vael-bonded warrior.

enum Role { LINE, ASSAULT, HEAVY, SCOUT, STRAINKEEPER, ARTIFICER, SIGNAL_ADEPT, WARDEN }

const ROLE_NAMES := {
	Role.LINE: "Line",
	Role.ASSAULT: "Assault",
	Role.HEAVY: "Heavy",
	Role.SCOUT: "Scout",
	Role.STRAINKEEPER: "Strainkeeper",
	Role.ARTIFICER: "Artificer",
	Role.SIGNAL_ADEPT: "Signal-Adept",
	Role.WARDEN: "Warden",
}

## Months of service after which a warrior counts as a veteran.
const VETERAN_MONTHS := 300
## Kills that make a veteran of anyone, however young.
const VETERAN_KILLS := 10

var id: int = 0
var name: String = ""
var age_months: int = 0
var role: Role = Role.LINE
var homeworld: String = ""
var traits: Array[String] = []
var months_service: int = 0
var kills: int = 0
var honours: Array[String] = []
## Months until healed. 0 means fit for duty.
var wounded_months: int = 0


func age_years() -> int:
	return floori(age_months / 12.0)


func role_name() -> String:
	return ROLE_NAMES[role]


func is_veteran() -> bool:
	return months_service >= VETERAN_MONTHS or kills >= VETERAN_KILLS


func is_fit() -> bool:
	return wounded_months == 0


func summary() -> String:
	var parts: Array[String] = [name, role_name(), "age %d" % age_years()]
	if is_veteran():
		parts.append("veteran")
	if not traits.is_empty():
		parts.append(", ".join(traits))
	if wounded_months > 0:
		parts.append("wounded (%d mo)" % wounded_months)
	return " · ".join(parts)


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "age_months": age_months, "role": role,
		"homeworld": homeworld, "traits": traits, "months_service": months_service,
		"kills": kills, "honours": honours, "wounded_months": wounded_months,
	}


static func from_dict(d: Dictionary) -> Warrior:
	var w := Warrior.new()
	w.id = int(d["id"])
	w.name = d["name"]
	w.age_months = int(d["age_months"])
	w.role = int(d["role"]) as Role
	w.homeworld = d["homeworld"]
	w.traits.assign(d["traits"])
	w.months_service = int(d["months_service"])
	w.kills = int(d["kills"])
	w.honours.assign(d["honours"])
	w.wounded_months = int(d["wounded_months"])
	return w
