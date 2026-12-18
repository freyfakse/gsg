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
	return months_service >= VETERAN_MONTHS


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
