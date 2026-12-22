extends SceneTree
## Builds the UI headless, opens every page, plays a few months, and saves and
## loads through the Escape menu, to catch script errors.
## Run: godot --headless --path . -s tests/ui_smoke.gd


func _initialize() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var settings := CampaignSettings.new()
	settings.rng_seed = 7
	main._start_campaign(settings)
	await process_frame
	var game: GameScreen = main._game
	for page in GameScreen.PAGES:
		game._open(page)
		await process_frame
	game._open("Fleet")
	var refit: Ship = main.state.order.ships[-1]
	main.state.order.credits += 5000
	main.state.order.materiel += 500
	game._ship_design.append(Ship.DROP_PODS)
	game._refresh()
	game._commit_design(null)
	check(main.state.order.shipyard[0].drop_pods() == 3, "the Fleet page builds the ship as designed")
	game._select_ship(refit.id)
	game._start_design(refit)
	game._ship_design.append(Ship.TORPEDO_TUBES)
	game._refresh()
	game._commit_design(refit)
	check(main.state.order.shipyard.has(refit), "and sends ships to be refitted")
	game._select_ship(main.state.order.ships[0].id)
	main.state.load_cohort(main.state.order.cohort(2), main.state.order.ships[0])
	game._map.selected_world = "kessaly"
	game._refresh()
	game._order_move("kessaly")
	check(main.state.order.ships[0].destination == "kessaly", "a right-click sends the selected ship")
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
	DirAccess.remove_absolute(path)
	print("UI smoke OK: %s, %d warriors, %d chronicle entries" % [
		main.state.date_string(), main.state.order.total_warriors(), main.state.chronicle.size()])
	quit(0)


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		quit(1)
