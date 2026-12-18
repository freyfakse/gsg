class_name Order
extends RefCounted
## The player's Chartered Order: its people, resources and standing.

## Trial harshness: harsher trials produce fewer but better candidates.
enum Trials { LENIENT, STANDARD, HARSH }
const TRIAL_NAMES := ["Lenient", "Standard", "Harsh"]

var name: String = ""
var colour: Color = Color.WHITE
var base: CampaignSettings.Base = CampaignSettings.Base.HOMEWORLD
var home_world: String = ""
var strain: CampaignSettings.Strain = CampaignSettings.Strain.HEALTHY
var trials: Trials = Trials.STANDARD

var cohorts: Array[Cohort] = []
## Passed their trials, waiting to be bonded.
var candidates: Array[Warrior] = []
## Bonded and in the novitiate: [{"warrior": Warrior, "months_left": int}]
var novices: Array[Dictionary] = []

var vael_cultures: int = 0
## Fraction of the next culture grown so far.
var vael_progress: float = 0.0
var credits: int = 0
var materiel: int = 0
var renown: int = 0
var charter_standing: float = 50.0
var oathbreaker: bool = false


func total_warriors() -> int:
	var n := 0
	for c in cohorts:
		n += c.strength()
	return n


func all_warriors() -> Array[Warrior]:
	var out: Array[Warrior] = []
	for c in cohorts:
		out.append_array(c.warriors)
	return out


func count_role(role: Warrior.Role) -> int:
	var n := 0
	for c in cohorts:
		n += c.count_role(role)
	return n


func cohort(number: int) -> Cohort:
	for c in cohorts:
		if c.number == number:
			return c
	return null


func strain_name() -> String:
	return CampaignSettings.STRAIN_NAMES[strain]
