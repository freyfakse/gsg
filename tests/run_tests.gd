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
	check(gs.order.ships.size() == gs.order.cohorts.size(), "a new cohort comes with its own ship")


func test_ships_have_limited_room() -> void:
	var gs := make_state("Full Charter (easy)")
	var ship: Ship = gs.order.ships[0]
	check(gs.load_cohort(gs.order.cohort(1), ship), "the First Cohort fills a ship")
	check(not gs.load_cohort(gs.order.cohort(2), ship), "nothing else fits beside it")
	var other: Ship = gs.order.ships[1]
	check(gs.load_cohort(gs.order.cohort(2), other) and gs.load_cohort(gs.order.cohort(3), other), "two regular cohorts share a ship")


func test_embarked_cohorts_do_not_fight() -> void:
	var gs := make_state("Full Charter (easy)")
	var home := gs.sector.get_world("halveth")
	home.threat_kind = World.THREAT_RAIDERS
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


func test_opinions_survive_saving() -> void:
	var gs := make_state("Rebuilding (normal)")
	gs.order.change_opinion(Factions.TECHGUILDS, -17.0)
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(is_equal_approx(copy.order.opinions[Factions.TECHGUILDS], 33.0), "a save keeps faction opinions")
