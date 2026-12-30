extends SceneTree
## Headless tests for the campaign rules.
## Run: godot --headless --path . -s tests/run_tests.gd

var _failures := 0
var _checks := 0


func _init() -> void:
	for method in get_method_list():
		var n: String = method["name"]
		if n.begins_with("test_"):
			call(n)
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func make_state(preset: String, rng_seed := 42) -> GameState:
	var s := CampaignSettings.new()
	s.apply_preset(preset)
	s.rng_seed = rng_seed
	return GameState.new_campaign(s)


func test_presets_set_starting_strength() -> void:
	var full := make_state("Full Charter (easy)")
	var remnant := make_state("Remnant (hard)")
	check(full.order.cohorts.size() == 10, "an order starts with 10 cohorts")
	check(full.order.cohort(1).capacity == 120, "the First Cohort is double strength")
	check(full.order.total_warriors() > 550, "a full order has more than 550 warriors")
	check(remnant.order.total_warriors() < 120, "a remnant has fewer than 120 warriors")
	check(remnant.order.cohort(5).strength() == 0, "a remnant's later cohorts are empty")


func test_first_cohort_is_veterans() -> void:
	var gs := make_state("Full Charter (easy)")
	for w in gs.order.cohort(1).warriors:
		if not w.is_veteran():
			check(false, "every First Cohort warrior is a veteran")
			return
	check(true, "every First Cohort warrior is a veteran")


func test_custom_settings_report_custom() -> void:
	var s := CampaignSettings.new()
	s.apply_preset("Full Charter (easy)")
	check(s.preset_name() == "Full Charter (easy)", "a preset is recognised")
	s.strain = CampaignSettings.Strain.WEAK
	check(s.preset_name() == "Custom", "changing one setting makes it custom")


func test_end_turn_advances_the_date() -> void:
	var gs := make_state("Rebuilding (normal)")
	check(gs.date_string() == "Year 312, month 1", "the campaign starts in year 312")
	for i in 12:
		gs.end_turn()
	check(gs.date_string() == "Year 313, month 1", "twelve turns make a year")


func test_barren_strain_blocks_bonding() -> void:
	var gs := make_state("Final Generation (challenge)")
	gs.order.vael_cultures = 5
	gs.order.candidates.append(gs.make_warrior(Warrior.Role.LINE, "halveth", 200))
	check(gs.bond_candidates(1) == 0, "nobody can be bonded with a barren strain")
	for i in 24:
		gs.end_turn()
	check(gs.order.vael_progress == 0.0, "barren keepers grow no cultures")


func test_bonding_and_novitiate_add_warriors() -> void:
	var gs := make_state("Rebuilding (normal)")
	gs.order.vael_cultures = 30
	for i in 20:
		gs.order.candidates.append(gs.make_warrior(Warrior.Role.LINE, "halveth", 200))
	var before := gs.order.total_warriors()
	var survived := gs.bond_candidates(20)
	check(survived > 10, "most candidates survive a healthy bonding (got %d)" % survived)
	check(gs.order.novices.size() == survived, "survivors enter the novitiate")
	for i in 49:
		gs.end_turn()
	check(gs.order.total_warriors() >= before + survived - 10, "novices join cohorts within 48 months")
	check(gs.order.cohort(1).strength() <= 120, "novices never overfill the First Cohort")


func test_travel_by_gate_and_drive() -> void:
	var gs := make_state("Rebuilding (normal)")
	check(gs.sector.travel_months("halveth", "kessaly") == 1, "a gate lane takes one month")
	check(gs.sector.travel_months("halveth", "ostra") > 1, "far worlds take longer")
	var c := gs.order.cohort(2)
	var ship: Ship = gs.order.ships[0]
	check(gs.load_cohort(c, ship), "a cohort boards a ship in orbit over its world")
	var months := gs.move_ship(ship, "kessaly")
	check(months == 1 and gs.cohort_in_transit(c), "the ship carries the cohort along a lane")
	gs.end_turn()
	check(gs.cohort_world(c) == "kessaly" and c.is_aboard(), "the ship arrives on time, cohort still aboard")
	check(gs.unload_cohort(c) and c.location == "kessaly", "the cohort lands where the ship is")


func test_ships_can_change_course() -> void:
	var gs := make_state("Full Charter (easy)")
	var ship: Ship = gs.order.ships[0]
	check(gs.move_ship(ship, "ostra") == 3, "Ostra is three gates away")
	check(gs.move_ship(ship, "ostra") == -1, "it is already going there")
	check(gs.move_ship(ship, "halveth") == 0 and not ship.is_travelling(), "an order can be taken back before the ship leaves")
	check(gs.pending_sieges.is_empty(), "which is no arrival")
	gs.move_ship(ship, "ostra")
	gs.end_turn()
	check(gs.move_ship(ship, "vey") == 1, "passing Sorrowgate, it can turn off to Vey")
	check(ship.route == (["sorrowgate", "vey"] as Array[String]), "starting from where it is")
	gs.end_turn()
	check(ship.location == "vey" and not ship.is_travelling(), "and arrives there")

	# Halfway along a drive lane.
	ship = gs.order.ships[1]
	gs.move_ship(ship, "orrin")
	gs.end_turn()
	check(gs.move_ship(ship, "kessaly") == 2, "between two worlds, it turns back if that is quicker")
	check(gs.move_ship(ship, "orrin") == 1, "turning round twice costs nothing")
	gs.move_ship(ship, "kessaly")
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.order.ships[1].route == ship.route and copy.order.ships[1].months_to_arrive == 2, "a save keeps the course")
	gs.end_turn()
	gs.end_turn()
	check(ship.location == "kessaly" and not ship.is_travelling(), "the turned ship arrives on time")


func test_old_saves_find_a_route() -> void:
	var gs := make_state("Full Charter (easy)")
	gs.move_ship(gs.order.ships[0], "ostra")
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	d["order"]["ships"][0].erase("route")
	d["order"]["ships"][0]["travel_total"] = 7
	d["order"]["ships"][0]["months_to_arrive"] = 6
	var ship: Ship = GameState.from_dict(d).order.ships[0]
	check(ship.route.size() == 4 and ship.months_to_arrive == 3, "a journey from an older map continues on this one")


func test_stopping_at_a_siege_asks() -> void:
	var gs := make_state("Full Charter (easy)")
	var ship: Ship = gs.order.ships[0]
	gs.load_cohort(gs.order.cohort(2), ship)
	gs.move_ship(ship, "ilken")
	gs.end_turn()
	gs.end_turn()
	gs.sector.get_world("vey").threat_kind = World.THREAT_RAIDERS
	gs.sector.get_world("vey").threat = 20.0
	check(gs.ships_bound_for("ilken") == ([ship] as Array[Ship]), "the ship is bound for Ilken")
	check(gs.move_ship(ship, "vey") == 0, "it can stop at the world it is passing")
	check(gs.next_pending_siege() == "vey", "and if that is besieged, the player decides")


func test_decommissioning_a_ship() -> void:
	var gs := rich_state()
	var ship: Ship = gs.order.ships[0]
	ship.fittings = [Ship.DROP_PODS]
	gs.load_cohort(gs.order.cohort(2), ship)
	check(not gs.decommission_ship(ship), "not with a cohort aboard")
	gs.unload_all(ship)
	var before := gs.order.materiel
	check(gs.decommission_ship(ship) and not gs.order.ships.has(ship), "a ship at home can be broken up")
	check(gs.order.materiel == before + 80, "for half its materiel")
	for s in gs.order.ships.duplicate():
		gs.decommission_ship(s)
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.order.ships.is_empty(), "loading doesn't replace scrapped ships")


func test_transferring_warriors() -> void:
	var gs := make_state("Rebuilding (normal)")
	var a := gs.order.cohort(2)
	var b := gs.order.cohort(3)
	var first := gs.order.cohort(1)
	var some: Array[Warrior] = []
	some.assign(a.warriors.slice(0, 5))
	var total := gs.order.total_warriors()
	check(gs.transfer_warriors(some, a, b) and b.warriors.has(some[0]) and not a.warriors.has(some[0]), "warriors move between cohorts")
	check(gs.order.total_warriors() == total, "nobody is lost or doubled")
	some.assign(b.warriors.filter(func(w): return not w.is_veteran()).slice(0, 1))
	check(not gs.transfer_warriors(some, b, first), "the First Cohort only takes veterans")
	some.assign(first.warriors.slice(0, 2))
	check(gs.transfer_warriors(some, first, b), "but can send them back out")
	b.location = "vey"
	check(not gs.transfer_warriors(some, b, a), "cohorts have to be in the same place")
	b.location = "halveth"
	while b.free_places() > 1:
		b.warriors.append(gs.make_warrior(Warrior.Role.LINE, "vey", 300))
	some.assign(a.warriors.slice(0, 2))
	check(not gs.transfer_warriors(some, a, b), "and need the room")


