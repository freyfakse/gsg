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
	game._open("Army")
	game._map.selected_world = "kessaly"
	game._selected_cohort = 2
	game._send_selected_cohort()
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
