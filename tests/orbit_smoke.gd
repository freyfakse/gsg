extends SceneTree
## Meets enemy fleets through the UI: fights one ship by ship, retreats from
## another, and has the AI resolve an orbit and the siege after it.
## Run: godot --headless --path . -s tests/orbit_smoke.gd

var _failed := false


func _initialize() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	BattleAnimator.enabled = false
	var settings := CampaignSettings.new()
	settings.apply_preset("Full Charter (easy)")
	settings.rng_seed = 7
	main._start_campaign(settings)
	await process_frame
	var gs: GameState = main.state
	gs.navy.squadrons.clear()  # the order is on its own at first
	gs.order.cast.people.clear()  # and nobody sends letters
	var game: GameScreen = main._game
	var world := gs.sector.get_world("kessaly")
	world.threat_kind = World.THREAT_RAIDERS
	world.threat = 20.0
	gs._gather_fleet(world)
	var ship: Ship = gs.order.ships[0]
	gs.load_cohort(gs.order.cohort(2), ship)
	gs.move_ship(ship, "kessaly")
	game._end_month()
	await process_frame
	check(game.is_asking() and not game.is_in_battle(), "arriving under an enemy fleet asks first")

	# Retreat.
	game._prompt._choices.get_child(0).pressed.emit()
	await process_frame
	var screen: OrbitScreen = game._orbit_screen
	check(screen != null and screen.battle.started, "the battle opens")
	check(screen._notes_on(screen.orbit.foes.keys()[0]).contains("100 credits"), "a raider cutter has a bounty on it")
	game._end_month()
	check(gs.month_index == 1, "months don't pass during it")
	var s: SpaceShip = screen.orbit.ours.keys()[0]
	s.cell = Vector2i(0, 8)
	screen._select(s)
	check(screen._board_box.get_child_count() > 0, "a ship at the edge can leave")
	screen._leave(s)
	await process_frame
	check(screen._resolved and ship.is_travelling(), "the ship falls back")
	screen._return_button.pressed.emit()
	await process_frame
	check(not game.is_in_battle() and not game.is_asking(), "and the campaign goes on")

	# Back again, played by the AI on the battle screen.
	game._end_month()
	check(ship.location == "halveth", "it reaches the world it came from")
	gs.move_ship(ship, "kessaly")
	for i in 3:
		game._end_month()
		await process_frame
		if game.is_asking():
			break
	check(game.is_asking(), "it can come back")
	game._prompt._choices.get_child(0).pressed.emit()
	await process_frame
	screen = game._orbit_screen
	screen._player_ai.button_pressed = true
	screen._ai_timer.wait_time = 0.005
	screen._start_ai_turn()
	for i in 4000:
		if screen._resolved:
			break
		await create_timer(0.005).timeout
	check(screen._resolved, "the battle is fought to a finish")
	var won := not world.is_contested()
	screen._return_button.pressed.emit()
	await process_frame
	check(won and game.is_asking(), "a win leads on to the siege")
	game.close_prompt()

	# Autoresolve, first the orbit and then the siege.
	world.threat = 25.0
	world.fleet_level = 0
	gs._gather_fleet(world)
	world.fleet = world.fleet.slice(0, 1)
	world.fleet[0]["hull"] = 10
	world.last_orbit_month = -1
	game._ask_about_orbit("kessaly")
	await create_timer(0.3).timeout
	for i in 2:
		check(game.is_asking(), "there is a choice")
		game._prompt._choices.get_child(1).pressed.emit()
		for n in 6000:
			await process_frame
			if game._auto == null:
				break
		check(game._auto == null and game.is_asking(), "the AI fights it, and reports")
		game._prompt._choices.get_child(0).pressed.emit()
		await process_frame
	check(not world.is_contested() and world.last_battle_month == gs.month_index, "both results reach the campaign")
	game.close_prompt()

	# Cohorts left on the ground under an enemy fleet can still fight the siege.
	var stranded := gs.order.cohort(3)
	stranded.ship_id = 0
	stranded.location = "kessaly"
	world.threat_kind = World.THREAT_RAIDERS
	world.threat = 30.0
	world.fleet_level = 0
	gs._gather_fleet(world)
	world.last_battle_month = -1
	check(world.is_contested(), "the enemy holds the orbit again")
	game._ask_about_siege("kessaly")
	await create_timer(0.5).timeout
	check(game.is_asking(), "the siege can be fought from the world's card")
	game._prompt._choices.get_child(0).pressed.emit()
	await process_frame
	check(game._siege_screen != null, "and the cohort deploys")
	if game._siege_screen:
		game._siege_screen._begin()
		game._close_siege()
	game.close_prompt()

	# Beside a squadron of the Navy, which the player commands too.
	gs.navy = Navy.create(gs)
	var squadron: Squadron = gs.navy.squadrons[0]
	squadron.location = "kessaly"
	squadron.next_stop = ""
	ship.location = "kessaly"
	world.last_orbit_month = -1
	game._ask_about_orbit("kessaly")
	check(game.is_asking(), "there is a fleet to fight together")
	game._prompt._choices.get_child(0).pressed.emit()
	await process_frame
	screen = game._orbit_screen
	var ally: SpaceShip = screen.orbit.navy.keys()[0]
	screen._select(ally)
	check(not screen._view.moves.is_empty(), "the Navy's ships take orders")
	BattleAnimator.enabled = false
	var to: Vector2i = screen._view.move_cells.keys().filter(func(at): return at != ally.cell)[0]
	screen._view.planned_facing = screen._view.move_cells[to][0]
	screen._play_click(to, MOUSE_BUTTON_RIGHT)
	check(ally.cell == to and ally.has_moved, "and go where they are sent")
	var frigate: SpaceShip = screen.orbit.navy.keys()[2]
	frigate.cell = Vector2i(0, 15)
	screen._select(frigate)
	check(screen._board_box.get_child_count() == 1, "they can leave the battle")
	screen._ai_timer.wait_time = 0.005
	screen._end_turn()
	check(screen.battle.turn_team == Battle.TEAM_ENEMY, "ending the turn leaves them as they are")
	for i in 2000:
		if screen.battle.round_number > 1 or screen._resolved:
			break
		await create_timer(0.005).timeout
	check(screen.battle.round_number == 2 or screen._resolved, "and then the enemy does")
	screen._player_ai.button_pressed = true
	screen._start_ai_turn()
	for i in 4000:
		if screen._resolved:
			break
		await create_timer(0.005).timeout
	check(screen._resolved, "it is fought to a finish")
	screen._return_button.pressed.emit()
	await process_frame
	game.close_prompt()
	BattleAnimator.enabled = true

	# The map and the pages that show the Navy.
	game._open("Fleet")
	game._fleet_tab = 2
	gs.end_turn()
	await process_frame
	game._fleet_tab = 0
	game._open("Fleet")
	if not gs.order.ships.has(ship):
		ship = gs.order.ships[0]
	ship.condition = 0.5
	game._open("Fleet")
	game._select_ship(ship.id)
	await process_frame
	if not _failed:
		print("Orbit smoke OK: %s" % gs.chronicle[-1])
	main._show_setup()
	await process_frame
	quit(1 if _failed else 0)


func check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		printerr("FAIL: " + message)
