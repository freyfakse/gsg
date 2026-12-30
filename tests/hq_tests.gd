extends SceneTree
## Headless tests for founding an order and building its headquarters, and a
## walk through the HQ page.
## Run: godot --headless --path . -s tests/hq_tests.gd

var _failures := 0
var _checks := 0


func _initialize() -> void:
	for method in get_method_list():
		var n: String = method["name"]
		if n.begins_with("test_"):
			await call(n)
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func found(fleet := false, founding := CampaignSettings.Founding.MODEST) -> GameState:
	var s := CampaignSettings.new()
	s.base = CampaignSettings.Base.FLEET if fleet else CampaignSettings.Base.HOMEWORLD
	s.founding = founding
	s.rng_seed = 5
	return GameState.new_campaign(s)


func rich(fleet := false) -> GameState:
	var gs := found(fleet)
	gs.order.credits = 20000
	gs.order.materiel = 5000
	return gs


func months(gs: GameState, n: int) -> void:
	for i in n:
		gs.end_turn()


func copy_of(gs: GameState) -> GameState:
	return GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))


func test_a_new_order_is_small() -> void:
	for fleet in [false, true]:
		var gs := found(fleet)
		var o := gs.order
		check(o.total_warriors() == 40 and o.cohorts.size() == 1 and o.cohort(1) == null, "one cohort of 40, and no First Cohort")
		check(o.ships.size() == 1 and o.ships[0].hull == Ship.FRIGATE, "one frigate")
		check(o.cohorts[0].is_aboard() == fleet, "a fleet-based order starts embarked")
		check(o.hq.has_room(Hq.HALL) and o.hq.has_room(Hq.QUARTERS) and not o.hq.has_room(Hq.BONDING), "a hall and quarters, and nothing else")
		check(gs.monthly_income() > 0, "it can pay its way")
	var sizes := [0, 1, 2].map(func(f): return found(false, f).order.total_warriors())
	check(sizes == [50, 40, 30], "the founding sets its size")
	var s := CampaignSettings.new()
	s.home_world = "ostra"
	check(not GameState.new_campaign(s).sector.get_world("ostra").has_threat(), "nobody founds an order under siege")


func test_rooms_unlock_what_they_do() -> void:
	var gs := rich()
	for i in 10:
		gs.order.candidates.append(gs.make_warrior(Warrior.Role.LINE, "halveth", 200))
	check(gs.bond_candidates(5) == 0 and gs.order.candidates.size() == 10, "nobody is bonded without a chamber")
	check(gs.build_ship([], Ship.FRIGATE) == null, "no ship is built without a yard")
	check(gs.hq_build(0, 1, 0, Hq.BONDING) and gs.hq_build(0, 4, 0, Hq.TRAINING), "two crews start two rooms")
	check(gs.order.credits == 20000 - 250 - 150, "which cost what they say")
	check(gs.hq_clear_problem(0, 0, 0) == "Every work crew is busy.", "a third job has to wait")
	months(gs, 2)
	check(gs.order.hq.has_room(Hq.TRAINING) and not gs.order.hq.has_room(Hq.BONDING), "each takes its own time")
	months(gs, 1)
	gs.order.vael_cultures = 20
	var before := gs.order.candidates.size()
	gs.bond_candidates(20)
	check(before - gs.order.candidates.size() == 3, "a chamber bonds three a month")
	gs.bond_candidates(20)
	check(before - gs.order.candidates.size() == 3, "and no more by asking twice")
	gs.end_turn()
	check(gs.bonding_room() == 3, "next month it bonds again")
	while gs.order.novices.size() < 15:
		gs.order.novices.append({"warrior": gs.make_warrior(Warrior.Role.LINE, "halveth", 200), "months_left": 9})
	check(gs.bond_problem() == "The training grounds are full.", "beside quarters a training ground has 15 places")


