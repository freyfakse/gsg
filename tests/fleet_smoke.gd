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
	print("Fleet smoke OK")
	quit(0)


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		quit(1)