func test_transfers_respect_the_ship() -> void:
	var gs := make_state("Full Charter (easy)")
	var ship: Ship = gs.order.ships[0]
	gs.load_cohort(gs.order.cohort(2), ship)
	gs.load_cohort(gs.order.cohort(3), ship)
	while gs.order.space_used(ship) < ship.capacity - 1:
		gs.order.cohort(3).warriors.append(gs.make_warrior(Warrior.Role.LINE, "vey", 300))
	check(gs.room_for_transfer(gs.order.cohort(4), gs.order.cohort(2)) == 1, "no more come aboard than the ship can carry")
	check(gs.room_for_transfer(gs.order.cohort(3), gs.order.cohort(2)) == 6, "those already aboard need no berth")


func test_dissolving_a_cohort() -> void:
	var gs := make_state("Rebuilding (normal)")
	var c := gs.order.cohort(4)
	c.equipment = {"line_burners": 2}
	var total := gs.order.total_warriors()
	check(not gs.dissolve_cohort(gs.order.cohort(1)), "the First Cohort stays")
	check(gs.dissolve_cohort(c) and gs.order.cohort(4) == null, "a cohort can be dissolved")
	check(gs.order.total_warriors() == total, "its warriors join the others")
	var sets := 0
	for other in gs.order.cohorts:
		sets += int(other.equipment.get("line_burners", 0))
		check(other.strength() <= other.capacity, "the %s isn't overfilled" % other.display_name())
	check(sets == 2, "and its weapons go with them")
	gs.order.credits = 1000
	check(gs.raise_cohort().number == 4 and gs.order.cohorts[3].number == 4, "the next cohort raised takes the free number")
	var lone := gs.order.cohort(5)
	lone.location = "vey"
	check(not gs.dissolve_cohort(lone), "a cohort on its own has nowhere to send its warriors")
	lone.warriors.clear()
	check(gs.dissolve_cohort(lone), "an empty one can go anywhere")


func test_gates_form_a_tree() -> void:
	var sector := Sector.load_from_file("res://data/sector.json")
	var root: String = sector.dead_gate["world"]
	var gated := {root: ""}  # world -> the world its gate leads back to
	var open: Array[String] = [root]
	var gates := 0
	for lane in sector.lanes:
		if lane["kind"] == Sector.GATE:
			gates += 1
	while not open.is_empty():
		var id: String = open.pop_front()
		for n in sector.neighbours(id):
			if sector.lane_between(id, n)["kind"] == Sector.GATE and not gated.has(n):
				gated[n] = id
				open.append(n)
	check(gates == gated.size() - 1, "the gates have no loops and none is cut off from the root")
	for sub in sector.subsectors:
		check(gated.get(sub["hub"], "") == root, "%s hangs off the root" % sub["name"])
	for w in sector.all_worlds():
		check(sector.travel_months(root, w.id) >= 0, "%s can be reached" % w.name)
		if w.id != root:
			check(not sector.subsector_of(w).is_empty(), "%s lies in a sub-sector" % w.name)
			if gated.has(w.id) and gated[w.id] != root:
				check(sector.subsector_of(sector.get_world(gated[w.id])) == sector.subsector_of(w), "%s's gate stays in its sub-sector" % w.name)


func test_routes_follow_the_gates() -> void:
	var sector := Sector.load_from_file("res://data/sector.json")
	check(sector.route("kessaly", "ostra") == (["kessaly", "halveth", "sorrowgate", "tamsin", "ostra"] as Array[String]), "far gates are reached through the root")
	check(sector.travel_months("kessaly", "ostra") == 4, "at a month a gate")
	check(sector.route("vey", "vey") == (["vey"] as Array[String]), "no way to go is a route of one")


func test_saves_from_before_a_world_existed() -> void:
	var gs := make_state("Rebuilding (normal)")
	gs.sector.get_world("ostra").threat = 61.0
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	for id in ["dunmarrow", "quill"]:
		d["worlds"].erase(id)
	var copy := GameState.from_dict(d)
	check(not copy.sector.get_world("dunmarrow").has_threat(), "a world the save doesn't know starts calm")
	check(copy.sector.get_world("ostra").threat == 61.0, "and the others keep their state")
	copy.end_turn()


func test_planet_orders_start_with_few_ships() -> void:
	check(make_state("Full Charter (easy)").order.ships.size() == 3, "a full planet-based order has 3 ships")
	check(make_state("Rebuilding (normal)").order.ships.size() == 2, "a half-strength one has 2")
	check(make_state("Remnant (hard)").order.ships.size() == 1, "a remnant has 1")
	var gs := make_state("Full Charter (easy)")
	for c in gs.order.cohorts:
		if c.is_aboard():
			check(false, "planet-based cohorts start on the ground")
			return


func test_fleet_orders_have_a_ship_per_cohort() -> void:
	var s := CampaignSettings.new()
	s.apply_preset("Rebuilding (normal)")
	s.base = CampaignSettings.Base.FLEET
	s.rng_seed = 3
	var gs := GameState.new_campaign(s)
	check(gs.order.ships.size() == gs.order.cohorts.size(), "a fleet-based order has a ship for every cohort")
	var aboard := 0
	for c in gs.order.cohorts:
		if c.is_aboard():
			aboard += 1
	check(aboard == gs.order.cohorts.size(), "fleet-based cohorts start embarked")
	gs.order.credits = 5000
	gs.raise_cohort()
	check(gs.order.shipyard.size() == 1, "a new cohort's ship is laid down")
	for i in Ship.HULLS[Ship.CRUISER]["months"]:
		gs.end_turn()
	check(gs.order.ships.size() == gs.order.cohorts.size(), "and joins the fleet when it is built")


func test_ships_have_limited_room() -> void:
	var gs := make_state("Full Charter (easy)")
	var ship: Ship = gs.order.ships[0]
	check(gs.load_cohort(gs.order.cohort(1), ship), "the First Cohort fills a ship")
	check(not gs.load_cohort(gs.order.cohort(2), ship), "nothing else fits beside it")
	var other: Ship = gs.order.ships[1]
	check(gs.load_cohort(gs.order.cohort(2), other) and gs.load_cohort(gs.order.cohort(3), other), "two regular cohorts share a ship")


func rich_state() -> GameState:
	var gs := make_state("Full Charter (easy)")
	gs.order.credits = 10000
	gs.order.materiel = 2000
	return gs


func test_ships_take_time_to_build() -> void:
	var gs := rich_state()
	var ship := gs.build_ship([Ship.DROP_PODS, Ship.EXTRA_STOWAGE])
	check(gs.order.credits == 10000 - 600 - 250 - 150 and gs.order.materiel == 2000 - 100 - 60 - 40, "fittings add to the price")
	check(ship.yard_months == 10 and not gs.order.ships.has(ship), "and to the building time")
	for i in 9:
		gs.end_turn()
	check(not gs.order.ships.has(ship), "the ship isn't ready early")
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.order.shipyard.size() == 1 and copy.order.shipyard[0].fittings == ship.fittings, "a save keeps the yard")
	copy.end_turn()
	check(copy.order.shipyard.is_empty() and copy.order.ships[-1].drop_pods() == 3, "and work goes on after loading")
	gs.end_turn()
	check(gs.order.ships.has(ship) and gs.order.shipyard.is_empty(), "the ship joins the fleet on time")


func test_ship_designs_have_limits() -> void:
	var gs := rich_state()
	var tubes := Ship.TORPEDO_TUBES
	check(gs.build_ship([tubes, tubes, tubes, tubes]) == null, "a ship has three slots")
	gs.order.materiel = 100
	check(gs.build_ship([tubes]) == null and gs.order.credits == 10000, "a ship nobody can pay for isn't started")
	check(gs.build_ship() != null, "a bare hull is cheaper")


func test_ship_types_differ() -> void:
	var gs := rich_state()
	check(gs.build_ship([Ship.DROP_PODS, Ship.DROP_PODS], Ship.FRIGATE) == null, "a frigate has one slot")
	var frigate := gs.build_ship([], Ship.FRIGATE)
	var capital := gs.build_ship([Ship.DROP_PODS, Ship.DROP_PODS, Ship.DROP_PODS, Ship.DROP_PODS, Ship.DROP_PODS], Ship.CAPITAL)
	check(frigate != null and capital != null, "a Commandery has five")
	check(gs.order.credits == 10000 - 300 - 1400 - 5 * 250, "each type has its price")
	check(frigate.yard_months == 3 and capital.yard_months == 12 + 5 * 2, "and its building time")
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.order.shipyard[0].hull == Ship.FRIGATE and copy.order.shipyard[1].hull == Ship.CAPITAL, "a save keeps the types")
	var old := gs.order.ships[0].to_dict()
	old.erase("hull")
	check(Ship.from_dict(old).hull == Ship.CRUISER, "ships from older saves are cruisers")

	var ship := gs.order.ships[0]
	ship.hull = Ship.FRIGATE
	check(not gs.load_cohort(gs.order.cohort(1), ship) and gs.load_cohort(gs.order.cohort(2), ship), "a frigate carries one regular cohort")
	check(not gs.load_cohort(gs.order.cohort(3), ship), "and no more")


