class_name Navy
extends RefCounted
## The Concord Navy at work: squadrons that go from world to world, clear enemy
## fleets from orbit, and hold what they have cleared. They can't land, so a
## siege is always left to others. The order can call for them, and fights
## beside them where they meet. Data is in data/navy.json.

const PATH := "res://data/navy.json"

## Opinion from which the Navy comes when called, and from which it will fight
## beside the order at all.
const CALL_AT := 50.0
const BESIDE_AT := 40.0
## Opinion that a call uses up.
const CALL_COST := 4.0
## A squadron attacks an enemy whose might is at most this share of its own.
const DARES := 0.9
## Below this share of its hulls it goes home.
const REFIT_BELOW := 0.6
## Share of its hull that a ship gets back in a month at base.
const REPAIR_PER_MONTH := 0.2
## Months to replace a lost ship.
const REPLACE_MONTHS := {"Frigate": 4, "Cruiser": 8, "Battleship": 14, "Dreadnought": 20}
## How much more a world on the gates matters, and one with only a siege left
## to keep watch over, or one where a squadron waits for others.
const GATE_WEIGHT := 2.0
const HOLD_WEIGHT := 0.25
const WAITING_WEIGHT := 1.5

var squadrons: Array[Squadron] = []


static func create(gs: GameState) -> Navy:
	var n := Navy.new()
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([gs.rng.seed, "navy"])
	for d: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(PATH))["squadrons"]:
		if gs.sector.get_world(d["base"]) == null:
			continue  # another map
		var s := Squadron.new()
		s.id = d["id"]
		s.name = d["name"]
		s.base = d["base"]
		s.establishment.assign(d["ships"])
		s.from_threat = float(d.get("from_threat", 0.0))
		s.location = s.base
		n.squadrons.append(s)
		for type in s.establishment:
			n._commission(s, type, dice)
	# They are already under way when the campaign begins.
	n._assign(gs, n.squadrons.duplicate())
	for s in n.squadrons:
		n._set_out(gs, s)
	return n


func _commission(s: Squadron, type: String, dice: RandomNumberGenerator) -> void:
	var taken := []
	for other in squadrons:
		taken.append_array(other.ships.map(func(e): return e["name"]))
	s.ships.append({"type": type, "name": ShipNames.pick(type, taken, dice), "hull": int(SpaceData.load_default().ships[type]["hull"])})
	s.ships.sort_custom(func(a, b): return s.max_hull(a) > s.max_hull(b))


func to_dict() -> Dictionary:
	return {"squadrons": squadrons.map(func(s): return s.to_dict())}


func load_state(d: Dictionary) -> void:
	for sd in d["squadrons"]:
		for s in squadrons:
			if s.id == sd["id"]:
				s.load_state(sd)


# --- Who is where ------------------------------------------------------------

func squadrons_at(world_id: String) -> Array[Squadron]:
	return squadrons.filter(func(s): return s.is_at(world_id) and not s.ships.is_empty())


## Squadrons at a world that are fit to fight.
func holding(world_id: String) -> Array[Squadron]:
	return squadrons.filter(func(s): return s.holds(world_id))


## Squadrons on their way to a world.
func bound_for(world_id: String) -> Array[Squadron]:
	return squadrons.filter(func(s): return s.goal == world_id and not s.is_at(world_id) and not s.refitting)


## Rough strength of a list of ships, from what is left of them.
static func might(fleet: Array[Dictionary]) -> float:
	var total := 0.0
	for entry in fleet:
		var type: Dictionary = SpaceData.load_default().ships[entry["type"]]
		total += entry["hull"] + float(type["shield"]) * 1.5
	return total


func _might_of(some: Array[Squadron]) -> float:
	var total := 0.0
	for s in some:
		total += might(s.ships)
	return total


## Whether squadrons are a match for the enemy fleet over a world.
func dares(some: Array[Squadron], world: World) -> bool:
	return might(world.fleet) <= _might_of(some) * DARES


## What a squadron is doing, for the player.
func describe(gs: GameState, s: Squadron) -> String:
	var here := gs.sector.get_world(s.location)
	if s.ships.is_empty():
		return "Destroyed, and being built anew at %s" % gs.sector.get_world(s.base).name
	if s.goal != "" and not s.is_at(s.goal):
		return "%s %s, %d mo away" % ["Returning for repairs to" if s.refitting else "Bound for", gs.sector.get_world(s.goal).name, months_to(gs, s, s.goal)]
	if s.refitting:
		return "Under repair at %s" % here.name
	if here.is_contested():
		return "Attacks over %s this month" % here.name if dares(holding(here.id), here) else "Waits over %s for support" % here.name
	if here.is_besieged():
		return "Holds the orbit of %s" % here.name
	return "At anchor over %s" % here.name


