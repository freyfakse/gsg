class_name GameState
extends RefCounted
## The whole campaign and the rules that advance it one month at a time.
##
## Everything here is plain logic with no UI, so it can be tested headless.
## Cohorts that reach a besieged world can fight a battle for it (see Siege).
## Cohorts merely stationed at a threatened world still push the threat down
## month by month and occasionally take losses.

signal changed

# --- Balance numbers, gathered here so they are easy to tune ----------------

const SIZE_CAP_COHORTS := 10
## Below this many warriors the order looks harmless and gains standing.
const HARMLESS_BELOW := 300
## The Assembly pays for the swords it can call on, up to the size cap.
const TITHE_BASE := 300
const TITHE_PER_WARRIOR := 1.0
const TITHE_WARRIORS_CAP := 660
const UPKEEP_PER_WARRIOR := 1.0
const UPKEEP_PER_NOVICE := 0.5
const RAISE_COHORT_COST := 250
## Veterans it takes to found the First Cohort, and what that costs.
const FIRST_COHORT_VETERANS := 20
const FIRST_COHORT_COST := 600
## Share of a ship's or a weapon's materiel won back when it is broken up.
const SALVAGE_SHARE := 0.5
## Materiel that comes in without a forge.
const MATERIEL_BASE := 8
## Placeholder benefits of a home world, until planets get proper holdings.
const HOME_WORLD_MATERIEL := 10
const HOME_WORLD_RECRUIT_MULT := 2.0
## Ships a planet-based order starts with, by Strength setting.
const HOMEWORLD_START_SHIPS := [3, 2, 1]

## Warriors each cohort can retrain a month to fit its planned makeup.
const RETRAIN_PER_MONTH := 4

const VAEL_PER_KEEPER_PER_YEAR := 1.5
const STRAIN_YIELD := [1.0, 0.5, 0.0]
const BONDING_REJECTION := [0.10, 0.35, 1.0]
const NOVITIATE_MIN_MONTHS := 12
const NOVITIATE_EXTRA_MONTHS := 12
const CANDIDATE_POOL_CAP := 60
const TRIAL_YIELD := [1.5, 1.0, 0.5]

## Commanderies the Navy lets an order have, and what each one over that
## costs in its opinion every month.
const NAVY_TOLERATES_CAPITALS := 1
const NAVY_UNEASE_PER_CAPITAL := 0.5
## What a battle fought beside the Navy does for its opinion.
const NAVY_LIKES_COMPANY := 1.0
const THREAT_GROWTH := {"bloom": 2.5, "vashari": 1.2, "raiders": 1.5}
const SUPPRESSION_PER_WARRIOR := 0.12
const BLOOM_SPREAD_CHANCE := 0.08
const NEW_THREAT_CHANCE := 0.15
## Which threats appear out of nowhere, and how often each does.
const NEW_THREATS := {World.THREAT_RAIDERS: 0.5, World.THREAT_VASHARI: 0.35, World.THREAT_BLOOM: 0.15}

## Share of a squad's fallen who die; the rest are wounded. Losing the field
## means leaving more of them behind.
const BATTLE_DEATH_SHARE := 0.5
const BATTLE_DEATH_SHARE_LOST := 0.75
const VAEL_RECOVERY_CHANCE := 0.6
## A threat that survives a battle never drops below this.
const THREAT_AFTER_DEFEAT_MIN := 5.0
const LOYALTY_LOST_ON_DEFEAT := 3.0
const LEVY_RECOVERY_PER_MONTH := 0.05
## Share of a garrison that a full threat wears down each month.
const LEVY_WEAR_AT_FULL_THREAT := 0.06
## Damage each Levy battery does to the enemy fleet above it in a month.
const BATTERY_DAMAGE_PER_MONTH := [8, 16]
## With the orbit clear, a garrison this strong beats back a threat this small.
const LEVY_MOPS_UP_AT := 0.5
const LEVY_MOPS_UP_BELOW := 25.0
const LEVY_SUPPRESSION := 1.5
## Threats that can't grow while the order's ships hold a clear orbit.
const CAN_BLOCKADE := [World.THREAT_RAIDERS, World.THREAT_BLOOM]
## Repairs of a ship reduced to a wreck, as a share of building it anew.
const REPAIR_SHARE := 0.5
## Chance for a warrior aboard a lost ship to reach the world below.
const ESCAPE_CHANCE := 0.5

## What a new order is given, by CampaignSettings.Founding.
const FOUNDINGS := [
	{"warriors": 50, "credits": 2500, "materiel": 300, "cultures": 30, "renown": 20, "standing": 70.0},
	{"warriors": 40, "credits": 1500, "materiel": 200, "cultures": 20, "renown": 10, "standing": 60.0},
	{"warriors": 30, "credits": 900, "materiel": 130, "cultures": 14, "renown": 0, "standing": 50.0},
]
## Share of the founders who are veterans lent by other orders.
const FOUNDING_VETERANS := 0.25
## How often threats appear, how fast they grow and how big the first ones
## are, by CampaignSettings.Danger.
const DANGER_CHANCE := [0.7, 1.0, 1.35]
const DANGER_GROWTH := [0.8, 1.0, 1.2]
const DANGER_AT_START := [0.6, 1.0, 1.4]

var rng := RandomNumberGenerator.new()
var sector: Sector
var order: Order
var navy: Navy
## What the Navy did this month, for the player to see at once.
var news: Array[String] = []
var start_year: int = 312
var danger: CampaignSettings.Danger = CampaignSettings.Danger.TROUBLED
## Whether the player still has to be shown how it all begins.
var opening: bool = false
## Months since the campaign began.
var month_index: int = 0
## Newest entries last.
var chronicle: Array[String] = []
## Besieged worlds the order has just reached and not yet decided about.
var pending_sieges: Array[String] = []
## Worlds where the order's ships face an enemy fleet, likewise.
var pending_orbits: Array[String] = []
var _next_id: int = 1
var _next_ship_id: int = 1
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
	o.cast = Cast.opening(gs.rng.seed)
	gs.order = o
	# The home world always grants recruits to its order.
	gs.sector.get_world(o.home_world).recruiting = true

	if settings.established:
		gs._set_up_established(settings)
	else:
		gs._found_order(settings)
	for w in gs.sector.all_worlds():
		gs._gather_fleet(w)
	gs.navy = Navy.create(gs)

	if settings.established:
		gs.log_event("%s takes up its Writ in the year %d. %d warriors answer the muster." % [o.name, gs.start_year, o.total_warriors()])
	else:
		gs.log_event("The Assembly charters %s in the year %d. %d warriors swear to it at %s." % [o.name_in_text(), gs.start_year, o.total_warriors(), gs.sector.get_world(o.home_world).name])
	if settings.strain == CampaignSettings.Strain.BARREN:
		gs.log_event("The Strainkeepers report the Vael line is barren. No new warrior can ever be bonded.")
	return gs


## A new order: one cohort, one frigate, and a headquarters with everything
## still to be built.
func _found_order(settings: CampaignSettings) -> void:
	var given: Dictionary = FOUNDINGS[settings.founding]
	order.credits = given["credits"]
	order.materiel = given["materiel"]
	order.renown = given["renown"]
	order.charter_standing = given["standing"]
	order.vael_cultures = given["cultures"]
	order.strain = CampaignSettings.Strain.HEALTHY
	danger = settings.danger
	opening = true
	for w in sector.all_worlds():
		w.threat *= DANGER_AT_START[danger]
		if w.id == order.home_world:
			w.clear_threat()  # nobody founds an order under siege
	# There is no First Cohort until the order has earned one.
	var c := Cohort.create(2, order.home_world)
	order.cohorts.append(c)
	_populate_cohort(c, given["warriors"])
	for i in c.warriors.size():
		var w := c.warriors[i]
		var years := rng.randi_range(25, 60) if i < roundi(c.warriors.size() * FOUNDING_VETERANS) else rng.randi_range(1, 8)
		w.months_service = years * 12
		w.age_months = (20 + years) * 12
	var fleet := settings.base == CampaignSettings.Base.FLEET
	order.hq = Hq.founded(fleet, _spare_ship_name(Ship.CAPITAL))
	var ship := _design_ship(order.home_world, Ship.FRIGATE)
	order.ships.append(ship)
	if fleet:
		c.ship_id = ship.id


## A name no ship of the order has, for a hull of its headquarters.
func _spare_ship_name(hull: String) -> String:
	var dice := RandomNumberGenerator.new()
	var taken: Array = (order.ships + order.shipyard).map(func(s): return s.name)
	if order.hq:
		taken += order.hq.sections.map(func(s): return s["name"])
	dice.seed = hash([rng.seed, "hearthship", taken.size()])
	return ShipNames.pick(hull, taken, dice)


