class_name GameState
extends RefCounted
## The whole campaign and the rules that advance it one month at a time.
##
## Everything here is plain logic with no UI, so it can be tested headless.
## Battles are abstracted: a cohort stationed at a threatened world pushes the
## threat down and occasionally takes losses. Proper autoresolve battles with
## reports are the next milestone.

signal changed

# --- Balance numbers, gathered here so they are easy to tune ----------------

const SIZE_CAP_COHORTS := 10
## Below this many warriors the order looks harmless and gains standing.
const HARMLESS_BELOW := 300
const TITHE_AT_FULL_STANDING := 900
const UPKEEP_PER_WARRIOR := 1.0
const UPKEEP_PER_NOVICE := 0.5
const RAISE_COHORT_COST := 400
const MATERIEL_FROM_FORGES := 10

const VAEL_PER_KEEPER_PER_YEAR := 1.5
const STRAIN_YIELD := [1.0, 0.5, 0.0]
const BONDING_REJECTION := [0.10, 0.35, 1.0]
const NOVITIATE_MIN_MONTHS := 24
const NOVITIATE_EXTRA_MONTHS := 24
const CANDIDATE_POOL_CAP := 60
const TRIAL_YIELD := [1.5, 1.0, 0.5]

const THREAT_GROWTH := {"bloom": 2.5, "vashari": 1.2, "raiders": 1.5}
const SUPPRESSION_PER_WARRIOR := 0.12
const BLOOM_SPREAD_CHANCE := 0.08
const NEW_THREAT_CHANCE := 0.05

var rng := RandomNumberGenerator.new()
var sector: Sector
var order: Order
var start_year: int = 312
## Months since the campaign began.
var month_index: int = 0
## Newest entries last.
var chronicle: Array[String] = []
var _next_id: int = 1
var sector_path: String = "res://data/sector.json"

const SAVE_VERSION := 1


# --- Setup -------------------------------------------------------------------

static func new_campaign(settings: CampaignSettings, sector_path := "res://data/sector.json") -> GameState:
	var gs := GameState.new()
	if settings.rng_seed != 0:
		gs.rng.seed = settings.rng_seed
	else:
		gs.rng.randomize()
	gs.sector_path = sector_path
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(sector_path))
	gs.sector = Sector.from_data(data)
	gs.start_year = int(data.get("start_year", 312))

	var o := Order.new()
	o.name = settings.order_name
	o.colour = settings.colour
	o.base = settings.base
	o.home_world = settings.home_world
	o.strain = settings.strain
	gs.order = o
	# The home world always grants recruits to its order.
	gs.sector.get_world(o.home_world).recruiting = true

	match settings.situation:
		CampaignSettings.Situation.GOOD:
			o.credits = 3000; o.materiel = 400; o.renown = 50; o.charter_standing = 75.0
		CampaignSettings.Situation.RECOVERING:
			o.credits = 1500; o.materiel = 250; o.renown = 25; o.charter_standing = 55.0
		CampaignSettings.Situation.DOUBT:
			o.credits = 600; o.materiel = 120; o.renown = 10; o.charter_standing = 35.0
	o.vael_cultures = [20, 8, 0][settings.strain]

	for n in range(1, SIZE_CAP_COHORTS + 1):
		var c := Cohort.create(n, o.home_world)
		o.cohorts.append(c)
		var fill := 0.0
		match settings.strength:
			CampaignSettings.Strength.FULL: fill = 0.9
			CampaignSettings.Strength.HALF: fill = 0.5
			CampaignSettings.Strength.SURVIVORS: fill = 0.45 if n <= 2 else 0.0
		gs._populate_cohort(c, roundi(c.capacity * fill))

	gs.log_event("%s takes up its Writ in the year %d. %d warriors answer the muster." % [o.name, gs.start_year, o.total_warriors()])
	if settings.strain == CampaignSettings.Strain.BARREN:
		gs.log_event("The Strainkeepers report the Vael line is barren. No new warrior can ever be bonded.")
	return gs


