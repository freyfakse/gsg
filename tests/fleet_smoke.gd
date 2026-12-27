extends SceneTree
## Builds the fleet sandbox headless, edits a layout and fights it out, to catch
## script errors.
## Run: godot --headless --path . -s tests/fleet_smoke.gd


func _initialize() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._show_sandbox(FleetSandbox)
	await process_frame
	var box: FleetSandbox = main._sandbox
	for preset in SpacePresets.NAMES:
		box._load_preset(preset)
		await process_frame
	box._brush = "ship:capital"
	for i in 6:
		box._fit(Ship.DROP_PODS, 1)
	box._on_cell_pressed(Vector2i(3, 12), MOUSE_BUTTON_LEFT)
	check(box.battle.ship_at(Vector2i(3, 12)).pods() == 15, "a Commandery has room for five bays, 15 pods")
	box.battle.remove_ship(box.battle.ship_at(Vector2i(3, 12)))
	for i in 5:
		box._fit(Ship.DROP_PODS, -1)
	box._brush = "ship:cruiser"
	box._fit(Ship.TORPEDO_TUBES, 1)
	box._on_cell_pressed(Vector2i(5, 5), MOUSE_BUTTON_LEFT)
	box._brush = "ship:vashari_dart"
	box._on_cell_pressed(Vector2i(12, 5), MOUSE_BUTTON_LEFT)
	var ours := box.battle.ship_at(Vector2i(5, 5))
	check(ours.fittings == [Ship.TORPEDO_TUBES], "ships are placed with their fittings")

	box._toggle_battle()
	box._on_cell_pressed(Vector2i(5, 5), MOUSE_BUTTON_LEFT)
	box._view.hover = Vector2i(7, 5)
	box._view._plan_facing()
	box._on_wheel_turned(Vector2i(7, 5), 1)
	box._on_cell_pressed(Vector2i(7, 5), MOUSE_BUTTON_RIGHT)
	check(ours.cell == Vector2i(7, 5) and ours.facing == 1, "a right-click sends a ship, facing the way the wheel chose")
	await create_timer(0.5).timeout
	check(not box._view.animator.is_playing(), "its flight is shown")
	box._show_info()

	BattleAnimator.enabled = false
	box._player_ai.button_pressed = true
	box._ai_timer.wait_time = 0.01
	box._start_ai_turn()
	var frames := 0
	while box.battle.winner() == "" and frames < 3000:
		frames += 1
		await process_frame
	check(box.battle.winner() != "", "the AI plays the battle to its end")
	box._toggle_battle()
	check(box.battle.ship_at(Vector2i(5, 5)) != null and not box.battle.started, "and the layout comes back")

	# Ships that are done stay dark while others act, and spent guns lose their arcs.
	BattleAnimator.enabled = true
	box._load_preset("Empty space")
	var view := box._view
	var waiting := box.battle.add_ship("corvette", Vector2i(2, 2))
	var gunner := box.battle.add_ship("cruiser", Vector2i(5, 8))
	var prey := box.battle.add_ship("raider_hulk", Vector2i(6, 11))
	box.battle.start()
	box.battle.move_ship(waiting, Vector3i(4, 2, 0))
	view.animator.finish()
	check(view._is_spent(waiting), "a ship with nothing left to do is dark")
	box.battle.move_ship(gunner, Vector3i(6, 8, 0))
	check(view.animator.is_playing() and view._is_spent(waiting) and not view._is_spent(gunner), "and stays dark while another moves")
	view.animator.finish()
	box.battle.fire(gunner, prey)
	check(view.animator.is_playing() and view._is_spent(waiting), "or fires")
	view.animator.finish()
	var loaded := gunner.weapons.filter(func(w): return view._is_loaded(gunner, w)).map(func(w): return w["name"])
	check(loaded == ["Bow lance", "Port broadside"], "only guns that haven't fired show where they bear")
	BattleAnimator.enabled = false

	# A boarding, played out on the enemy's decks.
	box._load_preset("Empty space")
	var s := box.battle.add_ship("cruiser", Vector2i(5, 5))
	var foe := box.battle.add_ship("raider_cutter", Vector2i(7, 5))
	box.battle.add_ship("raider_cutter", Vector2i(18, 14))
	box._player_ai.button_pressed = false
	box._toggle_battle()
	box.battle.rng.seed = 1  # the boarders can lose with worse dice
	box._on_cell_pressed(Vector2i(5, 5), MOUSE_BUTTON_LEFT)
	check(box._view.boardable.has(foe), "a ship without shields can be boarded")
	box._board(s, foe)
	var decks := box._boarding
	await process_frame
	decks._pick(boarding_squad(decks))
	decks._setup_click(decks._picked.cell, MOUSE_BUTTON_RIGHT)
	check(decks.boarding.deployed().size() == 3, "a right-click holds a squad back")
	decks._weapon_choice(decks._picked).item_selected.emit(1)
	check(decks._picked.weapon_id != "", "special weapons are picked from the list")
	decks._rearm(decks._picked, "scout")
	decks._setup_click(Vector2i(0, 0), MOUSE_BUTTON_RIGHT)
	check(decks.boarding.deployed().size() == 4, "and sends the one picked")
	decks._begin()
	decks._player_ai.button_pressed = true
	decks._ai_timer.wait_time = 0.01
	decks._start_ai_turn()
	frames = 0
	while decks.battle.winner() == "" and frames < 3000:
		frames += 1
		await process_frame
	check(decks.battle.winner() == Battle.TEAM_PLAYER, "the boarders win")
	BattleAnimator.enabled = true
	decks._finish()
	await process_frame
	check(foe.team == Battle.TEAM_PLAYER and box._boarding == null, "and the ship is theirs")
	await create_timer(1.6).timeout
	check(not box._view.animator.is_playing(), "the capture is shown")
	print("Fleet smoke OK")
	quit(0)


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		quit(1)


func boarding_squad(decks: BoardingScreen) -> BattleUnit:
	return decks.boarding.squads[1]