func test_ship_types_travel_at_their_own_speed() -> void:
	var gs := make_state("Full Charter (easy)")
	var months := {}
	for hull in Ship.HULLS:
		var ship := gs.order.ships[0]
		ship.hull = hull
		months[hull] = gs.plan_journey(ship, "orrin")["months"]
		check(gs.plan_journey(ship, "kessaly")["months"] == 1, "a gate takes any ship through in a month")
	check(months == {Ship.FRIGATE: 1, Ship.CRUISER: 2, Ship.CAPITAL: 3}, "drive lanes take a small ship less time")
	var slow := gs.order.ships[0]
	gs.move_ship(slow, "orrin")
	gs.end_turn()
	gs.end_turn()
	check(gs.plan_journey(slow, "halveth")["months"] == 2, "turning back takes a slow ship as long as it has flown")
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.order.ships[0].months_to_arrive == 1 and copy.order.ships[0].travel_total == 3, "a save keeps its progress")
	gs.end_turn()
	check(slow.location == "orrin" and not slow.is_travelling(), "and it arrives on time")


func test_extra_stowage_carries_another_cohort() -> void:
	var gs := rich_state()
	var ship := gs.order.ships[0]
	ship.fittings = [Ship.EXTRA_STOWAGE]
	check(gs.load_cohort(gs.order.cohort(1), ship) and gs.load_cohort(gs.order.cohort(2), ship), "the First Cohort and another fit")
	check(not gs.load_cohort(gs.order.cohort(3), ship), "but not a third")


func test_refits_take_a_ship_out_of_service() -> void:
	var gs := rich_state()
	var ship := gs.order.ships[0]
	gs.load_cohort(gs.order.cohort(2), ship)
	check(not gs.refit_ship(ship, [Ship.DROP_PODS]), "a ship with cohorts aboard can't be refitted")
	gs.unload_all(ship)
	check(not gs.refit_ship(ship, []), "a refit has to change something")
	check(gs.refit_ship(ship, [Ship.DROP_PODS]) and gs.order.credits == 9750, "a refit costs what is added")
	check(gs.ships_at("halveth").size() == 2, "the ship is out of service")
	gs.end_turn()
	gs.end_turn()
	check(gs.order.ships.has(ship) and ship.drop_pods() == 3, "and comes back refitted")
	check(gs.refit_ship(ship, []) and ship.yard_months == 1 and gs.order.credits > 9000, "stripping it is free but takes a month")


func test_only_ship_in_the_yard_survives_saving() -> void:
	var gs := make_state("Remnant (hard)")
	gs.order.credits = 5000
	gs.order.materiel = 500
	gs.refit_ship(gs.order.ships[0], [Ship.TORPEDO_TUBES])
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.order.ships.is_empty() and copy.order.shipyard.size() == 1, "loading doesn't hand out free ships")


func test_embarked_cohorts_do_not_fight() -> void:
	var gs := make_state("Full Charter (easy)")
	var home := gs.sector.get_world("halveth")
	home.threat_kind = World.THREAT_VASHARI
	home.threat = 50.0
	var ship: Ship = gs.order.ships[0]
	for c in gs.order.cohorts:
		c.ship_id = ship.id
	gs._update_threats()
	check(home.threat > 50.0, "cohorts still aboard ship do not push a threat back")


func test_home_world_gives_materiel() -> void:
	var planet := make_state("Rebuilding (normal)")
	var s := CampaignSettings.new()
	s.apply_preset("Rebuilding (normal)")
	s.base = CampaignSettings.Base.FLEET
	s.rng_seed = 42
	var fleet := GameState.new_campaign(s)
	check(planet.monthly_materiel() > fleet.monthly_materiel(), "a home world's forges add materiel")


func test_stationed_cohort_breaks_a_threat() -> void:
	var gs := make_state("Full Charter (easy)")
	var ilken := gs.sector.get_world("ilken")
	ilken.threat_kind = World.THREAT_RAIDERS
	ilken.threat = 20.0
	var c := gs.order.cohort(1)
	c.location = "ilken"
	c.ship_id = 0
	for i in 6:
		gs.end_turn()
	check(ilken.threat_kind != World.THREAT_RAIDERS or ilken.threat < 20.0, "a full cohort pushes raiders back")


func test_unchecked_bloom_takes_a_world() -> void:
	var gs := make_state("Rebuilding (normal)")
	var ostra := gs.sector.get_world("ostra")
	ostra.threat = 95.0
	for i in 3:
		gs.end_turn()
	check(ostra.in_bloom, "an unchecked Bloom takes the world")
	check(not ostra.recruiting, "a world in bloom gives no recruits")


func test_size_cap_costs_standing() -> void:
	var gs := make_state("Full Charter (easy)")
	gs.order.credits = 10000
	gs.raise_cohort()
	check(gs.order.cohorts.size() == 11, "an eleventh cohort can be raised")
	check(gs.charter_clauses()[0]["status"] == "broken", "the size clause shows as broken")
	var before := gs.order.charter_standing
	gs._apply_charter()
	check(gs.order.charter_standing < before, "breaking the size cap costs standing")


func test_small_order_gains_standing() -> void:
	var gs := make_state("Remnant (hard)")
	var before := gs.order.charter_standing
	gs._apply_charter()
	check(gs.order.charter_standing > before, "a small order looks harmless and gains standing")


func test_promote_veterans_to_first_cohort() -> void:
	var gs := make_state("Rebuilding (normal)")
	var first := gs.order.cohort(1)
	var second := gs.order.cohort(2)
	var before := first.strength()
	var moved := gs.promote_veterans(second)
	check(first.strength() == before + moved, "promoted veterans join the First Cohort")
	check(first.strength() <= first.capacity, "promotion respects the First Cohort's size")


func test_save_round_trip() -> void:
	var gs := make_state("Rebuilding (normal)")
	gs.order.vael_cultures = 20
	for i in 10:
		gs.order.candidates.append(gs.make_warrior(Warrior.Role.LINE, "halveth", 200))
	gs.bond_candidates(5)
	gs.load_cohort(gs.order.cohort(3), gs.order.ships[0])
	gs.move_ship(gs.order.ships[0], "ostra")
	for i in 7:
		gs.end_turn()
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.date_string() == gs.date_string(), "a save keeps the date")
	check(copy.order.total_warriors() == gs.order.total_warriors(), "a save keeps every warrior")
	check(copy.order.novices.size() == gs.order.novices.size(), "a save keeps the novitiate")
	check(copy.order.ships[0].destination == gs.order.ships[0].destination, "a save keeps ships on the move")
	check(copy.order.cohort(3).ship_id == gs.order.cohort(3).ship_id, "a save keeps cohorts aboard their ships")
	check(copy.sector.get_world("ostra").threat == gs.sector.get_world("ostra").threat, "a save keeps threats")
	check(copy.order.colour.is_equal_approx(gs.order.colour), "a save keeps the order's colours")
	# Same random state means the same future.
	for i in 12:
		gs.end_turn()
		copy.end_turn()
	check(copy.chronicle == gs.chronicle, "a loaded game plays out exactly like the original")


func test_save_files() -> void:
	var gs := make_state("Full Charter (easy)")
	var path := SaveSystem.save(gs, "Test save")
	check(path != "" and FileAccess.file_exists(path), "a save file is written")
	var found := false
	for s in SaveSystem.list_saves():
		if s["path"] == path:
			found = true
	check(found, "the save shows up in the list")
	var loaded := SaveSystem.load_game(path)
	check(loaded != null and loaded.order.total_warriors() == gs.order.total_warriors(), "a save file loads")
	DirAccess.remove_absolute(path)


func test_breaking_a_threat_moves_opinions() -> void:
	var gs := make_state("Full Charter (easy)")
	var levy_before: float = gs.order.opinions[Factions.LEVY]
	var vashari_before: float = gs.order.opinions[Factions.VASHARI]
	gs._opinions_after_victory(World.THREAT_VASHARI)
	check(gs.order.opinions[Factions.LEVY] > levy_before, "the Levy likes threats broken")
	check(gs.order.opinions[Factions.VASHARI] < vashari_before, "the Vashari resent being fought")


