extends SceneTree
## Sends a cohort to a besieged world through the UI, deploys it, fights the
## battle with the AI on both sides, and returns to the campaign.
## Run: godot --headless --path . -s tests/siege_smoke.gd

var _failed := false


func _initialize() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var settings := CampaignSettings.new()
	settings.apply_preset("Full Charter (easy)")
	settings.rng_seed = 7
	main._start_campaign(settings)
	await process_frame
	var gs: GameState = main.state
	var game: GameScreen = main._game
	var world := gs.sector.get_world("kessaly")
	world.threat_kind = World.THREAT_RAIDERS
	world.threat = 30.0
	world.fleet_level = 4  # nobody holds the orbit
	var ship: Ship = gs.order.ships[0]
	ship.fittings = [Ship.DROP_PODS]
	gs.load_cohort(gs.order.cohort(2), ship)
	gs.move_ship(ship, "kessaly")
	game._end_month()
	await process_frame
	check(game.is_asking() and game._siege_screen == null, "arriving at a siege asks before deploying")
	var month_before := gs.month_index
	game._end_month()
	check(gs.month_index == month_before, "months don't pass while it asks")
	game._prompt._choices.get_child(0).pressed.emit()
	await process_frame
	var screen: SiegeScreen = game._siege_screen
	check(screen != null, "choosing to deploy opens the deployment dialogue")

	var levy: BattleUnit = null
	for u in screen.battle.units:
		if u.side == "levy":
			levy = u
	check(levy != null, "the Levy is on the field")
	var levy_cell := levy.cell
	screen._on_cell_pressed(levy_cell, MOUSE_BUTTON_LEFT)
	check(screen._picked == null, "clicking the Levy does not pick it up")
	screen._on_cell_pressed(Vector2i(0, 0), MOUSE_BUTTON_RIGHT)
	screen._on_cell_pressed(levy_cell, MOUSE_BUTTON_RIGHT)
	check(levy.cell == levy_cell and screen.battle.units.has(levy), "the Levy stays where it is")

	var squad: BattleUnit = screen.siege.squads[0]
	screen._on_cell_pressed(squad.cell, MOUSE_BUTTON_LEFT)
	check(screen._picked == squad, "clicking a squad picks it up")
	screen._on_cell_pressed(Vector2i(0, 0), MOUSE_BUTTON_RIGHT)
	check(squad.cell == Vector2i(0, 0), "clicking a free cell places it")
	screen._on_cell_pressed(squad.cell, MOUSE_BUTTON_LEFT)
	var drop: Vector2i = screen._view.drop_cells.keys()[-1]
	screen._on_cell_pressed(drop, MOUSE_BUTTON_RIGHT)
	check(squad.cell == drop and screen.siege.in_pod(squad), "clicking an amber cell sends it by drop pod")
	screen._on_cell_pressed(drop, MOUSE_BUTTON_RIGHT)
	check(not screen.siege.is_deployed(squad), "right-click holds it back")

	var month := gs.month_index
	game._end_month()
	check(gs.month_index == month, "months don't pass during a siege")
	screen._decline()
	await process_frame
	check(game._siege_screen == null, "declining closes the dialogue")
	game.open_siege("kessaly")
	screen = game._siege_screen
	main._open_menu()
	check(not screen.can_process(), "the Escape menu pauses the battle")
	main._close_menu()
	check(screen.can_process(), "closing it resumes")

	screen._begin()
	check(screen.battle.started, "the battle begins")
	screen._player_ai.button_pressed = true
	screen._animations.button_pressed = false
	screen._ai_timer.wait_time = 0.005
	screen._start_ai_turn()
	for i in 4000:
		if screen._resolved:
			break
		await create_timer(0.005).timeout
	check(screen._resolved, "the battle is fought to a finish")
	check(world.last_battle_month == gs.month_index, "the outcome reaches the campaign")
	check(world.is_besieged() == (screen.battle.winner() != Battle.TEAM_PLAYER), "winning lifts the siege")
	screen._return_button.pressed.emit()
	await process_frame
	check(game._siege_screen == null, "the player returns to the campaign")
	if not _failed:
		print("Siege smoke OK: %s" % gs.chronicle[-1])
	quit(1 if _failed else 0)


func check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		printerr("FAIL: " + message)