func test_digging_reaches_ever_deeper() -> void:
	var gs := rich()
	var hq := gs.order.hq
	check(not gs.hq_clear(0, 0, 1), "rock away from any open space can't be reached")
	check(gs.hq_clear(0, 2, 1), "rock below the hall can")
	months(gs, 1)
	check(hq.slot(0, 2, 1)["state"] == Hq.OPEN and hq.rows(0)[-1] == 2, "and more lies below it")
	var costs := range(1, 5).map(func(row): return hq.clear_cost(2, row)["credits"])
	check(costs == [80, 110, 140, 170], "deeper is dearer")
	for row in range(2, 9):
		check(gs.hq_clear(0, 2, row), "row %d can be dug" % row)
		months(gs, 5)
	check(hq.rows(0)[-1] == 9, "there is always another row")
	check(hq.room_upkeep(6, Hq.FORGE, 1) == hq.room_upkeep(0, Hq.FORGE, 1) + 6, "deep rooms cost more to keep")


func test_towers_and_cities() -> void:
	var gs := rich()
	var hq := gs.order.hq
	check(gs.hq_clear_problem(0, 2, -2) != "" and gs.hq_clear_problem(0, 0, -1) == "There is nothing under it to build on.", "nothing floats")
	for storey in range(1, 5):
		check(gs.hq_clear(0, 2, -storey), "storey %d goes on top of the last" % storey)
		months(gs, 3)
	check(hq.rows(0)[0] == -5, "there is always more sky")
	check(hq.clear_cost(2, -4)["materiel"] == 55 and hq.clear_cost(2, -1)["materiel"] == 25, "higher takes more materiel")
	check(hq.room_upkeep(-4, Hq.FORGE, 1) == hq.room_upkeep(0, Hq.FORGE, 1), "but no more to keep")
	for out in range(0, -4, -1):
		check(gs.hq_clear(0, out, 0) and gs.hq_clear(0, 5 - out, 0), "the city spreads both ways")
		months(gs, 1)
	check(hq.columns(0)[0] == -4 and hq.columns(0)[-1] == 9, "with always more ground around it")
	check(hq.clear_cost(-3, 0)["credits"] == 120 and hq.clear_cost(8, 0)["credits"] == 120, "further out is dearer")
	check(hq.slot(0, 2, 0)["room"] == Hq.HALL and hq.slot(0, 3, 0)["room"] == Hq.QUARTERS, "rooms stay where they are as it grows")
	check(gs.hq_build(0, -3, 0, Hq.FORGE) and gs.hq_build(0, 2, -4, Hq.VAULT), "rooms can go anywhere that is open")
	months(gs, 4)
	check(hq.has_room(Hq.FORGE) and hq.has_room(Hq.VAULT), "and work there")
	check(gs.hq_clear(0, -3, 1), "a cellar can go under any part of it")
	check(copy_of(gs).order.hq.to_dict() == hq.to_dict(), "a save keeps its shape")


func test_saves_from_when_there_was_only_rock() -> void:
	var gs := rich()
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	var s: Dictionary = d["order"]["hq"]["sections"][0]
	# Rows were counted from just under the ground.
	s["slots"] = s["slots"].slice(6)
	s["rows"] = 2.0
	s.erase("left")
	s.erase("top")
	var hq := GameState.from_dict(d).order.hq
	check(hq.slot(0, 2, 1)["room"] == Hq.HALL, "the hall stays under the ground")
	check(hq.clear_problem(0, 2, 0) == "" and hq.clear_problem(0, 2, 2) == "", "and can be built on or dug under")


func test_neighbours_help() -> void:
	var gs := rich()
	var hq := gs.order.hq
	hq._put(0, 0, 0, Hq.VAULT, 1)
	check(hq.output(Hq.VAULT) == 6, "a vault alone")
	hq._put(0, 1, 0, Hq.BONDING, 1)
	check(hq.output(Hq.VAULT) == 8, "is helped by a chamber beside it")
	hq._put(0, 0, 1, Hq.BONDING, 1)
	check(hq.output(Hq.VAULT) == 10, "and by one below")
	hq._put(0, 1, 1, Hq.VAULT, 2)
	check(hq.output(Hq.VAULT) == 10 + 12 + 4, "levels count, help does not grow with them")
	var before := gs.order.materiel
	hq._put(0, 5, 0, Hq.FORGE, 1)
	var made := gs.monthly_materiel()
	gs.end_turn()
	check(gs.order.materiel == before + made, "forges make materiel")