func test_oversized_order_angers_sister_orders() -> void:
	var gs := make_state("Full Charter (easy)")
	gs.order.credits = 10000
	gs.raise_cohort()
	var before: float = gs.order.opinions[Factions.SISTERS]
	gs._apply_charter()
	check(gs.order.opinions[Factions.SISTERS] < before, "sister orders resent an order over the cap")


func test_the_navy_watches_the_orders_fleet() -> void:
	var gs := make_state("Full Charter (easy)")
	gs.order.ships[0].hull = Ship.CAPITAL
	gs._apply_charter()
	check(is_equal_approx(gs.order.opinions[Factions.NAVY], 50.0), "the Navy accepts one Commandery")
	gs.order.ships[1].hull = Ship.CAPITAL
	gs._apply_charter()
	check(is_equal_approx(gs.order.opinions[Factions.NAVY], 49.5), "a second one worries it")
	gs._opinions_after_victory(World.THREAT_RAIDERS)
	check(is_equal_approx(gs.order.opinions[Factions.NAVY], 52.5), "but it is glad to see raiders beaten")
	var saved := gs.to_dict()
	saved["order"]["opinions"].erase(Factions.NAVY)
	saved["order"].erase("cast")
	check(is_equal_approx(GameState.from_dict(JSON.parse_string(JSON.stringify(saved))).order.opinions[Factions.NAVY], 50.0), "in older saves it starts out neutral")


func test_opinions_survive_saving() -> void:
	var gs := make_state("Rebuilding (normal)")
	gs.order.change_opinion(Factions.TECHGUILDS, -17.0)
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(is_equal_approx(copy.order.opinions[Factions.TECHGUILDS], 33.0), "a save keeps faction opinions")


# --- Sieges ------------------------------------------------------------------

## A campaign with a cohort aboard a ship one month away from besieged Kessaly.
func siege_state(threat := 30.0, cohort_number := 2) -> GameState:
	var gs := make_state("Full Charter (easy)")
	var w := gs.sector.get_world("kessaly")
	w.threat_kind = World.THREAT_RAIDERS
	w.threat = threat
	w.fleet_level = 4  # its ships are gone, and no more will come
	gs.load_cohort(gs.order.cohort(cohort_number), gs.order.ships[0])
	gs.move_ship(gs.order.ships[0], "kessaly")
	return gs


func test_arriving_at_a_siege_asks_for_deployment() -> void:
	var gs := siege_state()
	check(gs.next_pending_siege() == "", "nothing is asked before the ship arrives")
	gs.end_turn()
	check(gs.next_pending_siege() == "kessaly", "arriving with a cohort asks for a deployment")
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.next_pending_siege() == "kessaly", "a save keeps the pending siege")
	gs.dismiss_siege("kessaly")
	check(gs.next_pending_siege() == "", "the player can decline")
	check(gs.siege_problem("kessaly") == "", "and fight later")


# --- The Navy ----------------------------------------------------------------

## A campaign where only one world is threatened, and by this.
func navy_state(world_id: String, kind: String, threat: float) -> GameState:
	var gs := make_state("Full Charter (easy)")
	for w in gs.sector.all_worlds():
		w.clear_threat()
	var w := gs.sector.get_world(world_id)
	w.threat_kind = kind
	w.threat = threat
	gs._gather_fleet(w)
	gs.navy = Navy.create(gs)
	return gs


func test_the_navy_clears_orbits_on_its_own() -> void:
	var gs := navy_state("kessaly", World.THREAT_RAIDERS, 20.0)
	var w := gs.sector.get_world("kessaly")
	var s: Squadron = gs.navy.squadrons[0]
	check(s.is_travelling() and s.next_stop == "kessaly", "the squadron at Halveth is on its way from the start")
	check(gs.navy.bound_for("kessaly") == [s] and gs.navy.months_to(gs, s, "kessaly") == 1, "a month away")
	check(gs.navy.squadrons.filter(func(o): return o.goal == "kessaly").size() == 1, "and only that one")
	gs.end_turn()
	check(s.is_at("kessaly") and w.is_contested() and gs.news.size() == 1, "it arrives a month before it attacks, and says so")
	gs.end_turn()
	check(not w.is_contested() and w.is_besieged(), "it clears the orbit, but not the ground")
	check(gs.is_blockaded(w), "and holds what it cleared")
	var was := w.threat
	w.levy_strength = 0.0
	gs.end_turn()
	check(w.threat <= was, "so that the threat doesn't grow")


func test_the_navy_leaves_what_is_too_strong_for_it() -> void:
	var gs := navy_state("grist", World.THREAT_VASHARI, 85.0)
	var w := gs.sector.get_world("grist")
	check(not gs.navy.dares([gs.navy.squadrons[0]] as Array[Squadron], w), "one squadron is no match for a great fleet")
	check(gs.navy.dares(gs.navy.squadrons, w), "all of them are")
	gs.end_turn()
	check(gs.navy.squadrons.filter(func(s): return s.goal == "grist").size() >= 2, "so more than one goes")
	gs = navy_state("grist", World.THREAT_VASHARI, 30.0)
	gs.end_turn()
	var reserve: Squadron = gs.navy.squadrons[3]
	check(reserve.goal != "grist", "the reserve stays for greater threats")


func test_the_navy_comes_when_called() -> void:
	var gs := navy_state("wendel", World.THREAT_BLOOM, 20.0)
	for s in gs.navy.squadrons:  # none has set out yet
		s.goal = ""
		s.next_stop = ""
	gs.order.cast.settle(Factions.NAVY, 45.0)
	check(gs.navy.call_problem(gs, "wendel") != "", "not for an order it thinks little of")
	gs.order.cast.settle(Factions.NAVY, 60.0)
	check(gs.navy.call_problem(gs, "calder") != "", "nor to a world at peace")
	var coming := gs.call_navy("wendel")
	check(coming.size() == 1 and coming[0].called and coming[0].goal == "wendel", "but the nearest squadron comes")
	check(is_equal_approx(gs.order.opinions[Factions.NAVY], 60.0 - Navy.CALL_COST), "for some goodwill")
	check(gs.call_navy("wendel").is_empty(), "once")
	# Something nearer and bigger doesn't draw it away.
	gs.end_turn()
	var w := gs.sector.get_world("brasshollow")
	w.threat_kind = World.THREAT_RAIDERS
	w.threat = 30.0
	gs._gather_fleet(w)
	for i in 14:
		gs.end_turn()
		if not gs.sector.get_world("wendel").is_contested():
			break
	check(not gs.sector.get_world("wendel").is_contested(), "and it does what it came for")


func test_the_order_fights_beside_the_navy() -> void:
	var gs := navy_state("kessaly", World.THREAT_RAIDERS, 45.0)
	var s: Squadron = gs.navy.squadrons[0]
	s.location = "kessaly"
	s.next_stop = ""
	gs.order.ships[0].location = "kessaly"
	var orbit := gs.prepare_orbit("kessaly")
	check(orbit.navy.size() == 3 and orbit.battle.team_ships(Battle.TEAM_PLAYER).size() == 4, "the squadron joins the battle")
	gs.order.cast.settle(Factions.NAVY, 30.0)
	check(gs.prepare_orbit("kessaly").navy.is_empty(), "unless it thinks too little of the order")
	gs.order.cast.settle(Factions.NAVY, 50.0)
	AutoBattle.for_orbit(orbit).run()
	var hurt: SpaceShip = orbit.navy.keys()[0]
	hurt.hull = 50
	var r := gs.resolve_orbit(orbit)
	check(r["victory"] and gs.order.opinions[Factions.NAVY] > 50.0, "winning together pleases it")
	check(orbit.navy[hurt]["entry"]["hull"] == 50, "its ships keep their damage")


func test_a_beaten_squadron_goes_home_and_is_rebuilt() -> void:
	var gs := navy_state("kessaly", World.THREAT_RAIDERS, 45.0)
	var s: Squadron = gs.navy.squadrons[0]
	s.location = "kessaly"
	s.next_stop = ""
	var orbit := gs.orbit_battle_of("kessaly", [] as Array[Ship], [s] as Array[Squadron])
	orbit.battle.start()
	var ships := orbit.navy.keys()
	orbit.battle._lose(ships[0])
	orbit.battle._lose(ships[1])
	orbit.battle.leave(ships[2]) if orbit.battle.can_leave(ships[2]) else orbit.battle.remove_ship(ships[2])
	if not orbit.battle.escaped.has(ships[2]):
		orbit.battle.escaped.append(ships[2])
	gs.settle_navy_battle(orbit)
	check(s.ships.size() == 1 and s.refitting and gs.sector.get_world("kessaly").is_contested(), "what is left gives up")
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.navy.squadrons[0].to_dict() == s.to_dict(), "a save keeps it as it is")
	gs.sector.get_world("kessaly").clear_threat()
	for i in 3:
		gs.end_turn()
	check(s.is_at("halveth") and s.refitting, "it goes home")
	for i in 14:
		gs.end_turn()
	check(s.ships.size() == 3 and not s.refitting and s.condition() > 0.99, "and is made whole in time")
	var old := gs.to_dict()
	old.erase("navy")
	check(GameState.from_dict(JSON.parse_string(JSON.stringify(old))).navy.squadrons.size() == 4, "old saves get a Navy")