func _populate_cohort(c: Cohort, count: int) -> void:
	var specialists: Array[Warrior.Role] = [
		Warrior.Role.STRAINKEEPER, Warrior.Role.ARTIFICER,
		Warrior.Role.SIGNAL_ADEPT, Warrior.Role.WARDEN,
	]
	for i in count:
		var role: Warrior.Role
		if i < specialists.size() and count >= 8:
			role = specialists[i]
		else:
			role = _random_line_role()
		# Most warriors are young; a few have served for a century or more.
		var age_years := rng.randi_range(60, 200) if c.number == 1 else 22 + floori(pow(rng.randf(), 3.0) * 120.0)
		var w := make_warrior(role, _random_world_id(), age_years * 12)
		w.months_service = maxi(0, (age_years - 20) * 12)
		if c.number == 1:
			w.months_service = maxi(w.months_service, Warrior.VETERAN_MONTHS)
		c.warriors.append(w)


func _random_line_role() -> Warrior.Role:
	var r := rng.randf()
	if r < 0.5:
		return Warrior.Role.LINE
	if r < 0.7:
		return Warrior.Role.ASSAULT
	if r < 0.85:
		return Warrior.Role.HEAVY
	return Warrior.Role.SCOUT


func _random_world_id() -> String:
	return sector.world_order[rng.randi_range(0, sector.world_order.size() - 1)]


func make_warrior(role: Warrior.Role, homeworld: String, age_months: int) -> Warrior:
	var w := Warrior.new()
	w.id = _next_id
	_next_id += 1
	w.name = NameGen.warrior_name(rng)
	w.role = role
	w.homeworld = homeworld
	w.age_months = age_months
	var world := sector.get_world(homeworld)
	if world and rng.randf() < 0.5:
		w.traits.append(World.CULTURE_TRAITS.get(world.culture, ""))
	return w


# --- Saving ------------------------------------------------------------------

func to_dict() -> Dictionary:
	var worlds := {}
	for w in sector.all_worlds():
		worlds[w.id] = w.state_to_dict()
	return {
		"version": SAVE_VERSION,
		"sector_path": sector_path,
		"start_year": start_year,
		"month_index": month_index,
		"next_id": _next_id,
		# 64-bit values don't survive JSON numbers, so they are stored as text.
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
		"chronicle": chronicle,
		"worlds": worlds,
		"order": order.to_dict(),
	}


static func from_dict(d: Dictionary) -> GameState:
	var gs := GameState.new()
	gs.sector_path = d["sector_path"]
	gs.sector = Sector.load_from_file(gs.sector_path)
	for id in d["worlds"]:
		var w := gs.sector.get_world(id)
		if w:
			w.load_state(d["worlds"][id])
	gs.start_year = int(d["start_year"])
	gs.month_index = int(d["month_index"])
	gs._next_id = int(d["next_id"])
	gs.rng.seed = String(d["rng_seed"]).to_int()
	gs.rng.state = String(d["rng_state"]).to_int()
	gs.chronicle.assign(d["chronicle"])
	gs.order = Order.from_dict(d["order"])
	return gs


# --- Time and logging --------------------------------------------------------

func year() -> int:
	return start_year + floori(month_index / 12.0)


func month() -> int:
	return month_index % 12 + 1


func date_string() -> String:
	return "Year %d, month %d" % [year(), month()]


func log_event(text: String) -> void:
	chronicle.append("%s: %s" % [date_string(), text])


# --- Player actions ----------------------------------------------------------

## Send a cohort to another world. Returns the travel time, or -1 if it can't go.
func move_cohort(c: Cohort, destination: String) -> int:
	if c.is_travelling() or destination == c.location:
		return -1
	var months := sector.travel_months(c.location, destination)
	if months < 0:
		return -1
	c.destination = destination
	c.months_to_arrive = months
	c.travel_total = months
	log_event("The %s sets out for %s (%d months)." % [c.display_name(), sector.get_world(destination).name, months])
	changed.emit()
	return months


## Bond up to `count` candidates with Vael cultures. Returns how many survived.
func bond_candidates(count: int) -> int:
	if order.strain == CampaignSettings.Strain.BARREN:
		log_event("Bonding is impossible: the Vael line is barren.")
		changed.emit()
		return 0
	var survived := 0
	var died := 0
	count = mini(count, mini(order.candidates.size(), order.vael_cultures))
	for i in count:
		var w: Warrior = order.candidates.pop_front()
		order.vael_cultures -= 1
		var rejection: float = BONDING_REJECTION[order.strain]
		if w.traits.has("Unsteady"):
			rejection += 0.1
		if w.traits.has("Trial-hardened"):
			rejection -= 0.05
		if rng.randf() < rejection:
			died += 1
			continue
		order.novices.append({
			"warrior": w,
			"months_left": NOVITIATE_MIN_MONTHS + rng.randi_range(0, NOVITIATE_EXTRA_MONTHS),
		})
		survived += 1
	if count > 0:
		var text := "%d candidates were bonded. %d survived the Vael and entered the novitiate." % [count, survived]
		if died > 0:
			text += " %d died in the bonding." % died
		log_event(text)
	changed.emit()
	return survived


