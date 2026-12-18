extends SceneTree
## Builds the UI headless and plays a few months, to catch script errors.
## Run: godot --headless --path . -s tests/ui_smoke.gd


func _initialize() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var settings := CampaignSettings.new()
	settings.rng_seed = 7
	main._start_campaign(settings)
	await process_frame
	await process_frame
	var game: GameScreen = main.get_child(main.get_child_count() - 1)
	game._on_world_selected("kessaly")
	game._map.selected_world = "kessaly"
	game._on_cohort_selected(1)
	game._on_send()
	for i in 24:
		game._on_end_turn()
		await process_frame
	print("UI smoke OK: %s, %d warriors, %d chronicle entries" % [
		main.state.date_string(), main.state.order.total_warriors(), main.state.chronicle.size()])
	quit(0)