## An order that has stood for long, at the strength of a preset.
func _set_up_established(settings: CampaignSettings) -> void:
	match settings.situation:
		CampaignSettings.Situation.GOOD:
			order.credits = 3000; order.materiel = 400; order.renown = 50; order.charter_standing = 75.0
		CampaignSettings.Situation.RECOVERING:
			order.credits = 1500; order.materiel = 250; order.renown = 25; order.charter_standing = 55.0
		CampaignSettings.Situation.DOUBT:
			order.credits = 600; order.materiel = 120; order.renown = 10; order.charter_standing = 35.0
	order.vael_cultures = [20, 8, 0][settings.strain]

	for n in range(1, SIZE_CAP_COHORTS + 1):
		var c := Cohort.create(n, order.home_world)
		order.cohorts.append(c)
		var fill := 0.0
		match settings.strength:
			CampaignSettings.Strength.FULL: fill = 0.9
			CampaignSettings.Strength.HALF: fill = 0.5
			CampaignSettings.Strength.SURVIVORS: fill = 0.45 if n <= 2 else 0.0
		_populate_cohort(c, roundi(c.capacity * fill))
	_create_starting_fleet(settings.strength)
	order.hq = Hq.established(settings.base == CampaignSettings.Base.FLEET, order.berths_needed(), _spare_ship_name(Ship.CAPITAL))


## Planet-based orders start with 1 to 3 ships depending on strength, docked at
## home with every cohort on the ground. Fleet-based orders have a ship for
## every cohort, and start with each cohort aboard its own ship.
func _create_starting_fleet(strength: CampaignSettings.Strength) -> void:
	if order.base == CampaignSettings.Base.FLEET:
		for c in order.cohorts:
			var ship := _new_ship(order.home_world)
			c.ship_id = ship.id
	else:
		for i in HOMEWORLD_START_SHIPS[strength]:
			_new_ship(order.home_world)


## A ship ready for service.
func _new_ship(world_id: String) -> Ship:
	var ship := _design_ship(world_id, Ship.CRUISER)
	order.ships.append(ship)
	return ship


## A ship that is not part of the fleet yet.
func _design_ship(world_id: String, hull: String) -> Ship:
	var ship := Ship.new()
	ship.id = _next_ship_id
	_next_ship_id += 1
	ship.hull = hull
	# Its own dice, so that a name never changes what else happens.
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([rng.seed, ship.id])
	ship.name = ShipNames.pick(hull, (order.ships + order.shipyard).map(func(s): return s.name), dice)
	ship.location = world_id
	return ship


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
		"danger": danger,
		"opening": opening,
		"month_index": month_index,
		"next_id": _next_id,
		"next_ship_id": _next_ship_id,
		# 64-bit values don't survive JSON numbers, so they are stored as text.
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
		"chronicle": chronicle,
		"pending_sieges": pending_sieges,
		"pending_orbits": pending_orbits,
		"worlds": worlds,
		"navy": navy.to_dict(),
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
	gs.danger = int(d.get("danger", CampaignSettings.Danger.TROUBLED)) as CampaignSettings.Danger
	gs.opening = bool(d.get("opening", false))
	gs.month_index = int(d["month_index"])
	gs._next_id = int(d["next_id"])
	gs.rng.seed = String(d["rng_seed"]).to_int()
	gs.rng.state = String(d["rng_state"]).to_int()
	gs.chronicle.assign(d["chronicle"])
	gs.pending_sieges.assign(d.get("pending_sieges", []))
	gs.pending_orbits.assign(d.get("pending_orbits", []))
	gs.order = Order.from_dict(d["order"])
	gs._next_ship_id = int(d.get("next_ship_id", 1))
	for ship in gs.order.ships:
		gs._restore_route(ship)
	if not d["order"].has("ships"):
		# Saves from before ships existed.
		gs._create_starting_fleet(CampaignSettings.Strength.HALF)
	# Saves from before threats had fleets.
	for w in gs.sector.all_worlds():
		if w.fleet_level == 0:
			gs._gather_fleet(w)
	gs.navy = Navy.create(gs)
	if d.has("navy"):
		gs.navy.load_state(d["navy"])
	return gs


## Journeys saved before ships kept their route, or on a map that has changed
## since, take today's quickest way with the months they had left.
func _restore_route(ship: Ship) -> void:
	if not ship.is_travelling():
		return
	var whole := ship.route.size() > 1
	for i in ship.route.size() - 1:
		whole = whole and not sector.lane_between(ship.route[i], ship.route[i + 1]).is_empty()
	if whole and sector.route_months(ship.route, ship.speed()) == ship.travel_total:
		return
	ship.route = sector.route(ship.location, ship.destination, ship.speed())
	ship.travel_total = sector.route_months(ship.route, ship.speed())
	ship.months_to_arrive = clampi(ship.months_to_arrive, 1, ship.travel_total)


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

## How a ship would get to a world: {"route", "travelled", "months"}, where
## "travelled" is how much of the route is already behind it. Empty if it can't.
##
## A ship under way can turn off at the next world, or turn back on the lane it
## is on, whichever is quicker.
func plan_journey(ship: Ship, destination: String) -> Dictionary:
	var options: Array[Dictionary] = []
	var speed := ship.speed()
	if not ship.is_travelling():
		options.append(_journey(sector.route(ship.location, destination, speed), 0, speed))
	else:
		var at := sector.place_on_route(ship.route, ship.months_travelled(), speed)
		var done := int(at["done"])
		var left: int = at["months"] - done
		if done == 0:
			options.append(_journey(sector.route(at["from"], destination, speed), 0, speed))
		else:
			options.append(_journey(_through(at["from"], sector.route(at["to"], destination, speed)), done, speed))
			options.append(_journey(_through(at["to"], sector.route(at["from"], destination, speed)), left, speed))
	var best := {}
	for option in options:
		if not option.is_empty() and (best.is_empty() or option["months"] < best["months"]):
			best = option
	return best


func _through(first: String, rest: Array[String]) -> Array[String]:
	var out: Array[String] = []
	if not rest.is_empty():
		out.append(first)
		out.append_array(rest)
	return out


func _journey(route: Array[String], travelled: int, speed: float) -> Dictionary:
	if route.is_empty():
		return {}
	return {"route": route, "travelled": travelled, "months": sector.route_months(route, speed) - travelled}


## Send a ship to another world, or change where it is going. Returns the
## travel time, or -1 if it can't go. 0 means it stops where it is.
func move_ship(ship: Ship, destination: String) -> int:
	if destination == (ship.destination if ship.is_travelling() else ship.location):
		return -1
	var plan := plan_journey(ship, destination)
	if plan.is_empty():
		return -1
	var months: int = plan["months"]
	if ship.is_travelling():
		var passing := ship.months_travelled() > 0
		if months == 0:
			log_event("The %s breaks off and holds at %s." % [ship.name, sector.get_world(destination).name])
			_arrive(ship, destination, passing)
		else:
			_set_course(ship, plan)
			log_event("The %s changes course for %s (%d months)." % [ship.name, sector.get_world(destination).name, months])
		changed.emit()
		return months
	_set_course(ship, plan)
	var cargo := order.cohorts_aboard(ship)
	var text := "The %s sets out for %s (%d months)" % [ship.name, sector.get_world(destination).name, months]
	if cargo.is_empty():
		text += ", empty."
	else:
		var names: Array[String] = []
		for c in cargo:
			names.append(c.display_name())
		text += " carrying the %s." % ", ".join(names)
	log_event(text)
	changed.emit()
	return months


func _set_course(ship: Ship, plan: Dictionary) -> void:
	ship.route.assign(plan["route"])
	ship.location = ship.route[0]
	ship.destination = ship.route[-1]
	ship.months_to_arrive = plan["months"]
	ship.travel_total = plan["travelled"] + plan["months"]


func _arrive(ship: Ship, world_id: String, ask_what_to_do := true) -> void:
	var at := ship.route.find(world_id)
	if at > 0:
		ship.came_from = ship.route[at - 1]
	elif ship.location != world_id:
		ship.came_from = ship.location
	ship.location = world_id
	ship.destination = ""
	ship.months_to_arrive = 0
	ship.travel_total = 0
	ship.route.clear()
	if not ask_what_to_do:
		return
	if sector.get_world(world_id).is_contested():
		_ask_about_orbit(world_id)
	elif not order.cohorts_aboard(ship).is_empty():
		_ask_about_siege(world_id)


func _ask_about_siege(world_id: String) -> void:
	if not pending_sieges.has(world_id):
		pending_sieges.append(world_id)


func _ask_about_orbit(world_id: String) -> void:
	if not pending_orbits.has(world_id):
		pending_orbits.append(world_id)


## Ships on their way to a world, soonest first.
func ships_bound_for(world_id: String) -> Array[Ship]:
	var out: Array[Ship] = []
	for ship in order.ships:
		if ship.destination == world_id:
			out.append(ship)
	out.sort_custom(func(a, b): return a.months_to_arrive < b.months_to_arrive)
	return out