func test_battles_use_the_orders_colours() -> void:
	var data := CombatData.load_default()
	var usual := data.colour_of_side("order")
	CombatData.order_colour = Color.SEA_GREEN
	check(data.colour_of_side("order") == Color.SEA_GREEN and SpaceData.colour_of_side("order") == Color.SEA_GREEN, "on the ground and in space")
	check(data.ground_colour_of_side("order") == Color.SEA_GREEN, "with the same under them")
	CombatData.order_colour = CampaignSettings.new().colour
	check(data.ground_colour_of_side("order") == CombatData.FRIENDLY, "unless the enemy's is too much like it")
	CombatData.order_colour = Color.TRANSPARENT
	check(data.colour_of_side("order") == usual, "and the sandboxes keep theirs")


func test_a_siege_can_be_fought_under_an_enemy_fleet() -> void:
	var gs := siege_state()
	gs.end_turn()
	gs.unload_cohort(gs.order.cohort(2))
	var w := gs.sector.get_world("kessaly")
	w.fleet_level = 0
	gs._gather_fleet(w)
	check(w.is_contested(), "an enemy fleet holds the orbit")
	check(gs.siege_problem("kessaly") == "", "a cohort on the ground can still fight")
	var siege := gs.prepare_siege("kessaly")
	check(siege != null and siege.craft.is_empty() and not siege.squads.is_empty(), "without help from the ships")
	check(gs.try_siege(0, "kessaly") != null, "and its odds can be tried")


func test_no_deployment_without_a_siege_or_cohorts() -> void:
	var calm := siege_state()
	calm.sector.get_world("kessaly").clear_threat()
	calm.end_turn()
	check(calm.next_pending_siege() == "", "a calm world asks for nothing")
	var empty := siege_state()
	empty.order.cohort(2).ship_id = 0
	empty.end_turn()
	check(empty.next_pending_siege() == "", "an empty ship asks for nothing")


func test_every_fit_warrior_musters_once() -> void:
	var gs := siege_state()
	gs.end_turn()
	var c := gs.order.cohort(2)
	for i in 5:
		c.warriors[i].wounded_months = 3
	var s := gs.prepare_siege("kessaly")
	var seen := {}
	for u in s.squads:
		check(s.members[u.id].size() == u.models(), "%s has a figure per warrior" % u.name)
		check(u.max_hp == u.hp, "%s can't be healed past its headcount" % u.name)
		for w in s.members[u.id]:
			check(w.is_fit() and not seen.has(w.id), "a warrior stands in one squad, and only if fit")
			seen[w.id] = true
	check(seen.size() == c.fit_strength(), "every fit warrior has a place")
	check(s.squads[0].type_id == "captain", "a cohort brings its Captain")


func test_veterans_are_counted_when_mustering() -> void:
	var gs := siege_state()
	gs.end_turn()
	var c := gs.order.cohort(2)
	for i in c.warriors.size():
		c.warriors[i].kills = 0
		c.warriors[i].months_service = Warrior.VETERAN_MONTHS if i % 3 == 0 else 12
	var s := gs.prepare_siege("kessaly")
	var some := false
	for u in s.squads:
		var old: int = s.members[u.id].filter(func(w): return w.is_veteran()).size()
		some = some or old > 0
		check(is_equal_approx(u.veterans, float(old) / s.members[u.id].size()), "%s knows its share of veterans" % u.name)
	check(some, "the cohort's veterans take the field")
	for u in s.battle.units:
		if u.side == "levy":
			check(u.veterans == 0.0, "the Levy has no veterans of the Order")


func test_levy_cannot_be_deployed_by_the_player() -> void:
	var gs := siege_state()
	gs.end_turn()
	var s := gs.prepare_siege("kessaly")
	var levy: BattleUnit = null
	for u in s.battle.units:
		if u.side == "levy":
			levy = u
	check(levy != null, "Kessaly has a Levy garrison")
	var before := levy.cell
	check(s.deploy_cells(levy).is_empty(), "the Levy has nowhere the player may put it")
	check(not s.deploy(levy, Vector2i(0, 0)) and levy.cell == before, "the player can't move the Levy")
	check(not s.hold_back(levy) and s.battle.units.has(levy), "or pull it back")
	s.deploy_all()
	s.hold_back_all()
	check(s.deployed().is_empty() and s.battle.units.has(levy), "holding all back leaves the Levy in place")


func test_squads_deploy_only_in_the_landing_zone() -> void:
	var gs := siege_state()
	gs.end_turn()
	var s := gs.prepare_siege("kessaly")
	var u := s.squads[0]
	check(s.deploy(u, Vector2i(1, 1)) and s.is_deployed(u), "a squad deploys in the zone")
	check(s.deploy(u, Vector2i(2, 2)) and u.cell == Vector2i(2, 2), "and can be moved")
	check(not s.deploy(u, Vector2i(10, 5)), "but not outside the zone")
	check(not s.deploy(s.squads[1], Vector2i(2, 2)), "or onto another squad")
	s.deploy_all()
	check(s.deployed().size() == s.squads.size(), "a cohort fits in the zone")


func test_drop_pods_land_squads_anywhere() -> void:
	var gs := siege_state()
	gs.order.ships[0].fittings = [Ship.DROP_PODS]
	gs.end_turn()
	var s := gs.prepare_siege("kessaly")
	check(s.pod_ships.size() == 1, "the ship overhead brings its pods")
	for i in 3:
		check(s.deploy(s.squads[i], s.pod_cells(s.squads[i]).keys()[-1]), "a squad lands outside the zone")
	check(s.pods_used(s.pod_ships[0]) == 3 and s.pod_cells(s.squads[3]).is_empty(), "three pods carry three squads")
	check(not s.pod_cells(s.squads[0]).is_empty(), "a squad in a pod can still be moved")
	var enemy: BattleUnit = s.battle.team_units(Battle.TEAM_ENEMY)[0]
	check(not s.deploy(s.squads[0], enemy.cell), "but not on top of the enemy")
	s.hold_back(s.squads[0])
	check(not s.pod_cells(s.squads[3]).is_empty(), "holding a squad back frees its pod")
	for u in s.battle.units:
		if u.side == "levy":
			check(s.pod_cells(u).is_empty(), "the Levy get no pods")
	gs.unload_all(gs.order.ships[0])
	var landed := gs.prepare_siege("kessaly")
	check(landed.pod_ships.is_empty(), "cohorts on the ground can't use the pods")


func test_stormcraft_join_sieges() -> void:
	var gs := siege_state()
	var ship: Ship = gs.order.ships[0]
	ship.fittings = [Ship.STORMCRAFT_BAY, Ship.DROP_PODS]
	gs.end_turn()
	var s := gs.prepare_siege("kessaly")
	check(s.craft.size() == 1, "a bay brings one Stormcraft")
	var craft: BattleUnit = s.craft.keys()[0]
	s.deploy_all()
	check(s.is_deployed(craft) and s.deployed().size() == s.squads.size(), "it deploys with the cohort")
	check(not s.deploy(craft, Vector2i(3, 2)), "and must fit in the zone")
	s.battle.start()
	var rider: BattleUnit = s.squads[1]
	s.battle.units.erase(rider)
	craft.passenger = rider
	check(s.is_deployed(rider), "a squad aboard is in the battle")
	rider.hp -= rider.hp_per_model() * 2
	var toll := gs.resolve_siege(s)
	check(toll["dead"] + toll["wounded"] == 2, "and its losses count")
	check(ship.stormcraft() == 1, "a surviving Stormcraft stays with its ship")
	gs = siege_state()
	ship = gs.order.ships[0]
	ship.fittings = [Ship.STORMCRAFT_BAY, Ship.DROP_PODS]
	gs.end_turn()
	s = gs.prepare_siege("kessaly")
	s.deploy_all()
	s.battle.start()
	s.battle._kill(s.craft.keys()[0])
	gs.resolve_siege(s)
	check(ship.fittings == [Ship.DROP_PODS], "one shot down is gone, bay and all")