func raise_cohort() -> Cohort:
	if order.credits < RAISE_COHORT_COST:
		return null
	order.credits -= RAISE_COHORT_COST
	var c := Cohort.create(order.cohorts.size() + 1, order.home_world)
	order.cohorts.append(c)
	var text := "The %s is raised." % c.display_name()
	if order.cohorts.size() > SIZE_CAP_COHORTS:
		text += " The Assembly notes that the order now exceeds its Charter."
	log_event(text)
	changed.emit()
	return c


## Move fit veterans from a cohort into the First Cohort. Returns how many moved.
func promote_veterans(from: Cohort) -> int:
	var first := order.cohort(1)
	if first == null or from == first or from.location != first.location or from.is_travelling() or first.is_travelling():
		return 0
	var moved := 0
	for w in from.warriors.duplicate():
		if first.free_places() <= 0:
			break
		if w.is_veteran() and w.is_fit() and w.role != Warrior.Role.STRAINKEEPER:
			from.warriors.erase(w)
			first.warriors.append(w)
			moved += 1
	if moved > 0:
		log_event("%d veterans of the %s join the First Cohort." % [moved, from.display_name()])
	changed.emit()
	return moved


func set_trials(t: Order.Trials) -> void:
	order.trials = t
	changed.emit()


# --- Charter -----------------------------------------------------------------

## The clauses of the Charter of Arms, whether each is kept, and what it does.
func charter_clauses() -> Array[Dictionary]:
	var extra := order.cohorts.size() - SIZE_CAP_COHORTS
	return [
		{
			"name": "Size cap: %d cohorts" % SIZE_CAP_COHORTS,
			"status": "broken" if extra > 0 else "kept",
			"note": "%d cohorts raised" % order.cohorts.size(),
			"effect": "Each cohort over the cap costs 1 standing every month. An order under %d warriors looks harmless and slowly gains standing (up to 80)." % HARMLESS_BELOW,
		},
		{
			"name": "Recruit only from granted worlds",
			"status": "kept",
			"note": "%d worlds granted" % _recruiting_world_count(),
			"effect": "Recruiting elsewhere will anger that world and the Assembly. Not possible yet.",
		},
		{
			"name": "Protect Concord worlds",
			"status": "strained" if _worlds_under_heavy_threat() > 0 else "kept",
			"note": "%d worlds under heavy threat" % _worlds_under_heavy_threat(),
			"effect": "Each world with a threat over 50 costs 0.2 standing a month. A world lost to the Bloom costs 5.",
		},
		{
			"name": "Answer the Assembly's summons",
			"status": "kept",
			"note": "No summons yet",
			"effect": "Refusing a call to war will cost standing. Arrives with contracts.",
		},
	]


func _recruiting_world_count() -> int:
	var n := 0
	for w in sector.all_worlds():
		if w.recruiting:
			n += 1
	return n


func _worlds_under_heavy_threat() -> int:
	var n := 0
	for w in sector.all_worlds():
		if w.in_bloom or (w.has_threat() and w.threat > 50.0):
			n += 1
	return n


# --- The monthly turn --------------------------------------------------------

func end_turn() -> void:
	_advance_travel()
	_age_and_heal()
	_grow_vael()
	_economy()
	_recruit_candidates()
	_advance_novitiate()
	_update_threats()
	_apply_charter()
	month_index += 1
	changed.emit()


func _advance_travel() -> void:
	for c in order.cohorts:
		if not c.is_travelling():
			continue
		c.months_to_arrive -= 1
		if c.months_to_arrive <= 0:
			c.location = c.destination
			c.destination = ""
			c.months_to_arrive = 0
			log_event("The %s arrives at %s." % [c.display_name(), sector.get_world(c.location).name])


func _age_and_heal() -> void:
	for w in order.all_warriors():
		w.age_months += 1
		w.months_service += 1
		if w.wounded_months > 0:
			w.wounded_months -= 1
	for n in order.novices:
		n["warrior"].age_months += 1
	for w in order.candidates:
		w.age_months += 1