## Why nobody can go between a world and its orbit, or "" if they can.
func landing_problem(world_id: String) -> String:
	var world := sector.get_world(world_id)
	return "Enemy ships hold the orbit of %s." % world.name if world and world.is_contested() else ""


## Why a cohort can't board a ship, or "" if it can.
func load_problem(c: Cohort, ship: Ship) -> String:
	if c.is_aboard():
		return "The %s is already aboard a ship." % c.display_name()
	if ship.is_travelling():
		return "The %s is under way." % ship.name
	if c.location != ship.location:
		return "The %s is not at %s." % [c.display_name(), sector.get_world(ship.location).name]
	if landing_problem(ship.location) != "":
		return landing_problem(ship.location)
	if c.strength() == 0:
		return "The %s has no warriors." % c.display_name()
	if order.space_used(ship) + c.strength() > ship.capacity:
		return "The %s has room for %d more warriors." % [ship.name, ship.capacity - order.space_used(ship)]
	return ""


func load_cohort(c: Cohort, ship: Ship) -> bool:
	if load_problem(c, ship) != "":
		return false
	c.ship_id = ship.id
	changed.emit()
	return true


## Why cohorts can't land from a ship, or "" if they can.
func unload_problem(ship: Ship) -> String:
	if ship.is_travelling():
		return "The %s is under way." % ship.name
	return landing_problem(ship.location)


func unload_cohort(c: Cohort) -> bool:
	var ship := order.ship(c.ship_id)
	if ship == null or unload_problem(ship) != "":
		return false
	c.ship_id = 0
	c.location = ship.location
	changed.emit()
	return true


func unload_all(ship: Ship) -> int:
	var n := 0
	for c in order.cohorts_aboard(ship):
		if unload_cohort(c):
			n += 1
	return n


## Where a cohort is: its world, or its ship's orbit. "" while travelling.
func cohort_world(c: Cohort) -> String:
	if not c.is_aboard():
		return c.location
	var ship := order.ship(c.ship_id)
	if ship == null or ship.is_travelling():
		return ""
	return ship.location


func cohort_in_transit(c: Cohort) -> bool:
	return cohort_world(c) == ""


## Cohorts standing on a world, ready to fight.
func cohorts_on_ground(world_id: String) -> Array[Cohort]:
	var out: Array[Cohort] = []
	for c in order.cohorts:
		if not c.is_aboard() and c.location == world_id:
			out.append(c)
	return out


func ships_at(world_id: String) -> Array[Ship]:
	var out: Array[Ship] = []
	for ship in order.ships:
		if not ship.is_travelling() and ship.location == world_id:
			out.append(ship)
	return out


## Price and building time of a new ship: {"credits", "materiel", "months"}.
func ship_cost(fittings: Array[String], hull := Ship.CRUISER) -> Dictionary:
	var cost := _fittings_cost(fittings)
	for key in cost:
		cost[key] += Ship.HULLS[hull][key]
	return cost


## Refits only charge for what is added. Taking fittings out is free, but
## still takes a month and refunds nothing.
func refit_cost(ship: Ship, fittings: Array[String]) -> Dictionary:
	var added := fittings.duplicate()
	for f in ship.fittings:
		added.erase(f)
	var cost := _fittings_cost(added)
	cost["months"] = maxi(1, cost["months"])
	return cost


func _fittings_cost(fittings: Array[String]) -> Dictionary:
	var cost := {"credits": 0, "materiel": 0, "months": 0}
	for f in fittings:
		for key in cost:
			cost[key] += Ship.FITTINGS[f][key]
	return cost


func _yard_problem(hull: String, fittings: Array[String], cost: Dictionary) -> String:
	var slots: int = Ship.HULLS[hull]["slots"]
	if fittings.size() > slots:
		return "A %s has room for %d fitting%s." % [String(Ship.HULLS[hull]["name"]).to_lower(), slots, "" if slots == 1 else "s"]
	if order.credits < cost["credits"]:
		return "Not enough credits."
	if order.materiel < cost["materiel"]:
		return "Not enough materiel."
	return dock_space_problem()


## Why the shipyards can't take in another ship, or "" if they can.
func dock_space_problem() -> String:
	if not order.hq.has_room(Hq.SHIPYARD):
		return "It takes a shipyard at headquarters."
	if order.shipyard.size() >= order.hq.output(Hq.SHIPYARD):
		return "Every shipyard is busy."
	return ""


## Why a ship like this can't be built, or "" if it can.
func build_problem(fittings: Array[String], hull := Ship.CRUISER) -> String:
	return _yard_problem(hull, fittings, ship_cost(fittings, hull))


## Starts building a ship at home. It joins the fleet when the yard is done.
func build_ship(fittings: Array[String] = [], hull := Ship.CRUISER) -> Ship:
	if build_problem(fittings, hull) != "":
		return null
	var cost := ship_cost(fittings, hull)
	order.credits -= cost["credits"]
	order.materiel -= cost["materiel"]
	var ship := _lay_down(fittings, hull)
	log_event("Work begins on the %s, a %s, at %s (%d months)." % [ship.name, ship.hull_name().to_lower(), sector.get_world(order.home_world).name, ship.yard_months])
	changed.emit()
	return ship


func _lay_down(fittings: Array[String], hull := Ship.CRUISER) -> Ship:
	var ship := _design_ship(order.home_world, hull)
	ship.fittings = fittings.duplicate()
	ship.yard_months = ship_cost(fittings, hull)["months"]
	order.shipyard.append(ship)
	return ship


## Why a ship can't enter the yard at all, or "" if it can.
func dock_problem(ship: Ship) -> String:
	if ship.is_travelling() or ship.location != order.home_world:
		return "The yard is at %s." % sector.get_world(order.home_world).name
	if landing_problem(ship.location) != "":
		return landing_problem(ship.location)
	if not order.cohorts_aboard(ship).is_empty():
		return "Unload its cohorts first."
	return ""


## Price and time of mending a ship's hull, as ship_cost().
func repair_cost(ship: Ship) -> Dictionary:
	var share := (1.0 - ship.condition) * REPAIR_SHARE
	var hull: Dictionary = Ship.HULLS[ship.hull]
	return {"credits": 0, "materiel": ceili(hull["materiel"] * share), "months": maxi(1, roundi(hull["months"] * share))}


## Why a ship can't be repaired, or "" if it can.
func repair_problem(ship: Ship) -> String:
	if not ship.is_damaged():
		return "It is not damaged."
	var problem := dock_problem(ship)
	return problem if problem != "" else _yard_problem(ship.hull, ship.fittings, repair_cost(ship))


## Takes a ship into the yard until its hull is mended.
func repair_ship(ship: Ship) -> bool:
	if repair_problem(ship) != "":
		return false
	var cost := repair_cost(ship)
	order.materiel -= cost["materiel"]
	ship.yard_months = cost["months"]
	ship.repairing = true
	order.ships.erase(ship)
	order.shipyard.append(ship)
	log_event("The %s enters the yard for repairs (%d months)." % [ship.name, ship.yard_months])
	changed.emit()
	return true


## Why a ship can't be given these fittings, or "" if it can.
func refit_problem(ship: Ship, fittings: Array[String]) -> String:
	var problem := dock_problem(ship)
	if problem != "":
		return problem
	if Ship.describe(fittings) == ship.fittings_text():
		return "Nothing to change."
	return _yard_problem(ship.hull, fittings, refit_cost(ship, fittings))


## Takes a ship out of the fleet and into the yard until its refit is done.
func refit_ship(ship: Ship, fittings: Array[String]) -> bool:
	if refit_problem(ship, fittings) != "":
		return false
	var cost := refit_cost(ship, fittings)
	order.credits -= cost["credits"]
	order.materiel -= cost["materiel"]
	ship.fittings = fittings.duplicate()
	ship.yard_months = cost["months"]
	ship.refitting = true
	order.ships.erase(ship)
	order.shipyard.append(ship)
	log_event("The %s enters the yard for a refit (%d months)." % [ship.name, ship.yard_months])
	changed.emit()
	return true


## Materiel won back by breaking a ship up.
func salvage_value(ship: Ship) -> int:
	return roundi(ship_cost(ship.fittings, ship.hull)["materiel"] * SALVAGE_SHARE)


## Takes a ship out of the fleet for good. Like refits, it is done at home.
func decommission_ship(ship: Ship) -> bool:
	if not order.ships.has(ship) or dock_problem(ship) != "":
		return false
	order.ships.erase(ship)
	order.materiel += salvage_value(ship)
	log_event("The %s is decommissioned. Its hull yields %d materiel." % [ship.name, salvage_value(ship)])
	changed.emit()
	return true


# --- Headquarters ------------------------------------------------------------

func _hq_money_problem(cost: Dictionary) -> String:
	if order.credits < cost["credits"]:
		return "Not enough credits."
	if order.materiel < cost["materiel"]:
		return "Not enough materiel."
	return ""