func test_upgrades_keep_a_room_running() -> void:
	var gs := rich()
	check(gs.hq_upgrade(0, 3, 0), "quarters can be upgraded")
	gs.end_turn()
	check(gs.order.hq.output(Hq.QUARTERS) == 60, "they stay in use meanwhile")
	check(not gs.hq_remove(0, 3, 0), "and can't be torn out")
	months(gs, 3)
	check(gs.order.hq.output(Hq.QUARTERS) == 120 and gs.raise_cohort() != null, "then there are berths for a second cohort")
	check(gs.order.cohorts.map(func(c): return c.number) == [2, 3], "which is the 3rd")
	check(gs.raise_cohort() == null, "but not for another")
	check(not gs.hq_remove(0, 3, 0), "quarters in use stay")
	check(not gs.hq_remove(0, 2, 0), "and so does the hall")
	gs.hq_upgrade(0, 2, 0)
	months(gs, 5)
	check(gs.order.hq.free_crews() == 4, "a better hall has more crews")


func test_the_first_cohort_is_earned() -> void:
	var gs := rich()
	gs.order.hq._put(0, 1, 0, Hq.QUARTERS, 3)
	check(not gs.found_first_cohort(), "a new order has too few veterans")
	for w in gs.order.cohorts[0].warriors:
		w.kills = Warrior.VETERAN_KILLS
	var total := gs.order.total_warriors()
	check(gs.found_first_cohort(), "battle makes more of them")
	check(gs.order.cohorts[0].number == 1 and gs.order.cohort(1).strength() >= 20 and gs.order.total_warriors() == total, "they move into the First Cohort")
	check(gs.order.cohort(1).warriors.all(func(w): return w.is_veteran()), "all of them veterans")


func test_a_hearthship_grows_by_docking_hulls() -> void:
	var gs := rich(true)
	var hq := gs.order.hq
	check(hq.sections[0]["cols"] * hq.sections[0]["rows"] == 10, "a hearthship has ten slots")
	check(gs.hq_clear(0, 2, 1), "wrecks are cleared")
	months(gs, 2)
	check(hq.sections[0]["rows"] == 2, "but nothing lies beyond them")
	var upkeep := hq.upkeep()
	check(gs.hq_dock("derelict") and hq.sections.size() == 2, "a freighter is on its way")
	check(not gs.hq_build(1, 0, 0, Hq.FORGE), "nothing is built aboard before it docks")
	months(gs, 2)
	check(hq.sections[1]["arrives"] == 0 and hq.upkeep() == upkeep + Hq.HULL_UPKEEP, "it docks, and costs upkeep")
	check(hq.sections[1]["name"] != "" and hq.sections[1]["name"] != hq.sections[0]["name"], "under a name of its own")
	check(gs.hq_build(1, 0, 0, Hq.FORGE) and gs.hq_clear(1, 2, 0), "then there is work to do aboard")
	check(hq.hull_cost("new")["credits"] == 1000, "the next hull is dearer")
	check(not found().hq_dock("new"), "a world-based order can't dock any")
	# Rooms don't help across hulls.
	hq._put(0, 0, 1, Hq.VAULT, 1)
	hq._put(1, 0, 0, Hq.BONDING, 1)
	check(hq.room_output(0, 0, 1, Hq.VAULT, 1) == 6, "rooms only help in their own hull")


func test_fleet_cohorts_come_with_a_ship() -> void:
	var gs := rich(true)
	gs.order.hq._put(0, 1, 0, Hq.QUARTERS, 1)
	check(gs.raise_cohort() == null, "which takes a shipyard")
	gs.order.hq._put(0, 4, 0, Hq.SHIPYARD, 1)
	check(gs.raise_cohort() != null and gs.order.shipyard[0].hull == Ship.FRIGATE, "a frigate is laid down")
	check(gs.build_problem([], Ship.FRIGATE) == "Every shipyard is busy.", "and fills the yard")