func _grow_vael() -> void:
	order.vael_progress += vael_per_year() / 12.0
	while order.vael_progress >= 1.0:
		order.vael_progress -= 1.0
		order.vael_cultures += 1


func monthly_tithe() -> int:
	return roundi(TITHE_AT_FULL_STANDING * order.charter_standing / 100.0)


func monthly_upkeep() -> int:
	return roundi(order.total_warriors() * UPKEEP_PER_WARRIOR + order.novices.size() * UPKEEP_PER_NOVICE)


func monthly_materiel() -> int:
	return MATERIEL_FROM_FORGES - ceili(order.total_warriors() / 60.0)


## Vael cultures the Strainkeepers grow per year at the current strength.
func vael_per_year() -> float:
	return order.count_role(Warrior.Role.STRAINKEEPER) * VAEL_PER_KEEPER_PER_YEAR * STRAIN_YIELD[order.strain]


func _economy() -> void:
	order.credits += monthly_tithe() - monthly_upkeep()
	order.materiel += monthly_materiel()
	order.materiel = maxi(order.materiel, 0)
	if order.credits < 0:
		order.charter_standing -= 1.0
		if month() == 1:
			log_event("The order is in debt and has started requisitioning from Concord worlds.")


func _recruit_candidates() -> void:
	for world in sector.all_worlds():
		if not world.recruiting or world.in_bloom or world.loyalty < 30.0:
			continue
		var per_year: float = clampf(world.population / 300.0, 1.0, 12.0) * TRIAL_YIELD[order.trials]
		var expected := per_year / 12.0
		var count := floori(expected)
		if rng.randf() < expected - count:
			count += 1
		for i in count:
			if order.candidates.size() >= CANDIDATE_POOL_CAP:
				return
			var w := make_warrior(Warrior.Role.LINE, world.id, rng.randi_range(14, 18) * 12)
			if order.trials == Order.Trials.HARSH:
				w.traits.append("Trial-hardened")
			elif order.trials == Order.Trials.LENIENT and rng.randf() < 0.25:
				w.traits.append("Unsteady")
			order.candidates.append(w)


func _advance_novitiate() -> void:
	var finished: Array[Dictionary] = []
	for n in order.novices:
		n["months_left"] = maxi(0, n["months_left"] - 1)
		if n["months_left"] == 0:
			finished.append(n)
	var placed := 0
	for n in finished:
		var target := _cohort_with_most_room()
		if target == null:
			continue
		var w: Warrior = n["warrior"]
		w.role = _role_needed(target)
		target.warriors.append(w)
		order.novices.erase(n)
		placed += 1
	if placed > 0:
		log_event("%d novices complete the novitiate and join the line." % placed)


## The cohort novices should join: the emptiest one that is not travelling.
## The First Cohort only takes veterans, by promotion.
func _cohort_with_most_room() -> Cohort:
	var best: Cohort = null
	for c in order.cohorts:
		if c.number == 1 or c.is_travelling() or c.free_places() <= 0:
			continue
		if best == null or c.free_places() > best.free_places():
			best = c
	return best


func _role_needed(c: Cohort) -> Warrior.Role:
	if c.count_role(Warrior.Role.STRAINKEEPER) == 0:
		return Warrior.Role.STRAINKEEPER
	if c.count_role(Warrior.Role.ARTIFICER) == 0:
		return Warrior.Role.ARTIFICER
	return _random_line_role()