func _pay(cost: Dictionary) -> void:
	order.credits -= cost["credits"]
	order.materiel -= cost["materiel"]


## Why a slot of the headquarters can't be cleared, or "" if it can.
func hq_clear_problem(section: int, col: int, row: int) -> String:
	var problem := order.hq.clear_problem(section, col, row)
	return problem if problem != "" else _hq_money_problem(order.hq.clear_cost(col, row))


func hq_clear(section: int, col: int, row: int) -> bool:
	if hq_clear_problem(section, col, row) != "":
		return false
	var cost := order.hq.clear_cost(col, row)
	_pay(cost)
	order.hq.start_work(section, col, row, Hq.SOLID, cost["months"])
	changed.emit()
	return true


## Why a room can't be built in a slot, or "" if it can.
func hq_build_problem(section: int, col: int, row: int, room: String) -> String:
	var problem := order.hq.build_problem(section, col, row, room)
	return problem if problem != "" else _hq_money_problem(Hq.room_cost(room))


func hq_build(section: int, col: int, row: int, room: String) -> bool:
	if hq_build_problem(section, col, row, room) != "":
		return false
	var cost := Hq.room_cost(room)
	_pay(cost)
	order.hq.start_work(section, col, row, room, cost["months"])
	changed.emit()
	return true


func hq_upgrade_cost(section: int, col: int, row: int) -> Dictionary:
	var s := order.hq.slot(section, col, row)
	return Hq.room_cost(s["room"], s["level"] + 1)


func hq_upgrade_problem(section: int, col: int, row: int) -> String:
	var problem := order.hq.upgrade_problem(section, col, row)
	return problem if problem != "" else _hq_money_problem(hq_upgrade_cost(section, col, row))


## The room keeps working at its old level meanwhile.
func hq_upgrade(section: int, col: int, row: int) -> bool:
	if hq_upgrade_problem(section, col, row) != "":
		return false
	var cost := hq_upgrade_cost(section, col, row)
	_pay(cost)
	order.hq.start_work(section, col, row, order.hq.slot(section, col, row)["room"], cost["months"])
	changed.emit()
	return true


## Why a room can't be torn out, or "" if it can.
func hq_remove_problem(section: int, col: int, row: int) -> String:
	var s := order.hq.slot(section, col, row)
	if s.is_empty() or s["state"] != Hq.ROOM:
		return "There is no room here."
	if s["work"] != "":
		return "Work is under way."
	if s["room"] == Hq.HALL:
		return "The order needs its Great hall."
	var gone := order.hq.room_output(section, col, row, s["room"], s["level"])
	if s["room"] == Hq.QUARTERS and order.hq.output(Hq.QUARTERS) - gone < order.berths_needed():
		return "Cohorts are quartered here."
	if s["room"] == Hq.SHIPYARD and order.hq.output(Hq.SHIPYARD) - gone < order.shipyard.size():
		return "There is a ship in the yard."
	return ""


func hq_remove(section: int, col: int, row: int) -> bool:
	if hq_remove_problem(section, col, row) != "":
		return false
	order.hq.remove_room(section, col, row)
	changed.emit()
	return true


## Why another hull can't be docked, or "" if it can.
func hq_dock_problem(kind: String) -> String:
	if not order.hq.is_fleet:
		return "Only a fleet-based order can dock hulls."
	if order.hq.free_crews() == 0:
		return "Every work crew is busy."
	return _hq_money_problem(order.hq.hull_cost(kind))


func hq_dock(kind: String) -> bool:
	if hq_dock_problem(kind) != "":
		return false
	_pay(order.hq.hull_cost(kind))
	order.hq.dock_hull(kind, _spare_ship_name(Ship.CRUISER))
	changed.emit()
	return true


func free_training_places() -> int:
	return maxi(0, order.hq.output(Hq.TRAINING) - order.novices.size())


## Why nobody can be bonded right now, or "" if somebody can.
func bond_problem() -> String:
	if order.strain == CampaignSettings.Strain.BARREN:
		return "The Vael line is barren."
	if not order.hq.has_room(Hq.BONDING):
		return "It takes a bonding chamber at headquarters."
	if not order.hq.has_room(Hq.TRAINING):
		return "It takes a training ground at headquarters."
	if order.candidates.is_empty():
		return "Nobody is waiting to be bonded."
	if order.vael_cultures == 0:
		return "There are no Vael cultures in store."
	if order.hq.bonded >= order.hq.output(Hq.BONDING):
		return "The bonding chambers are done for this month."
	if free_training_places() == 0:
		return "The training grounds are full."
	return ""


## Most candidates that can be bonded right now.
func bonding_room() -> int:
	if bond_problem() != "":
		return 0
	return mini(mini(order.hq.output(Hq.BONDING) - order.hq.bonded, free_training_places()),
		mini(order.candidates.size(), order.vael_cultures))


## Why a new cohort can't be raised, or "" if it can.
func raise_problem() -> String:
	if order.berths_needed() + Cohort.REGULAR_CAPACITY > order.hq.output(Hq.QUARTERS):
		return "It needs %d free berths in quarters at headquarters." % Cohort.REGULAR_CAPACITY
	if order.credits < raise_cohort_cost():
		return "Not enough credits."
	return dock_space_problem() if order.base == CampaignSettings.Base.FLEET else ""


## Fit veterans on the ground at home, who could found the First Cohort.
func _veterans_at_home() -> Array[Warrior]:
	var out: Array[Warrior] = []
	for c in order.cohorts:
		if cohort_world(c) == order.home_world:
			out.append_array(c.warriors.filter(func(w): return w.is_veteran() and w.is_fit() and w.role != Warrior.Role.STRAINKEEPER))
	return out


## Why the First Cohort can't be founded, or "" if it can.
func first_cohort_problem() -> String:
	if order.cohort(1):
		return "The First Cohort stands."
	var have := _veterans_at_home().size()
	if have < FIRST_COHORT_VETERANS:
		return "It takes %d fit veterans at home. There are %d." % [FIRST_COHORT_VETERANS, have]
	if order.berths_needed() + Cohort.FIRST_CAPACITY > order.hq.output(Hq.QUARTERS):
		return "It needs %d free berths in quarters at headquarters." % Cohort.FIRST_CAPACITY
	return "Not enough credits." if order.credits < FIRST_COHORT_COST else ""


## Gathers the veterans at home into a First Cohort.
func found_first_cohort() -> bool:
	if first_cohort_problem() != "":
		return false
	order.credits -= FIRST_COHORT_COST
	var first := Cohort.create(1, order.home_world)
	for w in _veterans_at_home().slice(0, first.capacity):
		for c in order.cohorts:
			c.warriors.erase(w)
		first.warriors.append(w)
	order.cohorts.push_front(first)
	log_event("The First Cohort is founded. %d veterans take their places in it." % first.strength())
	changed.emit()
	return true


func raise_cohort_cost() -> int:
	return RAISE_COHORT_COST + (int(Ship.HULLS[Ship.FRIGATE]["credits"]) if order.base == CampaignSettings.Base.FLEET else 0)


## Bond up to `count` candidates with Vael cultures. Returns how many survived.
func bond_candidates(count: int) -> int:
	if order.strain == CampaignSettings.Strain.BARREN:
		log_event("Bonding is impossible: the Vael line is barren.")
		changed.emit()
		return 0
	var survived := 0
	var died := 0
	count = mini(count, bonding_room())
	order.hq.bonded += count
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


## Raise a new, empty cohort at home. Fleet-based orders start on its ship
## too; the cohort waits at home until the ship is built.
func raise_cohort() -> Cohort:
	if raise_problem() != "":
		return null
	order.credits -= RAISE_COHORT_COST
	# A dissolved cohort leaves its number free. The First is founded, not raised.
	var number := 2
	while order.cohort(number):
		number += 1
	var c := Cohort.create(number, order.home_world)
	order.cohorts.append(c)
	order.cohorts.sort_custom(func(a, b): return a.number < b.number)
	var text := "The %s is raised." % c.display_name()
	if order.base == CampaignSettings.Base.FLEET:
		order.credits -= int(Ship.HULLS[Ship.FRIGATE]["credits"])
		var ship := _lay_down([], Ship.FRIGATE)
		text += " Work begins on the %s to carry it (%d months)." % [ship.name, ship.yard_months]
	if order.cohorts.size() > SIZE_CAP_COHORTS:
		text += " The Assembly notes that the order now exceeds its Charter."
	log_event(text)
	changed.emit()
	return c


## Move fit veterans from a cohort into the First Cohort. Returns how many moved.
func promote_veterans(from: Cohort) -> int:
	var first := order.cohort(1)
	if first == null or from == first or from.is_aboard() or first.is_aboard() or from.location != first.location:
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


