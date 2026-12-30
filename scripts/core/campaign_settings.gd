class_name CampaignSettings
extends RefCounted
## Choices made when starting a campaign. The order is newly founded; how well
## it is provided for and how dangerous the Reach is make the difficulty.
##
## A preset starts an order that has stood for long instead. The setup screen
## doesn't offer that: tests use it, and so can a later challenge mode.

enum Founding { GENEROUS, MODEST, MEAGRE }
enum Danger { QUIET, TROUBLED, OVERRUN }

enum Strength { FULL, HALF, SURVIVORS }
enum Strain { HEALTHY, WEAK, BARREN }
enum Situation { GOOD, RECOVERING, DOUBT }
enum Base { HOMEWORLD, FLEET }

const BASE_NOTES := [
	"On your home world. Build a tower, spread out, or dig down. It can grow forever, but never move.",
	"Aboard an old giant of a ship. Space is tight until you dock more hulls beside it.",
]
const FOUNDING_NAMES := ["Generous", "Modest", "Meagre"]
const FOUNDING_NOTES := [
	"50 warriors, 2500 credits and the Assembly's goodwill.",
	"40 warriors and 1500 credits.",
	"30 warriors, 900 credits, and an Assembly with doubts.",
]
const DANGER_NAMES := ["Quiet", "Troubled", "Overrun"]
const DANGER_NOTES := [
	"Threats are rarer, and grow slowly.",
	"A new threat about every seven months.",
	"Threats are frequent, and grow fast.",
]
const STRAIN_NAMES := ["Healthy", "Weak", "Barren"]
const BASE_NAMES := ["Homeworld", "Fleet-based"]

## name -> [Strength, Strain, Situation]
const PRESETS := {
	"Full Charter (easy)": [Strength.FULL, Strain.HEALTHY, Situation.GOOD],
	"Rebuilding (normal)": [Strength.HALF, Strain.HEALTHY, Situation.RECOVERING],
	"Remnant (hard)": [Strength.SURVIVORS, Strain.WEAK, Situation.DOUBT],
	"Final Generation (challenge)": [Strength.FULL, Strain.BARREN, Situation.GOOD],
}

var order_name: String = "Order of the Ashen Writ"
var colour: Color = Color(0.78, 0.22, 0.2)
var base: Base = Base.HOMEWORLD
var home_world: String = "halveth"
var founding: Founding = Founding.MODEST
var danger: Danger = Danger.TROUBLED
## Set by apply_preset. The three below only matter then.
var established: bool = false
var strength: Strength = Strength.HALF
var strain: Strain = Strain.HEALTHY
var situation: Situation = Situation.RECOVERING
## 0 picks a random seed.
var rng_seed: int = 0


func apply_preset(preset_name: String) -> void:
	var p: Array = PRESETS[preset_name]
	established = true
	strength = p[0]
	strain = p[1]
	situation = p[2]


## The preset matching the current settings, or "Custom".
func preset_name() -> String:
	for p in PRESETS:
		var v: Array = PRESETS[p]
		if v[0] == strength and v[1] == strain and v[2] == situation:
			return p
	return "Custom"