# --- Calling for help --------------------------------------------------------

## Squadrons that could answer a call from a world, the soonest there first.
func _free_for(gs: GameState, world: World) -> Array[Squadron]:
	var out: Array[Squadron] = squadrons.filter(func(s):
		return not s.refitting and not s.called and not s.ships.is_empty() and world.threat >= s.from_threat)
	var months := {}
	for s in out:
		months[s] = months_to(gs, s, world.id)
	out.sort_custom(func(a, b): return months[a] < months[b])
	return out


func call_problem(gs: GameState, world_id: String) -> String:
	var world := gs.sector.get_world(world_id)
	if not world.is_besieged():
		return "%s isn't threatened." % world.name
	if gs.order.opinions[Factions.NAVY] < CALL_AT:
		return "The Navy comes when called if its opinion of the order is %d or more. It is %d." % [CALL_AT, gs.order.opinions[Factions.NAVY]]
	if squadrons.any(func(s): return s.goal == world_id or s.is_at(world_id) and not s.refitting):
		return "The Navy is already there, or on its way."
	if _free_for(gs, world).is_empty():
		return "Every squadron is under repair or already called elsewhere."
	return ""


## Calls the nearest squadron to a world, and a second if one isn't enough.
## Returns those that come.
func answer_call(gs: GameState, world_id: String) -> Array[Squadron]:
	var coming: Array[Squadron] = []
	if call_problem(gs, world_id) != "":
		return coming
	var world := gs.sector.get_world(world_id)
	for s in _free_for(gs, world):
		s.goal = world_id
		s.called = true
		coming.append(s)
		if dares(coming, world) or coming.size() == 2:
			break
	gs.order.change_opinion(Factions.NAVY, -CALL_COST, "You called for their ships")
	for s in coming:
		var months := months_to(gs, s, world_id)
		if not s.is_travelling():
			_set_out(gs, s)
		gs.log_event("The %s answers the call to %s, %d months away." % [s.name, world.name, months])
	return coming


# --- A month -----------------------------------------------------------------

## Attacks wherever a squadron faces an enemy fleet it dares take on. They
## arrived last month at the latest, so the player has had a turn to join in.
func fight(gs: GameState) -> void:
	for world in gs.sector.all_worlds():
		var here := holding(world.id)
		if not world.is_contested() or here.is_empty() or not dares(here, world):
			continue
		var orbit := gs.orbit_battle_of(world.id, [] as Array[Ship], here)
		AutoBattle.for_orbit(orbit).run()
		gs.settle_navy_battle(orbit)


func advance(gs: GameState) -> void:
	var free: Array[Squadron] = []
	for s in squadrons:
		if s.is_travelling():
			s.months_left -= 1
			if s.months_left <= 0:
				_arrive(gs, s)
		elif not _tend(gs, s) and not _has_orders(gs, s):
			s.goal = ""  # so that it doesn't count among those on their way
			free.append(s)
	_assign(gs, free)
	for s in squadrons:
		if not s.is_travelling() and not (s.refitting and s.is_at(_home(gs, s))):
			_set_out(gs, s)


## Gives squadrons with no orders something to do: whoever is best placed for a
## thing gets it.
func _assign(gs: GameState, free: Array[Squadron]) -> void:
	while not free.is_empty():
		var first: Squadron = null
		var best := {}
		for s in free:
			var wish := _wish(gs, s)
			if first == null or wish["score"] > best["score"]:
				first = s
				best = wish
		first.goal = best["world"]
		free.erase(first)


func _arrive(gs: GameState, s: Squadron) -> void:
	s.location = s.next_stop
	s.next_stop = ""
	var world := gs.sector.get_world(s.location)
	if s.refitting or not world.is_contested():
		return
	gs.navy_news("The %s reaches %s%s." % [s.name, world.name,
		" and will attack the enemy fleet" if dares(holding(world.id), world) else " and waits for support"])
	if not gs.ships_at(world.id).is_empty():
		gs._ask_about_orbit(world.id)


## Where a squadron is repaired: its base, or if the Bloom has it the root of
## the gates.
func _home(gs: GameState, s: Squadron) -> String:
	if not gs.sector.get_world(s.base).in_bloom:
		return s.base
	var root: String = gs.sector.dead_gate.get("world", s.base)
	return root