## Whether warriors can pass between two cohorts: at the same world, or
## aboard the same ship.
func are_together(a: Cohort, b: Cohort) -> bool:
	if a.is_aboard() and a.ship_id == b.ship_id:
		return true
	if a.is_aboard() != b.is_aboard() and landing_problem(cohort_world(a)) != "":
		return false
	return cohort_world(a) != "" and cohort_world(a) == cohort_world(b)


## Warriors a cohort could take in from another, by its size and its ship's.
func room_for_transfer(from: Cohort, to: Cohort) -> int:
	var room := to.free_places()
	if to.is_aboard() and to.ship_id != from.ship_id:
		var ship := order.ship(to.ship_id)
		room = mini(room, ship.capacity - order.space_used(ship))
	return maxi(0, room)


## Why these warriors can't move to another cohort, or "" if they can.
func transfer_problem(warriors: Array[Warrior], from: Cohort, to: Cohort) -> String:
	if from == to:
		return "They already serve in the %s." % to.display_name()
	if not are_together(from, to):
		return "The %s is not in the same place." % to.display_name()
	if warriors.is_empty():
		return "Nobody is chosen."
	if to.number == 1 and not warriors.all(func(w): return w.is_veteran()):
		return "Only veterans may join the First Cohort."
	var room := room_for_transfer(from, to)
	if warriors.size() > room:
		return "The %s has room for %d more." % [to.display_name(), room]
	return ""


func transfer_warriors(warriors: Array[Warrior], from: Cohort, to: Cohort) -> bool:
	if transfer_problem(warriors, from, to) != "":
		return false
	for w in warriors:
		from.warriors.erase(w)
		to.warriors.append(w)
	log_event("%d %s from the %s to the %s." % [warriors.size(), "warrior moves" if warriors.size() == 1 else "warriors move",
		from.display_name(), to.display_name()])
	changed.emit()
	return true


## How a cohort's warriors would be shared out if it were dissolved: cohort
## number -> how many. The emptiest regular cohorts with it fill up first.
func dissolution_plan(c: Cohort) -> Dictionary:
	var room := {}
	var berths := {}  # ship id -> places left aboard, for cohorts on other ships
	for other in order.cohorts:
		if other == c or other.number == 1 or not are_together(c, other):
			continue
		room[other.number] = other.free_places()
		if other.is_aboard() and other.ship_id != c.ship_id:
			var ship := order.ship(other.ship_id)
			berths[other.ship_id] = ship.capacity - order.space_used(ship)
	var plan := {}
	for i in c.strength():
		var best := 0
		for number in room:
			var full: bool = room[number] <= 0 or berths.get(order.cohort(number).ship_id, 1) <= 0
			if not full and (best == 0 or room[number] > room[best]):
				best = number
		if best == 0:
			break
		room[best] -= 1
		plan[best] = plan.get(best, 0) + 1
		var ship_id := order.cohort(best).ship_id
		if berths.has(ship_id):
			berths[ship_id] -= 1
	return plan


## Why a cohort can't be dissolved, or "" if it can.
func dissolve_problem(c: Cohort) -> String:
	if c.number == 1:
		return "The First Cohort can't be dissolved."
	if order.cohorts.size() == 1:
		return "It is the only cohort there is."
	var placed := 0
	var plan := dissolution_plan(c)
	for number in plan:
		placed += plan[number]
	if placed < c.strength():
		return "The regular cohorts with it have no room for %d of its warriors." % (c.strength() - placed)
	return ""


## Strikes a cohort from the rolls. Its warriors join the regular cohorts with
## it. Its weapons go to whichever takes the most; with nobody to take them,
## they are broken up for materiel.
func dissolve_cohort(c: Cohort) -> bool:
	if not order.cohorts.has(c) or dissolve_problem(c) != "":
		return false
	var plan := dissolution_plan(c)
	var heir: Cohort = null
	for number in plan:
		var to := order.cohort(number)
		for i in plan[number]:
			to.warriors.append(c.warriors.pop_back())
		if heir == null or plan[number] > plan[heir.number]:
			heir = to
	for id in c.equipment:
		if heir:
			heir.equipment[id] = int(heir.equipment.get(id, 0)) + c.equipment[id]
		else:
			order.materiel += roundi(c.equipment[id] * int(CombatData.load_default().weapon(id)["cost"]) * SALVAGE_SHARE)
	order.cohorts.erase(c)
	log_event("The %s is dissolved.%s" % [c.display_name(), " Its warriors join other cohorts." if heir else ""])
	changed.emit()
	return true


func set_trials(t: Order.Trials) -> void:
	order.trials = t
	changed.emit()


# --- Squad designs and cohort makeup -----------------------------------------

## A new design, copied from an existing one if given.
func add_design(from: SquadDesign = null) -> SquadDesign:
	var id := 1
	for d in order.designs:
		id = maxi(id, d.id + 1)
	var design := SquadDesign.create(id, "New squad", "line")
	if from:
		design.name = from.name + " (copy)"
		design.type = from.type
		design.weapon = from.weapon
		design.specialist = from.specialist
	order.designs.append(design)
	changed.emit()
	return design


## Changes a design everywhere it is used. A weapon the type can't carry is
## swapped for standard arms.
func edit_design(design: SquadDesign, type: String, weapon: String, specialist: String) -> void:
	design.type = type
	design.weapon = weapon if CombatData.load_default().weapons_for(type).has(weapon) else ""
	design.specialist = specialist
	changed.emit()


## Drops a design from the list and from every cohort's plan.
func remove_design(design: SquadDesign) -> void:
	order.designs.erase(design)
	for c in order.cohorts:
		c.makeup.erase(design.id)
	changed.emit()


## Plans `count` squads of a design in a cohort, as far as there is room.
func plan_squads(c: Cohort, design: SquadDesign, count: int) -> void:
	var others: int = c.planned_squads() - c.makeup.get(design.id, 0)
	count = clampi(count, 0, CohortPlan.max_squads(c) - others)
	if count == 0:
		c.makeup.erase(design.id)
	else:
		c.makeup[design.id] = count
	changed.emit()


func clear_plan(c: Cohort) -> void:
	c.makeup.clear()
	changed.emit()


## Gives every other regular cohort the same plan. The First Cohort is twice
## the size, so it keeps its own.
func copy_plan(from: Cohort) -> int:
	var n := 0
	for c in order.cohorts:
		if c != from and c.capacity == from.capacity:
			c.makeup = from.makeup.duplicate()
			n += 1
	changed.emit()
	return n


## Materiel it takes to arm every squad a cohort has planned.
func equip_cost(c: Cohort) -> int:
	var cost := 0
	var missing := CohortPlan.missing_weapons(c, order.designs)
	for id in missing:
		cost += missing[id] * int(CombatData.load_default().weapon(id)["cost"])
	return cost


## Buys the weapons a cohort's plan lacks. They stay with the cohort for good.
func equip_cohort(c: Cohort) -> bool:
	var cost := equip_cost(c)
	if cost == 0 or cost > order.materiel:
		return false
	order.materiel -= cost
	var missing := CohortPlan.missing_weapons(c, order.designs)
	for id in missing:
		c.equipment[id] = int(c.equipment.get(id, 0)) + missing[id]
	changed.emit()
	return true


# --- Sieges ------------------------------------------------------------------

## Cohorts that can fight at a world: on the ground there or, unless the enemy
## holds it, in orbit over it.
func cohorts_for_siege(world_id: String) -> Array[Cohort]:
	var out: Array[Cohort] = []
	for c in order.cohorts:
		if cohort_world(c) == world_id and c.fit_strength() > 0 and not (c.is_aboard() and landing_problem(world_id) != ""):
			out.append(c)
	return out


## Why no battle can be fought at a world, or "" if one can.
func siege_problem(world_id: String) -> String:
	var world := sector.get_world(world_id)
	if not world.is_besieged():
		return "%s is not under siege." % world.name
	if cohorts_for_siege(world_id).is_empty():
		return "No fit warriors at %s." % world.name if not world.is_contested() else "Clear the orbit of %s before landing." % world.name
	if world.last_battle_month == month_index:
		return "The order has already fought here this month."
	return ""


## The next besieged world waiting for the player's decision, or "".
func next_pending_siege() -> String:
	while not pending_sieges.is_empty():
		if siege_problem(pending_sieges[0]) == "":
			return pending_sieges[0]
		pending_sieges.pop_front()
	return ""


func dismiss_siege(world_id: String) -> void:
	pending_sieges.erase(world_id)


## Sets up the battle for a besieged world. The same month always gives the
## same battlefield, so closing the dialogue and coming back changes nothing.
func prepare_siege(world_id: String) -> Siege:
	if siege_problem(world_id) != "":
		return null
	var battle_seed := hash("%s/%d/%d" % [world_id, month_index, rng.seed])
	# No help from above while the enemy holds the orbit.
	var overhead: Array[Ship] = []
	if landing_problem(world_id) == "":
		overhead = ships_at(world_id)
	return Siege.create(sector.get_world(world_id), cohorts_for_siege(world_id), order.designs, battle_seed, overhead)


