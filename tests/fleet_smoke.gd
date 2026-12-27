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
	box._loadout.assign(FleetSandbox.LOADOUTS["Torpedo tubes"])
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

	# A boarding, played out on the enemy's decks.
	box._load_preset("Empty space")
	var s := box.battle.add_ship("cruiser", Vector2i(5, 5))
	var foe := box.battle.add_ship("raider_cutter", Vector2i(7, 5))
	box.battle.add_ship("raider_cutter", Vector2i(18, 14))
	box._player_ai.button_pressed = false
	box._toggle_battle()
	box._on_cell_pressed(Vector2i(5, 5), MOUSE_BUTTON_LEFT)
	check(box._view.boardable.has(foe), "a ship without shields can be boarded")
	box._board(s, foe)
	var decks := box._boarding
	await process_frame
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
