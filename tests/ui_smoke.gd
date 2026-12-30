extends SceneTree
## Builds the UI headless, opens every page, plays a few months, and saves and
## loads through the Escape menu, to catch script errors.
## Run: godot --headless --path . -s tests/ui_smoke.gd


func _initialize() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var settings := CampaignSettings.new()
	settings.apply_preset("Rebuilding (normal)")
	settings.rng_seed = 7
	main._start_campaign(settings)
	await process_frame
	var game: GameScreen = main._game
	for page in GameScreen.PAGES:
		game._open(page)
		await process_frame
	var cast: Cast = main.state.order.cast
	for c in cast.people:
		c.debts = 1
		game._diplomacy_page.open_person(c.id)
	await process_frame
	game._diplomacy_page.open_person(0)
	for kind in ["shun", "materiel", "relieve"]:
		var letter := cast.make_request(main.state, cast.person(1), kind)
		game._prompt_battles()
		check(game.is_asking() and letter["shown"], "a letter is put before the player")
		await process_frame
		game._prompt._choices.get_child(0).pressed.emit()
		check(letter["accepted"], "who can give their word")
		await process_frame
	game._diplomacy_page.open_person(1)
	await process_frame
	game._open("Fleet")
	var refit: Ship = main.state.order.ships[-1]
	main.state.order.credits += 5000
	main.state.order.materiel += 500
	game._fleet_tab = 1
	game._new_design.append(Ship.DROP_PODS)
	game._refresh()
	game._order_ship()
	check(main.state.order.shipyard[0].drop_pods() == 3, "the Fleet page builds the ship as designed")
	game._fleet_tab = 0
	game._select_ship(refit.id)
	game._start_refit(refit)
	game._refit_design.append(Ship.TORPEDO_TUBES)
	game._refresh()
	game._commit_refit(refit)
	check(main.state.order.shipyard.has(refit), "and sends ships to be refitted")
	var spare: Ship = main.state.order.ships[-1]
	if main.state.order.ships.size() > 1:
		game._ask_decommission(spare)
		check(game.close_prompt() and main.state.order.ships.has(spare), "backing out keeps the ship")
	game._open("Army")
	game._select_cohort(5)
	game._army_page._open_tab(1)
	await process_frame
	game._army_page._ask_dissolve(main.state.order.cohort(5))
	game._prompt._choices.get_child(0).pressed.emit()
	check(main.state.order.cohort(5) == null and not game.is_asking(), "a cohort can be dissolved from the Army page")
	await process_frame
	game.close_page()
	game._select_ship(main.state.order.ships[0].id)
	main.state.load_cohort(main.state.order.cohort(2), main.state.order.ships[0])
	game._map.selected_world = "kessaly"
	game._refresh()
	game._order_move("kessaly")
	check(main.state.order.ships[0].destination == "kessaly", "a right-click sends the selected ship")
	game._order_move("durn")
	check(main.state.order.ships[0].destination == "durn", "and another changes its course")
	game._order_move("kessaly")
	game._select_cohort(3)
	game._order_move("vey")
	game._open("Army")
	for i in 24:
		main.state.end_turn()
		await process_frame
	check(game.close_page(), "Esc closes an open page first")
	main._open_menu()
	await process_frame
	var path := SaveSystem.save(main.state, "UI smoke test")
	main._menu.show_load()
	main._show_game(SaveSystem.load_game(path))
	await process_frame
	await process_frame
	check(CombatData.order_colour == main.state.order.colour, "battles use the order's colours after loading too")
	DirAccess.remove_absolute(path)
	print("UI smoke OK: %s, %d warriors, %d chronicle entries" % [
		main.state.date_string(), main.state.order.total_warriors(), main.state.chronicle.size()])
	quit(0)


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		quit(1)