func test_infirmaries_heal() -> void:
	var gs := rich()
	gs.order.hq._put(0, 0, 0, Hq.INFIRMARY, 1)
	var c := gs.order.cohorts[0]
	for i in 10:
		c.warriors[i].wounded_months = 6
	gs._age_and_heal()
	var left := c.warriors.slice(0, 10).map(func(w): return w.wounded_months)
	check(left.count(4) == 8 and left.count(5) == 2, "eight beds make eight heal twice as fast")


func test_saving() -> void:
	var gs := rich(true)
	gs.hq_build(0, 1, 0, Hq.BONDING)
	gs.hq_dock("new")
	months(gs, 2)
	var copy := copy_of(gs)
	check(copy.order.hq.to_dict() == gs.order.hq.to_dict(), "a save keeps the headquarters")
	check(copy.danger == gs.danger and copy.opening == gs.opening, "and the settings")
	months(gs, 12)
	months(copy, 12)
	check(copy.chronicle == gs.chronicle, "and it plays on the same")

	var s := CampaignSettings.new()
	s.apply_preset("Full Charter (easy)")
	s.rng_seed = 5
	var old := GameState.new_campaign(s)
	old.order.cohorts.append(Cohort.create(11, "halveth"))
	old.order.cohorts.append(Cohort.create(12, "halveth"))
	var d: Dictionary = JSON.parse_string(JSON.stringify(old.to_dict()))
	d["order"].erase("hq")
	d.erase("danger")
	d.erase("opening")
	var loaded := GameState.from_dict(d)
	check(loaded.order.hq.output(Hq.QUARTERS) >= loaded.order.berths_needed(), "older saves get quarters for every cohort")
	check(Hq.ROOMS.keys().all(func(room): return loaded.order.hq.has_room(room)), "and every kind of room")
	check(not loaded.opening, "and no opening letter")


func test_the_hq_page() -> void:
	for fleet in [false, true]:
		var main: Control = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await process_frame
		var settings := CampaignSettings.new()
		settings.rng_seed = 5
		settings.base = CampaignSettings.Base.FLEET if fleet else CampaignSettings.Base.HOMEWORLD
		main._start_campaign(settings)
		await process_frame
		var game: GameScreen = main._game
		var gs: GameState = main.state
		check(game.is_asking(), "a campaign opens with the Charter")
		check(game.close_prompt() and game.open_page == "HQ" and not gs.opening, "and leads to the headquarters")
		await process_frame
		check(game._hq_page.first_steps().size() == 6, "which say what to do first")
		gs.order.credits = 9000
		gs.order.materiel = 900
		var view: HqView = find(game._page_body, func(n): return n is HqView)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = view.slot_rect(Vector3i(0, 1, 0)).get_center()
		view._gui_input(click)
		await process_frame
		check(game._hq_page.selected == Vector3i(0, 1, 0), "a click selects a slot")
		var build: Button = find(game._page_body, func(n): return n is Button and n.text == "Build")
		build.pressed.emit()
		await process_frame
		check(gs.order.hq.jobs() == 1, "a button builds a room there")
		for at in [Vector3i(0, 0, 0), Vector3i(0, 2, 0), Vector3i(0, 3, 0), Vector3i(0, 1, 0), HqView.NOWHERE]:
			game._hq_page._pick(at)
			await process_frame
		if fleet:
			game._hq_page._ask_dock()
			game._prompt._choices.get_child(0).pressed.emit()
			await process_frame
			check(gs.order.hq.sections.size() == 2, "hulls are docked from here")
		for i in 14:
			gs.end_turn()
			await process_frame
		for page in GameScreen.PAGES:
			game._open(page)
			await process_frame
		main.queue_free()
		await process_frame


func find(from: Node, wanted: Callable) -> Node:
	for child in from.get_children():
		if wanted.call(child):
			return child
		var deeper := find(child, wanted)
		if deeper:
			return deeper
	return null
