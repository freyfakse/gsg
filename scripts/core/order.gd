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
var ships: Array[Ship] = []
## Kinds of squad cohorts can be made of, in the order plans are filled.
var designs: Array[SquadDesign] = SquadDesign.defaults()
## Ships being built or refitted at home. They can't move or carry anyone.
var shipyard: Array[Ship] = []
## Passed their trials, waiting to be bonded.
var candidates: Array[Warrior] = []
## Bonded and in the novitiate: [{"warrior": Warrior, "months_left": int}]
var novices: Array[Dictionary] = []

var hq: Hq
var vael_cultures: int = 0
## Fraction of the next culture grown so far.
var vael_progress: float = 0.0
var credits: int = 0
var materiel: int = 0
var renown: int = 0
var charter_standing: float = 50.0
var oathbreaker: bool = false
## The people of the other factions, and all dealings with them.
var cast: Cast = Cast.opening(0)
## Faction id -> opinion of the order, 0 to 100. Worked out from what the
## faction's people think, so change it with change_opinion.
var opinions: Dictionary:
	get:
		var out := {}
		for id in Factions.ORDER:
			out[id] = cast.standing(id)
		return out


## Its name in the middle of a sentence.
func name_in_text() -> String:
	return "the " + name if name.begins_with("Order ") else name


func total_warriors() -> int:
	var n := 0
	for c in cohorts:
		n += c.strength()
	return n


## Berths its cohorts take up in quarters, full or not.
func berths_needed() -> int:
	var n := 0
	for c in cohorts:
		n += c.capacity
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


func ship(ship_id: int) -> Ship:
	for s in ships:
		if s.id == ship_id:
			return s
	return null


func cohorts_aboard(s: Ship) -> Array[Cohort]:
	var out: Array[Cohort] = []
	for c in cohorts:
		if c.ship_id == s.id:
			out.append(c)
	return out


func space_used(s: Ship) -> int:
	var n := 0
	for c in cohorts_aboard(s):
		n += c.strength()
	return n


func cohort(number: int) -> Cohort:
	for c in cohorts:
		if c.number == number:
			return c
	return null


func design(design_id: int) -> SquadDesign:
	for d in designs:
		if d.id == design_id:
			return d
	return null


## Everyone in a faction thinks better or worse of the order, and remembers
## why if a reason is given.
func change_opinion(faction: String, amount: float, reason := "") -> void:
	cast.change_faction(faction, amount, reason)


func strain_name() -> String:
	return CampaignSettings.STRAIN_NAMES[strain]


func to_dict() -> Dictionary:
	var cs: Array = []
	for c in cohorts:
		cs.append(c.to_dict())
	var cands: Array = []
	for w in candidates:
		cands.append(w.to_dict())
	var novs: Array = []
	for n in novices:
		novs.append({"warrior": n["warrior"].to_dict(), "months_left": n["months_left"]})
	var ss: Array = []
	for s in ships:
		ss.append(s.to_dict())
	var yard: Array = []
	for s in shipyard:
		yard.append(s.to_dict())
	return {
		"ships": ss, "shipyard": yard, "designs": designs.map(func(sd): return sd.to_dict()),
		"name": name, "colour": [colour.r, colour.g, colour.b, colour.a], "base": base, "home_world": home_world,
		"strain": strain, "trials": trials, "cohorts": cs, "candidates": cands,
		"novices": novs, "vael_cultures": vael_cultures, "vael_progress": vael_progress,
		"credits": credits, "materiel": materiel, "renown": renown,
		"charter_standing": charter_standing, "oathbreaker": oathbreaker,
		"hq": hq.to_dict(), "opinions": opinions, "cast": cast.to_dict(),
	}


static func from_dict(d: Dictionary) -> Order:
	var o := Order.new()
	o.name = d["name"]
	var c: Array = d["colour"]
	o.colour = Color(c[0], c[1], c[2], c[3])
	o.base = int(d["base"]) as CampaignSettings.Base
	o.home_world = d["home_world"]
	o.strain = int(d["strain"]) as CampaignSettings.Strain
	o.trials = int(d["trials"]) as Trials
	for cd in d["cohorts"]:
		o.cohorts.append(Cohort.from_dict(cd))
	for sd in d.get("ships", []):
		o.ships.append(Ship.from_dict(sd))
	if d.has("designs"):
		o.designs.clear()
		for sd in d["designs"]:
			o.designs.append(SquadDesign.from_dict(sd))
	for sd in d.get("shipyard", []):
		o.shipyard.append(Ship.from_dict(sd))
	for wd in d["candidates"]:
		o.candidates.append(Warrior.from_dict(wd))
	for nd in d["novices"]:
		o.novices.append({"warrior": Warrior.from_dict(nd["warrior"]), "months_left": int(nd["months_left"])})
	o.vael_cultures = int(d["vael_cultures"])
	o.vael_progress = float(d["vael_progress"])
	o.credits = int(d["credits"])
	o.materiel = int(d["materiel"])
	o.renown = int(d["renown"])
	o.charter_standing = float(d["charter_standing"])
	o.oathbreaker = bool(d["oathbreaker"])
	if d.has("hq"):
		o.hq = Hq.from_dict(d["hq"])
	else:
		# Saves from before headquarters had rooms.
		o.hq = Hq.established(o.base == CampaignSettings.Base.FLEET, o.berths_needed(), "Hearthship")
	if d.has("cast"):
		o.cast = Cast.from_dict(d["cast"])
	else:
		# Saves from before factions had people.
		for id in d.get("opinions", {}):
			o.cast.settle(id, float(d["opinions"][id]))
	return o
