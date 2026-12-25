class_name World
extends RefCounted
## A world in the Reach.

const THREAT_NONE := ""
const THREAT_BLOOM := "bloom"
const THREAT_VASHARI := "vashari"
const THREAT_RAIDERS := "raiders"

const THREAT_NAMES := {
	THREAT_BLOOM: "Bloom",
	THREAT_VASHARI: "Vashari",
	THREAT_RAIDERS: "Raiders",
}

## Trait a candidate from this kind of world tends to bring.
const CULTURE_TRAITS := {
	"hive": "Tough",
	"agri": "Patient",
	"industrial": "Mechanically gifted",
	"void": "Void-born",
	"ocean": "Steady",
	"frontier": "Hunter",
}

var id: String = ""
var name: String = ""
var culture: String = ""
## Id of the sub-sector it lies in, or "" for the root of the gate network.
var subsector: String = ""
var position: Vector2 = Vector2.ZERO
## Population in millions.
var population: int = 0
var loyalty: float = 70.0
var threat: float = 0.0
var threat_kind: String = THREAT_NONE
## A world in bloom has been taken by the fungus.
var in_bloom: bool = false
## Granted by the Assembly as a recruiting world for the order.
var recruiting: bool = false
## Share of the Levy garrison still standing, 0 to 1. It refills over time.
var levy_strength: float = 1.0
## Month the order last fought a battle here, or -1.
var last_battle_month: int = -1


func has_threat() -> bool:
	return threat_kind != THREAT_NONE


## Under siege: an active threat that has not yet taken the world.
func is_besieged() -> bool:
	return has_threat() and not in_bloom


## Units the Concord Levy keeps here at full strength. Bigger worlds have more;
## tiny or disloyal ones have none.
func levy_garrison() -> Array[String]:
	var out: Array[String] = []
	if population < 100 or loyalty < 25.0:
		return out
	for i in mini(4, 1 + floori(population / 700.0)):
		out.append("levy_trooper")
	if population >= 800:
		out.append("levy_tank")
	if population >= 800 and threat_kind in [THREAT_VASHARI, THREAT_BLOOM]:
		out.append("levy_flak")
	if population >= 1500:
		out.append("levy_gunship")
	if population >= 2500:
		out.append("levy_artillery")
	return out


func threat_label() -> String:
	if in_bloom:
		return "In bloom"
	if not has_threat():
		return "Calm"
	return "%s (%d)" % [THREAT_NAMES[threat_kind], roundi(threat)]


func clear_threat() -> void:
	threat = 0.0
	threat_kind = THREAT_NONE


## Only the parts that change during play; the rest comes from the sector data file.
func state_to_dict() -> Dictionary:
	return {
		"loyalty": loyalty, "threat": threat, "threat_kind": threat_kind,
		"in_bloom": in_bloom, "recruiting": recruiting,
		"levy_strength": levy_strength, "last_battle_month": last_battle_month,
	}


func load_state(d: Dictionary) -> void:
	loyalty = float(d["loyalty"])
	threat = float(d["threat"])
	threat_kind = d["threat_kind"]
	in_bloom = bool(d["in_bloom"])
	recruiting = bool(d["recruiting"])
	levy_strength = float(d.get("levy_strength", 1.0))
	last_battle_month = int(d.get("last_battle_month", -1))