## A trial of the siege for a Forecast. Its luck differs from the real one's.
func try_siege(trial: int, world_id: String) -> AutoBattle:
	var siege := prepare_siege(world_id)
	siege.battle.rng.seed = hash([month_index, world_id, trial, "trial"])
	return AutoBattle.for_siege(siege)


## Carries a finished (or abandoned) battle back into the campaign. Returns
## {"victory", "dead", "wounded", "recovered"}.
func resolve_siege(siege: Siege) -> Dictionary:
	var world := siege.world
	var victory := siege.battle.winner() == Battle.TEAM_PLAYER
	var result := {"victory": victory, "dead": 0, "wounded": 0, "recovered": 0}
	# Strainkeepers can only save the Vael of the dead if the field is held.
	var keepers := false
	for u in siege.deployed():
		keepers = keepers or u.has_trait("heal")
	var fought: Array[String] = []
	for u in siege.squads:
		if not siege.is_deployed(u) and not siege.battle.fallen.has(u):
			continue  # held in reserve
		var cohort: Cohort = siege.cohort_of[u.id]
		if not fought.has(cohort.display_name()):
			fought.append(cohort.display_name())
		_squad_aftermath(siege.members[u.id].duplicate(), u, cohort, victory, keepers, result)

	for u in siege.craft:
		if siege.battle.fallen.has(u):
			siege.craft[u].fittings.erase(Ship.STORMCRAFT_BAY)
			log_event("The %s has lost a Stormcraft over %s." % [siege.craft[u].name, world.name])

	world.last_battle_month = month_index
	order.cast.fought_at(self, world)
	world.levy_strength = siege.levy_share_left()
	dismiss_siege(world.id)
	var who := ", ".join(fought)
	var toll := "%d fall and %d are wounded." % [result["dead"], result["wounded"]]
	if result["recovered"] > 0:
		toll += " Strainkeepers recover %d Vael cultures." % result["recovered"]
	if victory:
		log_event("The siege of %s is lifted by the %s. %s" % [world.name, who, toll])
		_reward_broken_threat(world)
	else:
		world.threat = maxf(THREAT_AFTER_DEFEAT_MIN, world.threat * siege.enemy_share_left())
		world.loyalty = maxf(0.0, world.loyalty - LOYALTY_LOST_ON_DEFEAT)
		log_event("The %s is driven back at %s. %s" % [who, world.name, toll])
	changed.emit()
	return result


## Turns a squad's missing figures into dead and wounded warriors, and shares
## its kills among those who stood in it.
func _squad_aftermath(warriors: Array, u: BattleUnit, cohort: Cohort, victory: bool, keepers: bool, result: Dictionary) -> void:
	for i in u.kills:
		warriors[rng.randi_range(0, warriors.size() - 1)].kills += 1
	var fallen: Array = []
	for i in warriors.size() - u.models():
		fallen.append(warriors.pop_at(rng.randi_range(0, warriors.size() - 1)))
	_settle_fallen(fallen, cohort, victory, keepers, result)


## Decides who of the fallen is dead and who only wounded.
func _settle_fallen(fallen: Array, cohort: Cohort, victory: bool, keepers: bool, result: Dictionary) -> void:
	var death_share := BATTLE_DEATH_SHARE if victory else BATTLE_DEATH_SHARE_LOST
	for w: Warrior in fallen:
		if rng.randf() >= death_share:
			w.wounded_months = rng.randi_range(2, 8)
			result["wounded"] += 1
			continue
		cohort.warriors.erase(w)
		result["dead"] += 1
		if victory and keepers and rng.randf() < VAEL_RECOVERY_CHANCE:
			order.vael_cultures += 1
			result["recovered"] += 1


# --- Battles in orbit --------------------------------------------------------

## Why the order can't fight for a world's orbit, or "" if it can.
func orbit_problem(world_id: String) -> String:
	var world := sector.get_world(world_id)
	if not world.is_contested():
		return "No enemy fleet over %s." % world.name
	if ships_at(world_id).is_empty():
		return "No ships of the order at %s." % world.name
	if world.last_orbit_month == month_index:
		return "The order has already fought in orbit here this month."
	return ""


## The next enemy fleet waiting for the player's decision: its world, or "".
func next_pending_orbit() -> String:
	while not pending_orbits.is_empty():
		if orbit_problem(pending_orbits[0]) == "":
			return pending_orbits[0]
		pending_orbits.pop_front()
	return ""


func dismiss_orbit(world_id: String) -> void:
	pending_orbits.erase(world_id)


## Sets up the battle for a world's orbit, the same all month.
func prepare_orbit(world_id: String) -> OrbitBattle:
	return _orbit_battle(world_id, 0) if orbit_problem(world_id) == "" else null


## A trial of it for a Forecast: the same map, with other luck.
func try_orbit(trial: int, world_id: String) -> AutoBattle:
	return AutoBattle.for_orbit(_orbit_battle(world_id, trial + 1))


func _orbit_battle(world_id: String, luck: int) -> OrbitBattle:
	return orbit_battle_of(world_id, ships_at(world_id), navy_beside(world_id), luck)


func orbit_battle_of(world_id: String, ships: Array[Ship], squadrons: Array[Squadron], luck := 0) -> OrbitBattle:
	var map_seed := hash([world_id, month_index, rng.seed])
	return OrbitBattle.create(sector.get_world(world_id), ships, order, map_seed, hash([map_seed, luck]), squadrons)


## Navy squadrons that would fight beside the order over a world.
func navy_beside(world_id: String) -> Array[Squadron]:
	var none: Array[Squadron] = []
	if order.opinions[Factions.NAVY] < Navy.BESIDE_AT:
		return none
	return navy.holding(world_id)


## Calls the Navy to a threatened world. Returns the squadrons that come.
func call_navy(world_id: String) -> Array[Squadron]:
	var coming := navy.answer_call(self, world_id)
	if not coming.is_empty():
		changed.emit()
	return coming


func navy_news(text: String) -> void:
	log_event(text)
	news.append(text)


## Carries a battle that the Navy fought alone back into the campaign.
func settle_navy_battle(orbit: OrbitBattle) -> void:
	var world := orbit.world
	var had := world.fleet.size()
	_settle_enemy_fleet(orbit)
	var victory := not world.is_contested()
	var gone := navy.take_losses(self, orbit, victory)
	var who := " and the ".join(orbit.squadrons.map(func(s): return s.name))
	var toll := " It loses the %s." % " and the ".join(gone) if not gone.is_empty() else ""
	if victory:
		navy_news("The %s clears the orbit of %s.%s" % [who, world.name, toll])
		if not cohorts_for_siege(world.id).is_empty():
			_ask_about_siege(world.id)
	else:
		navy_news("The %s is beaten over %s, and leaves %d of %d enemy ships.%s" % [who, world.name, world.fleet.size(), had, toll])


## What is left of the enemy after a battle in orbit.
func _settle_enemy_fleet(orbit: OrbitBattle) -> void:
	orbit.world.fleet.clear()
	if orbit.is_won():
		return
	for s in orbit.battle.team_ships(Battle.TEAM_ENEMY):
		if orbit.foes.has(s):  # those hatched in the battle don't last
			orbit.foes[s]["hull"] = s.hull
			orbit.world.fleet.append(orbit.foes[s])


