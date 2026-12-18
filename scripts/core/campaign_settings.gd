class_name CampaignSettings
extends RefCounted
## Choices made when starting a campaign. The three start settings double as
## the difficulty: players pick a preset or set each one separately.

enum Strength { FULL, HALF, SURVIVORS }
enum Strain { HEALTHY, WEAK, BARREN }
enum Situation { GOOD, RECOVERING, DOUBT }
enum Base { HOMEWORLD, FLEET }

const STRENGTH_NAMES := ["Full", "About half", "Survivors"]
const STRAIN_NAMES := ["Healthy", "Weak", "Barren"]
const SITUATION_NAMES := ["Good standing", "Recovering", "Charter in doubt"]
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
var strength: Strength = Strength.HALF
var strain: Strain = Strain.HEALTHY
var situation: Situation = Situation.RECOVERING
## 0 picks a random seed.
var rng_seed: int = 0


func apply_preset(preset_name: String) -> void:
	var p: Array = PRESETS[preset_name]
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
