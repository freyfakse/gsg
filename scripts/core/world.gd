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


func has_threat() -> bool:
	return threat_kind != THREAT_NONE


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
	}


func load_state(d: Dictionary) -> void:
	loyalty = float(d["loyalty"])
	threat = float(d["threat"])
	threat_kind = d["threat_kind"]
	in_bloom = bool(d["in_bloom"])
	recruiting = bool(d["recruiting"])