## Repairs a squadron that is home. Returns whether it is kept there.
func _tend(gs: GameState, s: Squadron) -> bool:
	if s.condition() < REFIT_BELOW:
		s.refitting = true
	if s.location != _home(gs, s):
		return false
	for entry in s.ships:
		entry["hull"] = mini(s.max_hull(entry), entry["hull"] + roundi(s.max_hull(entry) * REPAIR_PER_MONTH))
	var missing := s.missing()
	if not missing.is_empty():
		s.yard_months += 1
		if s.yard_months >= REPLACE_MONTHS[SpaceData.load_default().ships[missing[0]]["class"]]:
			s.yard_months = 0
			_commission(s, missing[0], gs.rng)
			missing = s.missing()
	if s.refitting and missing.is_empty() and s.condition() >= 0.99:
		s.refitting = false
		gs.log_event("The %s is ready for battle again." % s.name)
	return s.refitting


## Whether it is already settled where a squadron goes: home for repairs, or
## where it was called.
func _has_orders(gs: GameState, s: Squadron) -> bool:
	if s.refitting:
		s.goal = _home(gs, s)
		s.called = false
		return true
	if s.called:
		var there := gs.sector.get_world(s.goal)
		if there.is_contested() or there.is_besieged() and not s.is_at(s.goal):
			return true
		s.called = false
	return false


## Where a squadron would do the most good, {"world", "score"}. Home, if nowhere.
func _wish(gs: GameState, s: Squadron) -> Dictionary:
	var best := {"world": _home(gs, s), "score": 0.0}
	for world in gs.sector.all_worlds():
		var score := _score(gs, s, world)
		if score > best["score"]:
			best = {"world": world.id, "score": score}
	return best


## How much a squadron is wanted at a world, 0 if not at all.
func _score(gs: GameState, s: Squadron, world: World) -> float:
	if not world.is_besieged() or world.threat < s.from_threat:
		return 0.0
	var others: Array[Squadron] = squadrons.filter(func(o): return o != s and not o.refitting and (o.goal == world.id or o.holds(world.id)))
	var weight := 1.0
	if world.is_contested():
		if not others.is_empty():
			if dares(others, world):
				return 0.0
			weight *= WAITING_WEIGHT
		# Those with nothing better to do can be counted on to come along.
		var all: Array[Squadron] = squadrons.filter(func(o): return o == s or others.has(o) or _is_idle(gs, o) and world.threat >= o.from_threat)
		if not dares(all, world):
			return 0.0
	else:
		if not others.is_empty() or not GameState.CAN_BLOCKADE.has(world.threat_kind) or not gs.ships_at(world.id).is_empty():
			return 0.0
		weight *= HOLD_WEIGHT
	if _has_gate(gs, world):
		weight *= GATE_WEIGHT
	return weight * sqrt(world.population) * (0.5 + world.threat / 100.0) / (2.0 + months_to(gs, s, world.id))


func _is_idle(gs: GameState, s: Squadron) -> bool:
	if s.refitting or s.called or s.ships.is_empty():
		return false
	return s.goal == "" or not gs.sector.get_world(s.goal).is_contested()


func _has_gate(gs: GameState, world: World) -> bool:
	return gs.sector.lanes.any(func(l): return l["kind"] == Sector.GATE and world.id in [l["a"], l["b"]])


## Months until a squadron can be at a world.
func months_to(gs: GameState, s: Squadron, world_id: String) -> int:
	if s.is_travelling():
		return s.months_left + maxi(0, gs.sector.travel_months(s.next_stop, world_id))
	return maxi(0, gs.sector.travel_months(s.location, world_id))


func _set_out(gs: GameState, s: Squadron) -> void:
	if s.goal == s.location or s.goal == "":
		return
	var path := gs.sector.route(s.location, s.goal)
	if path.size() < 2:
		return
	s.next_stop = path[1]
	s.lane_months = gs.sector.lane_months(gs.sector.lane_between(path[0], path[1]))
	s.months_left = s.lane_months


## Takes the outcome of a battle: what is left of each squadron in it. Returns
## the names of the ships it cost.
func take_losses(gs: GameState, orbit: OrbitBattle, victory: bool) -> Array[String]:
	var gone: Array[String] = []
	for ship: SpaceShip in orbit.navy:
		var s: Squadron = orbit.navy[ship]["squadron"]
		var entry: Dictionary = orbit.navy[ship]["entry"]
		if orbit.battle.lost.has(ship) or ship.team != Battle.TEAM_PLAYER:
			gone.append(entry["name"])
			s.ships.erase(entry)
		else:
			entry["hull"] = maxi(1, ship.hull)
	for s in orbit.squadrons:
		if not victory:
			s.refitting = true
			s.called = false
			s.goal = _home(gs, s)
		if s.ships.is_empty():
			s.location = _home(gs, s)
			s.refitting = true
			s.yard_months = 0
	return gone