func test_small_worlds_have_no_levy() -> void:
	var gs := make_state("Full Charter (easy)")
	check(gs.sector.get_world("vey").levy_garrison().is_empty(), "tiny Vey has no garrison")
	check(gs.sector.get_world("halveth").levy_garrison().size() > 4, "a hive world has a big one")


func test_victory_lifts_the_siege_and_costs_warriors() -> void:
	var gs := siege_state()
	gs.end_turn()
	var c := gs.order.cohort(2)
	var before := c.strength()
	var renown := gs.order.renown
	var s := gs.prepare_siege("kessaly")
	s.deploy_all()
	var reserve := s.squads[-1]
	s.hold_back(reserve)
	s.battle.start()
	var hurt := s.squads[0]
	hurt.hp -= hurt.hp_per_model() * 2
	for u in s.battle.team_units(Battle.TEAM_ENEMY):
		s.battle.units.erase(u)
	hurt.kills = 7
	var kills := 0
	for w in s.members[hurt.id]:
		kills -= w.kills
	var r := gs.resolve_siege(s)
	for w in s.members[hurt.id]:
		kills += w.kills
	check(r["victory"] and r["dead"] + r["wounded"] == 2, "two missing figures are two casualties")
	check(c.strength() == before - r["dead"], "the dead leave the cohort, reserves are safe")
	check(kills == 7, "the squad's warriors are credited with its kills")
	check(not gs.sector.get_world("kessaly").has_threat() and gs.order.renown > renown, "the siege is lifted")
	check(gs.next_pending_siege() == "", "and no longer pending")


func test_withdrawing_leaves_a_weakened_siege() -> void:
	var gs := siege_state(60.0)
	gs.end_turn()
	var w := gs.sector.get_world("kessaly")
	var before := w.threat
	var s := gs.prepare_siege("kessaly")
	s.deploy_all()
	s.battle.start()
	var enemies := s.battle.team_units(Battle.TEAM_ENEMY)
	for i in enemies.size() / 2:
		s.battle.units.erase(enemies[i])
	for u in s.battle.team_units(Battle.TEAM_PLAYER):
		if u.side == "levy":
			s.battle.units.erase(u)
	var r := gs.resolve_siege(s)
	check(not r["victory"] and w.is_besieged(), "the siege goes on")
	check(w.threat < before * 0.7, "but the threat has lost what fell in battle")
	check(w.levy_strength == 0.0, "the Levy's losses last")
	check(gs.prepare_siege("kessaly") == null, "only one battle a month")
	gs.end_turn()
	check(gs.siege_problem("kessaly") == "", "the order can try again next month")
	w.clear_threat()
	gs.end_turn()
	check(w.levy_strength > 0.0, "the garrison refills in peace")


func test_enemies_who_flee_a_siege_stay_a_threat() -> void:
	var gs := siege_state()
	gs.end_turn()
	var s := gs.prepare_siege("kessaly")
	var enemy: BattleUnit = s.battle.team_units(Battle.TEAM_ENEMY)[0]
	s.battle.units.erase(enemy)
	check(s.enemy_share_left() < 1.0, "the fallen no longer count")
	s.battle.fled.append(enemy)
	check(is_equal_approx(s.enemy_share_left(), 1.0), "the fled still do")


func test_reopening_a_siege_gives_the_same_field() -> void:
	var gs := siege_state()
	gs.end_turn()
	var rng_state := gs.rng.state
	var a := gs.prepare_siege("kessaly")
	var b := gs.prepare_siege("kessaly")
	check(a.battle.to_dict() == b.battle.to_dict(), "declining and coming back changes nothing")
	check(gs.rng.state == rng_state, "looking at a siege does not disturb the campaign's luck")


# --- Squad designs and cohort makeup -----------------------------------------

## A full-strength 60-warrior 2nd Cohort with a warrior of every specialist role.
func full_cohort(gs: GameState) -> Cohort:
	var c := gs.order.cohort(2)
	c.warriors.clear()
	gs._populate_cohort(c, c.capacity)
	return c


func count_types(squads: Array[Dictionary]) -> Dictionary:
	var out := {}
	for s in squads:
		out[s["type"]] = out.get(s["type"], 0) + 1
	return out


func test_a_plan_shapes_the_cohort_after_retraining() -> void:
	var gs := make_state("Full Charter (easy)")
	var c := full_cohort(gs)
	var designs := gs.order.designs
	gs.plan_squads(c, designs[2], 5)
	gs.plan_squads(c, designs[0], 9)
	check(c.planned_squads() == 7 and c.makeup[designs[0].id] == 2, "a cohort plans at most 7 squads")
	var need: int = CohortPlan.shortfall(c, designs)[Warrior.Role.HEAVY]
	var trained := CohortPlan.retrain(c, designs, 4)
	check(trained == 4 and CohortPlan.shortfall(c, designs)[Warrior.Role.HEAVY] == need - 4, "a few warriors retrain at a time")
	for i in 20:
		CohortPlan.retrain(c, designs, 4)
	check(CohortPlan.shortfall(c, designs).is_empty(), "until the plan is met")
	check(CohortPlan.retrain(c, designs, 4) == 0, "and then they stop")
	check(c.count_role(Warrior.Role.STRAINKEEPER) == 1, "keepers are never retrained")
	var squads := CohortPlan.muster(c, designs)
	check(count_types(squads) == {"captain": 1, "line": 2, "heavy": 5}, "the cohort fields what was planned: %s" % count_types(squads))
	var n := 0
	for s in squads:
		n += s["warriors"].size()
		check(s["warriors"].size() == (4 if s["type"] == "captain" else 8), "%s is at full strength" % s["name"])
	check(n == 60, "with everyone in it")


func test_every_plan_gives_every_fit_warrior_one_place() -> void:
	var gs := make_state("Full Charter (easy)")
	var designs := gs.order.designs
	designs[0].specialist = "warden"
	designs[1].specialist = "strainkeeper"
	designs[3].specialist = "artificer"
	gs.add_design().specialist = "signal_adept"
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 200:
		var c := gs.order.cohort(1 if i % 5 == 0 else 2)
		c.warriors.clear()
		gs._populate_cohort(c, rng.randi_range(0, c.capacity))
		for w in c.warriors:
			w.wounded_months = 2 if rng.randf() < 0.2 else 0
		c.makeup.clear()
		for d in designs:
			gs.plan_squads(c, d, rng.randi_range(0, 3))
		CohortPlan.retrain(c, designs, rng.randi_range(0, 60))
		var seen := {}
		var ok := true
		for s in CohortPlan.muster(c, designs):
			ok = ok and s["warriors"].size() in range(1, 9)
			for w in s["warriors"]:
				ok = ok and w.is_fit() and not seen.has(w.id)
				seen[w.id] = true
			if s["specialist"] != "":
				ok = ok and s["warriors"][-1].role == CombatData.load_default().specialist_role(s["specialist"])
		if not ok or seen.size() != c.fit_strength():
			check(false, "plan %d leaves nobody out: %d of %d" % [i, seen.size(), c.fit_strength()])
			return
	check(true, "every plan gives every fit warrior one place")


func test_strainkeepers_are_attached_to_squads() -> void:
	var gs := make_state("Full Charter (easy)")
	var c := full_cohort(gs)
	var with_keeper := func(squads: Array[Dictionary]) -> Array:
		return squads.filter(func(s): return s["specialist"] == "strainkeeper")
	var found: Array = with_keeper.call(CohortPlan.muster(c, gs.order.designs))
	check(found.size() == 1 and found[0]["type"] == "line" and found[0]["warriors"].size() > 1, "without a plan the keeper joins a line squad")
	gs.plan_squads(c, gs.order.designs[0], 7)
	found = with_keeper.call(CohortPlan.muster(c, gs.order.designs))
	check(found.size() == 1, "a plan without a post for the keeper still finds one")


func test_old_strainkeeper_squads_still_load() -> void:
	var d := SquadDesign.from_dict({"id": 5, "name": "Strainkeepers", "type": "strainkeeper", "weapon": "", "specialist": "warden"})
	check(d.type == "line" and d.specialist == "strainkeeper", "an old Strainkeeper design becomes a line squad with one attached")