## Carries a battle in orbit back into the campaign. If the enemy still holds
## the orbit, the order's ships fall back. Returns {"victory", "dead" and
## "wounded" among the boarders, "recovered", "lost": names of lost ships,
## "perished" and "landed": those aboard them who died or came down on the
## world, "prizes": captured ships, handed to the Navy, "bounty" it pays for
## them in credits, "refuge": where the ships fall back,
## "navy_lost": names of ships the Navy lost beside them}.
func resolve_orbit(orbit: OrbitBattle) -> Dictionary:
	var world := orbit.world
	var b := orbit.battle
	var r := {"victory": orbit.is_won(), "dead": 0, "wounded": 0, "recovered": 0, "lost": [], "perished": 0,
		"landed": 0, "prizes": 0, "bounty": 0, "refuge": "", "navy_lost": []}
	world.last_orbit_month = month_index
	dismiss_orbit(world.id)
	order.cast.fought_at(self, world)

	# Whoever stands on a ship that is still there is safe.
	var safe := {}
	for s in b.team_ships(Battle.TEAM_PLAYER) + b.escaped:
		for q in s.roster:
			for w in q.warriors:
				safe[w] = true
	for q in orbit.squads:
		for i in q.kills:
			q.everyone()[rng.randi_range(0, q.everyone().size() - 1)].kills += 1
		_settle_fallen(q.fallen, q.cohort, r["victory"], q.cohort.count_role(Warrior.Role.STRAINKEEPER) > 0, r)

	for s in orbit.prizes():
		r["prizes"] += 1
		r["bounty"] += b.data.bounty(s.type_id)
	order.credits += r["bounty"]

	for s: SpaceShip in orbit.ours:
		var ship: Ship = orbit.ours[s]
		if b.lost.has(s):
			r["lost"].append(ship.name)
			_abandon_ship(ship, world, safe, r)
			continue
		ship.condition = float(s.hull) / s.max_hull()
		ship.fittings = s.fittings.duplicate()

	_settle_enemy_fleet(orbit)
	r["victory"] = not world.is_contested()
	r["navy_lost"] = navy.take_losses(self, orbit, r["victory"])
	var who := "The order"
	if not orbit.squadrons.is_empty():
		who += " and the " + " and the ".join(orbit.squadrons.map(func(s): return s.name))
		order.change_opinion(Factions.NAVY, NAVY_LIKES_COMPANY, "You fought beside them")

	log_event("%s %s %s.%s" % [who, ("clears the orbit of" if r["victory"] else "is driven from the orbit of") if orbit.squadrons.is_empty() \
		else ("clear the orbit of" if r["victory"] else "are driven from the orbit of"), world.name, _orbit_toll(r)])
	if r["victory"]:
		if not cohorts_for_siege(world.id).is_empty():
			_ask_about_siege(world.id)
	else:
		for ship in ships_at(world.id):
			r["refuge"] = _fall_back(ship)
	changed.emit()
	return r


func _orbit_toll(r: Dictionary) -> String:
	var text := ""
	for ship_name in r["lost"]:
		text += " The %s is lost." % ship_name
	for ship_name in r["navy_lost"]:
		text += " The Navy loses the %s." % ship_name
	if r["perished"] + r["landed"] > 0:
		text += " %d warriors die aboard, and %d come down on the world below." % [r["perished"], r["landed"]]
	if r["dead"] + r["wounded"] > 0:
		text += " Of the boarders, %d fall and %d are wounded." % [r["dead"], r["wounded"]]
	if r["prizes"] > 0:
		text += " The Navy pays %d credits for %s." % [r["bounty"], "a captured ship" if r["prizes"] == 1 else "%d captured ships" % r["prizes"]]
	return text


## Strikes a lost ship from the fleet. Some of those aboard reach the ground.
func _abandon_ship(ship: Ship, world: World, safe: Dictionary, r: Dictionary) -> void:
	for c in order.cohorts_aboard(ship):
		c.ship_id = 0
		c.location = world.id
		for w in c.warriors.duplicate():
			if safe.has(w):
				continue
			if rng.randf() < ESCAPE_CHANCE:
				r["landed"] += 1
			else:
				r["perished"] += 1
				c.warriors.erase(w)
	order.ships.erase(ship)


## Sends a beaten ship back to the world it came from or, if it can't go there,
## to the nearest one it can. Returns that world's name.
func _fall_back(ship: Ship) -> String:
	var options := sector.neighbours(ship.location)
	var best := ""
	var best_rank := INF
	for id in options:
		var rank := float(sector.lane_months(sector.lane_between(ship.location, id), ship.speed()))
		if id == ship.came_from:
			rank -= 100.0
		if sector.get_world(id).is_contested():
			rank += 1000.0
		if rank < best_rank:
			best_rank = rank
			best = id
	_set_course(ship, plan_journey(ship, best))
	var refuge := sector.get_world(best).name
	log_event("The %s falls back to %s (%d months)." % [ship.name, refuge, ship.months_to_arrive])
	return refuge


## Brings the ships that a threat has over a world up to its size. Ships that
## were destroyed don't come back, but growth brings new ones.
func _gather_fleet(world: World) -> void:
	if not world.is_besieged():
		return
	var data := SpaceData.load_default()
	var level := data.threat_level(world.threat)
	if level <= world.fleet_level:
		return
	var fleets: Array = data.threat_fleets[world.threat_kind]
	var before: Array = fleets[world.fleet_level - 1] if world.fleet_level > 0 else []
	var wanted: Array = fleets[level - 1]
	# Their own dice, so that names never change what else happens.
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([rng.seed, world.id, month_index, level])
	var arrived := false
	for type in data.ships:
		for i in wanted.count(type) - before.count(type):
			var taken := world.fleet.map(func(e): return e["name"])
			world.fleet.append({"type": type, "name": ShipNames.pick(type, taken, dice), "hull": int(data.ships[type]["hull"])})
			arrived = true
		# A bigger fleet can have fewer of the smallest.
		while before.has(type) and world.fleet.filter(func(e): return e["type"] == type).size() > wanted.count(type):
			for i in world.fleet.size():
				if world.fleet[i]["type"] == type:
					world.fleet.remove_at(i)
					break
	if arrived and world.fleet_level > 0:
		log_event("More %s ships gather over %s." % [_threat_adjective(world.threat_kind), world.name])
	world.fleet_level = level
	if arrived and not ships_at(world.id).is_empty():
		_ask_about_orbit(world.id)


func _threat_adjective(kind: String) -> String:
	return "raider" if kind == World.THREAT_RAIDERS else World.THREAT_NAMES[kind]


## A month of the Levy's guns firing at the fleet above.
func _fire_batteries(world: World) -> void:
	if not world.is_contested():
		return
	for i in world.batteries():
		if world.fleet.is_empty():
			return
		var target: Dictionary = world.fleet[rng.randi_range(0, world.fleet.size() - 1)]
		target["hull"] -= rng.randi_range(BATTERY_DAMAGE_PER_MONTH[0], BATTERY_DAMAGE_PER_MONTH[1])
		if target["hull"] <= 0:
			world.fleet.erase(target)
			if world.fleet.is_empty():
				log_event("The guns of the Levy have cleared the orbit of %s." % world.name)


## Whether the garrison is strong enough to deal with what is left on the ground.
func levy_mops_up(world: World) -> bool:
	return world.is_besieged() and not world.is_contested() and world.threat < LEVY_MOPS_UP_BELOW \
		and world.levy_strength >= LEVY_MOPS_UP_AT and not world.levy_garrison().is_empty()