func _update_threats() -> void:
	for world in sector.all_worlds():
		if world.in_bloom:
			if rng.randf() < BLOOM_SPREAD_CHANCE:
				_spread_bloom_from(world)
			continue
		if not world.has_threat():
			continue
		var suppression := 0.0
		var defenders: Array[Cohort] = []
		for c in order.cohorts:
			if not c.is_travelling() and c.location == world.id and c.fit_strength() > 0:
				suppression += c.fit_strength() * SUPPRESSION_PER_WARRIOR
				defenders.append(c)
		world.threat += THREAT_GROWTH[world.threat_kind] - suppression
		for c in defenders:
			_skirmish_losses(c, world)
		if world.threat <= 0.0:
			var who := defenders[0].display_name() if not defenders.is_empty() else "time"
			log_event("The %s threat at %s is broken by the %s." % [World.THREAT_NAMES[world.threat_kind], world.name, who])
			_opinions_after_victory(world.threat_kind)
			world.clear_threat()
			world.loyalty = minf(100.0, world.loyalty + 5.0)
			order.renown += 3
		elif world.threat >= 100.0:
			if world.threat_kind == World.THREAT_BLOOM:
				world.in_bloom = true
				world.recruiting = false
				world.loyalty = 0.0
				world.threat = 100.0
				order.charter_standing -= 5.0
				order.change_opinion(Factions.LEVY, -5.0)
				order.change_opinion(Factions.SISTERS, -3.0)
				log_event("%s is in bloom. The world is lost to the fungus." % world.name)
			else:
				world.threat = 100.0
				world.loyalty = maxf(0.0, world.loyalty - 2.0)
				order.charter_standing -= 0.5
		elif world.threat > 50.0:
			world.loyalty = maxf(0.0, world.loyalty - 1.0)
			order.charter_standing -= 0.2
	if rng.randf() < NEW_THREAT_CHANCE:
		_spawn_threat()


func _opinions_after_victory(kind: String) -> void:
	match kind:
		World.THREAT_RAIDERS:
			order.change_opinion(Factions.LEVY, 3.0)
		World.THREAT_VASHARI:
			order.change_opinion(Factions.LEVY, 2.0)
			order.change_opinion(Factions.VASHARI, -4.0)
		World.THREAT_BLOOM:
			order.change_opinion(Factions.LEVY, 4.0)
			order.change_opinion(Factions.SISTERS, 2.0)


func _skirmish_losses(c: Cohort, world: World) -> void:
	if rng.randf() >= world.threat / 300.0:
		return
	var fit: Array[Warrior] = []
	for w in c.warriors:
		if w.is_fit():
			fit.append(w)
	if fit.is_empty():
		return
	var victim: Warrior = fit[rng.randi_range(0, fit.size() - 1)]
	var fighter: Warrior = fit[rng.randi_range(0, fit.size() - 1)]
	fighter.kills += rng.randi_range(1, 4)
	if rng.randf() < 0.5:
		victim.wounded_months = rng.randi_range(2, 8)
		log_event("%s of the %s is wounded at %s." % [victim.name, c.display_name(), world.name])
		return
	c.warriors.erase(victim)
	var text := "%s of the %s falls at %s." % [victim.name, c.display_name(), world.name]
	if c.count_role(Warrior.Role.STRAINKEEPER) > 0 and rng.randf() < 0.6:
		order.vael_cultures += 1
		text += " A Strainkeeper recovers the Vael culture."
	log_event(text)


func _spread_bloom_from(world: World) -> void:
	var options: Array[World] = []
	for id in sector.neighbours(world.id):
		var n := sector.get_world(id)
		if not n.in_bloom and n.threat_kind != World.THREAT_BLOOM:
			options.append(n)
	if options.is_empty():
		return
	var target: World = options[rng.randi_range(0, options.size() - 1)]
	target.threat_kind = World.THREAT_BLOOM
	target.threat = maxf(target.threat, 10.0)
	log_event("Spores from %s have reached %s." % [world.name, target.name])


func _spawn_threat() -> void:
	var calm: Array[World] = []
	for w in sector.all_worlds():
		if not w.has_threat() and not w.in_bloom:
			calm.append(w)
	if calm.is_empty():
		return
	var target: World = calm[rng.randi_range(0, calm.size() - 1)]
	target.threat_kind = World.THREAT_VASHARI if rng.randf() < 0.4 else World.THREAT_RAIDERS
	target.threat = 15.0
	log_event("%s sighted near %s." % [World.THREAT_NAMES[target.threat_kind], target.name])


func _apply_charter() -> void:
	var extra := order.cohorts.size() - SIZE_CAP_COHORTS
	if extra > 0:
		order.charter_standing -= 1.0 * extra
		order.change_opinion(Factions.SISTERS, -1.0 * extra)
	if order.total_warriors() < HARMLESS_BELOW:
		if order.charter_standing < 80.0:
			order.charter_standing += 0.2
		order.change_opinion(Factions.SISTERS, 0.1)
	order.charter_standing = clampf(order.charter_standing, 0.0, 100.0)
	if order.charter_standing <= 0.0 and not order.oathbreaker:
		order.oathbreaker = true
		log_event("The Assembly revokes the order's Charter. You are Oathbreakers now.")