func test_weapons_are_bought_once_and_carried_into_battle() -> void:
	var gs := siege_state()
	gs.end_turn()
	var c := gs.order.cohort(2)
	var d := gs.add_design()
	gs.edit_design(d, "line", "line_burners", "artificer")
	gs.plan_squads(c, d, 2)
	gs.order.materiel = 23
	check(gs.equip_cost(c) == 24 and not gs.equip_cohort(c), "weapons cost materiel for every squad")
	check(CohortPlan.muster(c, gs.order.designs)[1]["weapon"] == "", "a squad without its weapons carries standard arms")
	gs.order.materiel = 30
	check(gs.equip_cohort(c) and gs.order.materiel == 6 and gs.equip_cost(c) == 0, "they are paid for once")
	var u: BattleUnit = null
	for squad in gs.prepare_siege("kessaly").squads:
		if squad.weapon_id != "" and squad.specialist_id != "":
			u = squad
	check(u != null, "a planned squad takes the field with its kit")
	if u:
		check(int(u.ranged()["range"]) == 3 and u.armour() == 5, "and its numbers change")
	check(int(CombatData.load_default().units["line"]["ranged"]["range"]) == 5, "without changing other squads")
	gs.edit_design(d, "scout", d.weapon, "")
	check(d.weapon == "", "a scout can't carry a line squad's weapons")
	gs.edit_design(d, "line", "line_burners", "")
	check(gs.equip_cost(c) == 0, "the cohort keeps weapons it has bought")


func test_plans_survive_saving() -> void:
	var gs := make_state("Full Charter (easy)")
	var d := gs.add_design()
	gs.edit_design(d, "assault", "assault_hammers", "warden")
	gs.plan_squads(gs.order.cohort(2), d, 3)
	gs.equip_cohort(gs.order.cohort(2))
	gs.copy_plan(gs.order.cohort(2))
	check(gs.order.cohort(5).makeup == {d.id: 3} and gs.order.cohort(1).makeup.is_empty(), "a plan copies to the other regular cohorts")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	var copy := GameState.from_dict(saved)
	check(copy.order.design(d.id).to_dict() == d.to_dict(), "a save keeps designs")
	check(copy.order.cohort(2).makeup == {d.id: 3} and copy.order.cohort(2).equipment == {"assault_hammers": 3}, "a save keeps plans and weapons")
	for i in 6:
		gs.end_turn()
		copy.end_turn()
	check(copy.chronicle == gs.chronicle, "and plays on the same")
	saved["order"].erase("designs")
	for cd in saved["order"]["cohorts"]:
		cd.erase("makeup")
		cd.erase("equipment")
	var old := GameState.from_dict(saved)
	check(old.order.designs.size() == SquadDesign.TYPES.size() and old.order.cohort(2).makeup.is_empty(), "older saves get the standard designs and no plan")
	gs.remove_design(d)
	check(gs.order.cohort(5).makeup.is_empty(), "deleting a design clears it from plans")


# --- Cohort designs and ship fittings together -------------------------------

func test_custom_squads_land_by_drop_pod_and_both_survive_saving() -> void:
	var gs := siege_state()
	var c := gs.order.cohort(2)
	var d := gs.add_design()
	gs.edit_design(d, "line", "line_burners", "artificer")
	gs.plan_squads(c, d, 2)
	gs.order.materiel = 1000
	gs.order.credits = 5000
	check(gs.equip_cohort(c), "the cohort is armed")
	gs.order.ship(c.ship_id).fittings = [Ship.DROP_PODS]
	var yard: Array[String] = [Ship.EXTRA_STOWAGE, Ship.TORPEDO_TUBES]
	check(gs.build_ship(yard) != null, "a fitted ship is laid down")

	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(copy.order.design(d.id).to_dict() == d.to_dict() and copy.order.cohort(2).makeup == {d.id: 2}
		and copy.order.cohort(2).equipment == {"line_burners": 2}, "one save keeps the cohort's designs, plan and weapons")
	check(copy.order.ship(c.ship_id).drop_pods() == 3 and copy.order.shipyard.size() == 1
		and copy.order.shipyard[0].fittings == yard, "and the ships' fittings and the yard")

	copy.end_turn()
	var s := copy.prepare_siege("kessaly")
	var custom := s.squads.filter(func(u): return u.weapon_id == "line_burners")
	check(not custom.is_empty(), "the custom squad musters after loading")
	if custom.is_empty():
		return
	var u: BattleUnit = custom[0]
	var cells := s.pod_cells(u)
	check(not cells.is_empty() and s.deploy(u, cells.keys()[-1]) and s.in_pod(u), "and lands by drop pod")
	check(s.pods_used(s.pod_ship(u)) == 1 and u.specialist_id == "artificer", "with its specialist, using one pod")


# --- Battles in orbit --------------------------------------------------------

## The same, with raiders holding the orbit of Kessaly.
func orbit_state(threat := 45.0) -> GameState:
	var gs := siege_state(threat)
	var w := gs.sector.get_world("kessaly")
	w.fleet_level = 0
	gs._gather_fleet(w)
	return gs


func arrived_state(threat := 45.0) -> GameState:
	var gs := orbit_state(threat)
	gs.end_turn()
	return gs


func types_of(w: World) -> Array:
	return w.fleet.map(func(e): return e["type"])


func test_threats_bring_fleets_that_grow() -> void:
	var gs := make_state("Full Charter (easy)")
	for id in ["ostra", "ilken", "mareth"]:
		check(gs.sector.get_world(id).is_contested(), "every threat at the start has a fleet")
	var w := gs.sector.get_world("vey")
	w.threat_kind = World.THREAT_RAIDERS
	for level in 4:
		w.threat = [10.0, 45.0, 65.0, 90.0][level]
		gs._gather_fleet(w)
		var wanted: Array = SpaceData.load_default().threat_fleets["raiders"][level].duplicate()
		var got := types_of(w)
		wanted.sort()
		got.sort()
		check(got == wanted, "an untouched fleet is as big as its level says")
	w.fleet.clear()
	gs._gather_fleet(w)
	check(w.fleet.is_empty(), "a destroyed fleet doesn't come back at the same level")
	w.clear_threat()
	w.threat_kind = World.THREAT_RAIDERS
	w.threat = 20.0
	gs._gather_fleet(w)
	w.fleet.clear()
	w.threat = 40.0
	gs._gather_fleet(w)
	check(types_of(w) == ["raider_hulk"], "but growth brings what is new")


func test_fleets_survive_saving_and_old_saves_get_them() -> void:
	var gs := arrived_state()
	gs.sector.get_world("kessaly").fleet[0]["hull"] = 7
	gs.order.ships[0].condition = 0.4
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	var copy := GameState.from_dict(d)
	check(copy.sector.get_world("kessaly").fleet == gs.sector.get_world("kessaly").fleet, "a save keeps the enemy fleet and its damage")
	check(copy.next_pending_orbit() == "kessaly" and is_equal_approx(copy.order.ships[0].condition, 0.4), "and what awaits the player")
	for id in d["worlds"]:
		for key in ["fleet", "fleet_level", "last_orbit_month"]:
			d["worlds"][id].erase(key)
	d.erase("pending_orbits")
	for ship in d["order"]["ships"]:
		for key in ["condition", "repairing", "came_from"]:
			ship.erase(key)
	var old := GameState.from_dict(d)
	check(old.sector.get_world("ostra").is_contested(), "threats in an old save get their fleets")
	check(old.next_pending_orbit() == "kessaly" and old.order.ships[0].condition == 1.0, "and meet ships already there")


func test_nobody_lands_past_an_enemy_fleet() -> void:
	var gs := arrived_state()
	var ship: Ship = gs.order.ships[0]
	check(gs.next_pending_orbit() == "kessaly" and gs.next_pending_siege() == "", "the fleet comes before the siege")
	check(not gs.unload_cohort(gs.order.cohort(2)) and gs.siege_problem("kessaly") != "", "a cohort in orbit can't land")
	gs.order.cohort(3).location = "kessaly"
	check(gs.siege_problem("kessaly") == "" and gs.cohorts_for_siege("kessaly") == ([gs.order.cohort(3)] as Array[Cohort]), "one on the ground can fight alone")
	check(gs.load_problem(gs.order.cohort(3), ship) != "" and not gs.are_together(gs.order.cohort(2), gs.order.cohort(3)), "but can't leave")
	check(gs.move_ship(ship, "halveth") > 0, "the ship can")
	gs.sector.get_world("kessaly").fleet.clear()
	check(gs.siege_problem("kessaly") == "", "a clear orbit lets everyone in")


func test_a_threat_over_ships_at_home_asks() -> void:
	var gs := make_state("Full Charter (easy)")
	var home := gs.sector.get_world("halveth")
	home.threat_kind = World.THREAT_VASHARI
	home.threat = 15.0
	gs._gather_fleet(home)
	check(gs.next_pending_orbit() == "halveth", "ships in orbit are asked to fight")
	check(gs.dock_problem(gs.order.ships[0]) != "", "and the yard is closed to them")