## Whether ships of the order or the Navy in a clear orbit keep a threat from growing.
func is_blockaded(world: World) -> bool:
	return world.is_besieged() and not world.is_contested() and CAN_BLOCKADE.has(world.threat_kind) \
		and not (ships_at(world.id).is_empty() and navy.holding(world.id).is_empty())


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
			"effect": "Refusing a call to war will cost standing. Not possible yet.",
		},
		{
			"name": "No private pacts with aliens",
			"status": "kept" if not order.cast.has_truce() else ("broken" if order.cast.truce_known else "strained"),
			"note": "" if not order.cast.has_truce() else ("Your truce with the Vashari is out" if order.cast.truce_known else "Nobody knows of your truce with the Vashari"),
			"effect": "A truce with the Vashari can come out in any month it lasts. That costs 10 standing, and the goodwill of the Assembly, the Navy and both guilds.",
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
	news.clear()
	navy.fight(self)
	_advance_travel()
	_advance_shipyard()
	for text in order.hq.advance():
		log_event(text)
	_age_and_heal()
	_grow_vael()
	_economy()
	_recruit_candidates()
	_advance_novitiate()
	_retrain_cohorts()
	_update_threats()
	navy.advance(self)
	_apply_charter()
	month_index += 1
	order.cast.advance(self)
	changed.emit()


func _advance_travel() -> void:
	for ship in order.ships:
		if not ship.is_travelling():
			continue
		ship.months_to_arrive -= 1
		if ship.months_to_arrive <= 0:
			_arrive(ship, ship.destination)
			log_event("The %s arrives over %s." % [ship.name, sector.get_world(ship.location).name])


func _advance_shipyard() -> void:
	for ship in order.shipyard.duplicate():
		ship.yard_months -= 1
		if ship.yard_months > 0:
			continue
		ship.yard_months = 0
		order.shipyard.erase(ship)
		order.ships.append(ship)
		log_event("The %s %s at %s." % [ship.name, "returns to service" if ship.refitting or ship.repairing else "joins the fleet",
			sector.get_world(ship.location).name])
		if ship.repairing:
			ship.condition = 1.0
		ship.refitting = false
		ship.repairing = false


func _age_and_heal() -> void:
	for w in order.all_warriors():
		w.age_months += 1
		w.months_service += 1
		if w.wounded_months > 0:
			w.wounded_months -= 1
	_nurse_wounded()
	for n in order.novices:
		n["warrior"].age_months += 1
	for w in order.candidates:
		w.age_months += 1


## Those with a bed in an infirmary recover a month ahead of the rest.
func _nurse_wounded() -> void:
	var beds := order.hq.output(Hq.INFIRMARY)
	for c in order.cohorts:
		if cohort_world(c) != order.home_world:
			continue
		for w in c.warriors:
			if beds > 0 and w.wounded_months > 0:
				w.wounded_months -= 1
				beds -= 1


func _grow_vael() -> void:
	order.vael_progress += vael_per_year() / 12.0
	while order.vael_progress >= 1.0:
		order.vael_progress -= 1.0
		order.vael_cultures += 1


func monthly_tithe() -> int:
	var full := TITHE_BASE + TITHE_PER_WARRIOR * mini(order.total_warriors(), TITHE_WARRIORS_CAP)
	return roundi(full * order.charter_standing / 100.0)


## Credits a month, all in all.
func monthly_income() -> int:
	return monthly_tithe() + order.hq.output(Hq.COUNTING) - monthly_upkeep() - order.hq.upkeep()


func monthly_upkeep() -> int:
	return roundi(order.total_warriors() * UPKEEP_PER_WARRIOR + order.novices.size() * UPKEEP_PER_NOVICE)


func monthly_materiel() -> int:
	var home_bonus := HOME_WORLD_MATERIEL if _has_home_world() else 0
	return MATERIEL_BASE + order.hq.output(Hq.FORGE) + home_bonus - ceili(order.total_warriors() / 60.0)


## A planet-based order whose home has not fallen to the Bloom.
func _has_home_world() -> bool:
	return order.base == CampaignSettings.Base.HOMEWORLD and not sector.get_world(order.home_world).in_bloom


## Vael cultures the Strainkeepers grow per year at the current strength.
func vael_per_year() -> float:
	return (order.count_role(Warrior.Role.STRAINKEEPER) * VAEL_PER_KEEPER_PER_YEAR + order.hq.output(Hq.VAULT)) * STRAIN_YIELD[order.strain]


func _economy() -> void:
	order.credits += monthly_income()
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
		if world.id == order.home_world and _has_home_world():
			per_year *= HOME_WORLD_RECRUIT_MULT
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
		if c.number == 1 or cohort_in_transit(c) or c.free_places() <= 0:
			continue
		if best == null or c.free_places() > best.free_places():
			best = c
	return best


func _role_needed(c: Cohort) -> Warrior.Role:
	if c.count_role(Warrior.Role.STRAINKEEPER) == 0:
		return Warrior.Role.STRAINKEEPER
	if c.count_role(Warrior.Role.ARTIFICER) == 0:
		return Warrior.Role.ARTIFICER
	var missing := CohortPlan.shortfall(c, order.designs)
	missing.erase(Warrior.Role.STRAINKEEPER)
	if not missing.is_empty():
		return missing.keys()[0]
	return _random_line_role()


## Cohorts drill warriors in the roles their plan lacks, a few each month.
func _retrain_cohorts() -> void:
	for c in order.cohorts:
		if CohortPlan.retrain(c, order.designs, RETRAIN_PER_MONTH) == 0:
			continue
		var missing := CohortPlan.shortfall(c, order.designs)
		missing.erase(Warrior.Role.STRAINKEEPER)
		if missing.is_empty():
			log_event("The %s completes its retraining." % c.display_name())


func _update_threats() -> void:
	for world in sector.all_worlds():
		if not world.has_threat():
			world.levy_strength = minf(1.0, world.levy_strength + LEVY_RECOVERY_PER_MONTH)
		if world.in_bloom:
			if rng.randf() < BLOOM_SPREAD_CHANCE:
				_spread_bloom_from(world)
			continue
		if not world.has_threat():
			continue
		_fire_batteries(world)
		var mopping_up := levy_mops_up(world)
		var growth: float = 0.0 if mopping_up or is_blockaded(world) else THREAT_GROWTH[world.threat_kind] * DANGER_GROWTH[danger]
		var suppression := LEVY_SUPPRESSION if mopping_up else 0.0
		if not mopping_up:
			world.levy_strength = maxf(0.0, world.levy_strength - LEVY_WEAR_AT_FULL_THREAT * world.threat / 100.0)
		var defenders: Array[Cohort] = []
		for c in cohorts_on_ground(world.id):
			if c.fit_strength() > 0:
				suppression += c.fit_strength() * SUPPRESSION_PER_WARRIOR
				defenders.append(c)
		world.threat += growth - suppression
		for c in defenders:
			_skirmish_losses(c, world)
		if world.threat <= 0.0 and defenders.is_empty():
			log_event("The Levy garrison breaks the %s threat at %s." % [_threat_adjective(world.threat_kind), world.name])
			world.clear_threat()
			world.loyalty = minf(100.0, world.loyalty + 5.0)
		elif world.threat <= 0.0:
			var who := defenders[0].display_name()
			log_event("The %s threat at %s is broken by the %s." % [World.THREAT_NAMES[world.threat_kind], world.name, who])
			_reward_broken_threat(world)
		elif world.threat >= 100.0:
			if world.threat_kind == World.THREAT_BLOOM:
				world.in_bloom = true
				world.fleet.clear()
				world.recruiting = false
				world.loyalty = 0.0
				world.threat = 100.0
				order.charter_standing -= 5.0
				order.change_opinion(Factions.LEVY, -5.0, "Worlds lost to the Bloom")
				order.change_opinion(Factions.SISTERS, -3.0, "Worlds lost to the Bloom")
				order.change_opinion(Factions.NAVY, -2.0, "Worlds lost to the Bloom")
				log_event("%s is in bloom. The world is lost to the fungus." % world.name)
			else:
				world.threat = 100.0
				world.loyalty = maxf(0.0, world.loyalty - 2.0)
				order.charter_standing -= 0.5
		elif world.threat > 50.0:
			world.loyalty = maxf(0.0, world.loyalty - 1.0)
			order.charter_standing -= 0.2
		_gather_fleet(world)
	if rng.randf() < NEW_THREAT_CHANCE * DANGER_CHANCE[danger]:
		_spawn_threat()


func _reward_broken_threat(world: World) -> void:
	_opinions_after_victory(world.threat_kind)
	order.cast.threat_broken(self, world, world.threat_kind)
	world.clear_threat()
	world.loyalty = minf(100.0, world.loyalty + 5.0)
	order.renown += 3


func _opinions_after_victory(kind: String) -> void:
	match kind:
		World.THREAT_RAIDERS:
			order.change_opinion(Factions.LEVY, 3.0, "Raiders you drove off")
			order.change_opinion(Factions.NAVY, 3.0, "Raiders you drove off")
		World.THREAT_VASHARI:
			order.change_opinion(Factions.LEVY, 2.0, "Vashari you drove off")
			order.change_opinion(Factions.NAVY, 1.0, "Vashari you drove off")
			order.change_opinion(Factions.VASHARI, -4.0, "You fought their warriors")
		World.THREAT_BLOOM:
			order.change_opinion(Factions.LEVY, 4.0, "Bloom you burned out")
			order.change_opinion(Factions.SISTERS, 2.0, "Bloom you burned out")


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
	# Whoever threatened it before is gone.
	target.fleet.clear()
	target.fleet_level = 0
	_gather_fleet(target)


func _spawn_threat() -> void:
	var calm: Array[World] = []
	for w in sector.all_worlds():
		if not w.has_threat() and not w.in_bloom:
			calm.append(w)
	if calm.is_empty():
		return
	var target: World = calm[rng.randi_range(0, calm.size() - 1)]
	var threat := World.THREAT_RAIDERS
	var roll := rng.randf()
	for kind: String in NEW_THREATS:
		if roll < NEW_THREATS[kind]:
			threat = kind
			break
		roll -= NEW_THREATS[kind]
	if threat == World.THREAT_VASHARI and order.cast.has_truce():
		return
	target.threat_kind = threat
	target.threat = 15.0
	log_event("%s sighted near %s." % [World.THREAT_NAMES[target.threat_kind], target.name])
	_gather_fleet(target)


func _apply_charter() -> void:
	var extra := order.cohorts.size() - SIZE_CAP_COHORTS
	if extra > 0:
		order.charter_standing -= 1.0 * extra
		order.change_opinion(Factions.SISTERS, -1.0 * extra, "Your order exceeds its Charter")
	var capitals := order.ships.filter(func(s): return s.hull == Ship.CAPITAL).size()
	if capitals > NAVY_TOLERATES_CAPITALS:
		order.change_opinion(Factions.NAVY, -NAVY_UNEASE_PER_CAPITAL * (capitals - NAVY_TOLERATES_CAPITALS), "Your great fleet")
	if order.total_warriors() < HARMLESS_BELOW:
		if order.charter_standing < 80.0:
			order.charter_standing += 0.2
		order.change_opinion(Factions.SISTERS, 0.1, "Your order looks harmless")
	order.charter_standing = clampf(order.charter_standing, 0.0, 100.0)
	if order.charter_standing <= 0.0 and not order.oathbreaker:
		order.oathbreaker = true
		log_event("The Assembly revokes the order's Charter. You are Oathbreakers now.")