func test_the_field_is_the_same_all_month_and_harmless_to_look_at() -> void:
	var gs := arrived_state()
	var state := gs.rng.state
	var a := gs.prepare_orbit("kessaly")
	var b := gs.prepare_orbit("kessaly")
	check(a.battle.to_dict() == b.battle.to_dict() and a.battle.rng.seed == b.battle.rng.seed, "the same map, ships and luck")
	var before := JSON.stringify(gs.to_dict())
	for i in 3:
		gs.try_orbit(i, "kessaly").run()
	check(JSON.stringify(gs.to_dict()) == before and gs.rng.state == state, "trial battles change nothing")
	check(a.battle.batteries.size() == 1, "Kessaly has one gun")
	check(a.battle.ships[0].troops == 4 and a.squads.size() == a.battle.ships[0].roster.size(), "the cohort aboard gives the boarders")


func test_a_forecast_runs_in_the_background() -> void:
	var gs := arrived_state()
	var f := Forecast.create(gs.try_orbit.bind("kessaly"), 4)
	for t in f.trials:
		t.wait()
	check(f.is_done() and f.done() == 4 and f.text() != "", "every trial ends")
	f.stop()
	var cut := Forecast.create(gs.try_orbit.bind("kessaly"), 4)
	cut.stop()
	check(cut.is_done(), "and can be cut short")


func test_winning_the_orbit_leads_to_the_siege() -> void:
	var gs := arrived_state()
	var ship: Ship = gs.order.ships[0]
	var o := gs.prepare_orbit("kessaly")
	var s: SpaceShip = o.ours.keys()[0]
	s.hull = roundi(s.max_hull() / 2.0)
	o.battle.start()
	for foe in o.foes:
		o.battle._lose(foe)
	var r := gs.resolve_orbit(o)
	check(r["victory"] and gs.sector.get_world("kessaly").fleet.is_empty(), "the fleet is gone")
	check(gs.next_pending_orbit() == "" and gs.next_pending_siege() == "kessaly", "the siege is next, in the same month")
	check(is_equal_approx(ship.condition, 0.5), "damage stays")
	var next := gs.sector.get_world("kessaly").threat
	gs._update_threats()
	check(gs.sector.get_world("kessaly").threat <= next, "ships in a clear orbit keep raiders from growing")


func test_retreating_ships_fall_back_where_they_came_from() -> void:
	var gs := arrived_state()
	var ship: Ship = gs.order.ships[0]
	var o := gs.prepare_orbit("kessaly")
	var s: SpaceShip = o.ours.keys()[0]
	var hurt: SpaceShip = o.foes.keys()[0]
	hurt.hull = 5
	o.battle.start()
	check(not o.battle.leave(s), "a ship can't leave from the middle of the map")
	s.cell = Vector2i(0, 3)
	check(o.battle.leave(s) and o.battle.winner() == Battle.TEAM_ENEMY, "but it can from the edge")
	var r := gs.resolve_orbit(o)
	check(not r["victory"] and ship.destination == ship.came_from and ship.came_from != "", "it falls back")
	check(gs.order.cohort(2).ship_id == ship.id, "with its cohort")
	check(gs.sector.get_world("kessaly").fleet.any(func(e): return e["hull"] == 5), "the enemy keeps its damage")
	check(gs.orbit_problem("kessaly") != "", "no second battle that month")


func test_losing_a_ship_strands_half_its_warriors() -> void:
	var gs := arrived_state()
	var ship: Ship = gs.order.ships[0]
	var c := gs.order.cohort(2)
	var before := c.strength()
	var o := gs.prepare_orbit("kessaly")
	o.battle.start()
	o.battle._lose(o.ours.keys()[0])
	var r := gs.resolve_orbit(o)
	check(not gs.order.ships.has(ship) and r["lost"] == [ship.name], "the ship is struck from the fleet")
	check(c.location == "kessaly" and not c.is_aboard(), "survivors come down on the world")
	check(r["landed"] == c.strength() and r["landed"] + r["perished"] == before, "everyone is accounted for")
	check(c.strength() > before / 5 and c.strength() < before * 4 / 5, "about half of them")
	check(gs.siege_problem("kessaly") == "", "and can fight on there")


func test_boarders_are_real_warriors() -> void:
	var gs := arrived_state()
	var c := gs.order.cohort(2)
	var before := c.strength()
	var o := gs.prepare_orbit("kessaly")
	var b := o.battle
	var s: SpaceShip = o.ours.keys()[0]
	var hulk: SpaceShip = o.foes.keys().filter(func(f): return f.type_id == "raider_hulk")[0]
	hulk.cell = s.cell + Vector2i(1, 0)
	hulk.shield = 0
	b.terrain.clear()
	b.start()
	var boarding := Boarding.create(b, s, hulk)
	check(boarding.squads.size() == s.roster.size() and boarding.deployed().size() == 4, "all squads can be picked, four can go")
	var out := boarding.squads.filter(func(u): return not boarding.is_deployed(u))
	check(boarding.deploy_cells(out[0]).is_empty(), "a fifth finds no place")
	boarding.hold_back(boarding.deployed()[0])
	check(not boarding.deploy_cells(out[0]).is_empty(), "until another stays behind")
	check(boarding.rearm(boarding.squads[0], "scout") == boarding.squads[0], "they carry what they were issued")
	boarding.begin()
	var dead: BattleUnit = boarding.deployed()[0]
	dead.hp = 0
	boarding.battle._kill(dead)
	for u in boarding.battle.team_units(Battle.TEAM_ENEMY):
		u.hp = 0
		boarding.battle._kill(u)
	boarding.settle()
	check(hulk.team == Battle.TEAM_PLAYER and hulk.roster.size() == 2, "the survivors hold the prize")
	check(s.troops == 4, "others take the boats next")
	check(c.strength() == before, "nothing is settled before the battle ends")
	for foe in o.foes:
		if foe.team == Battle.TEAM_ENEMY:
			b._lose(foe)
	var credits := gs.order.credits
	var r := gs.resolve_orbit(o)
	check(r["dead"] + r["wounded"] == boarding.members[dead].fallen.size() and r["dead"] + r["wounded"] > 0, "the fallen are dead or wounded")
	check(c.strength() == before - r["dead"], "and the dead leave the rolls")
	check(r["prizes"] == 1 and r["bounty"] == SpaceData.load_default().bounty(hulk.type_id) and gs.order.credits == credits + 250, "the Navy pays for the prize")


func test_boarders_on_a_prize_outlive_their_ship() -> void:
	var gs := arrived_state()
	var o := gs.prepare_orbit("kessaly")
	var s: SpaceShip = o.ours.keys()[0]
	var prize: SpaceShip = o.foes.keys()[0]
	var q: ShipSquad = s.roster.pop_front()
	prize.team = Battle.TEAM_PLAYER
	prize.roster.append(q)
	o.battle.start()
	o.battle._lose(s)
	gs.resolve_orbit(o)
	check(q.warriors.all(func(w): return q.cohort.warriors.has(w)), "they are safe on the ship they took")


func test_ships_are_repaired_at_home() -> void:
	var gs := make_state("Full Charter (easy)")
	var ship: Ship = gs.order.ships[0]
	check(gs.repair_problem(ship) != "", "a sound ship needs no repairs")
	ship.condition = 0.5
	var cost := gs.repair_cost(ship)
	var before := gs.order.materiel
	check(gs.repair_ship(ship) and gs.order.materiel == before - cost["materiel"] and cost["materiel"] > 0, "repairs cost materiel")
	for i in cost["months"]:
		gs._advance_shipyard()
	check(gs.order.ships.has(ship) and ship.condition == 1.0 and not ship.repairing, "and it returns sound")
	ship.location = "vey"
	ship.condition = 0.5
	check(gs.repair_problem(ship) != "", "only at home")


func test_the_levy_fights_on_its_own() -> void:
	var gs := make_state("Full Charter (easy)")
	var home := gs.sector.get_world("halveth")
	gs.order.ships.clear()
	home.threat_kind = World.THREAT_RAIDERS
	home.threat = 12.0
	gs._gather_fleet(home)
	check(home.batteries() == 3 and gs.sector.get_world("vey").batteries() == 0, "big worlds have guns")
	for c in gs.order.cohorts:
		c.location = "vey"
	for i in 24:
		gs._update_threats()
	check(not home.has_threat(), "a big world puts out a small fire")
	home.levy_strength = 0.1
	check(home.batteries() == 0, "guns fall silent with the garrison")
	var ostra := gs.sector.get_world("ostra")
	check(ostra.levy_strength < 1.0, "a siege wears the garrison down")


func test_autoresolved_sieges_are_settled() -> void:
	var gs := siege_state(12.0)
	gs.end_turn()
	var siege := gs.prepare_siege("kessaly")
	var a := AutoBattle.for_siege(siege)
	a.run()
	check(a.finished and a.is_over(), "the AI fights it out")
	var r := gs.resolve_siege(siege)
	check(r["victory"] == a.is_won(), "and the campaign takes the result")
