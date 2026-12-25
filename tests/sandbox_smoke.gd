extends SceneTree
## Opens the combat sandbox from the main menu headless, edits a layout,
## plays a few turns by hand and by AI, and returns to editing.
## Run: godot --headless --path . -s tests/sandbox_smoke.gd


func _initialize() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._show_sandbox(CombatSandbox)
	await process_frame
	var sb: CombatSandbox = main._sandbox
	check(sb != null and sb.battle != null, "the sandbox opens with a scenario")
	for preset in BattlePresets.NAMES:
		sb._load_preset(preset)
		await process_frame
	sb._load_preset("Raider defence")
	sb._random_terrain()
	sb._brush = "ruins"
	sb._paint(Vector2i(10, 7), MOUSE_BUTTON_LEFT)
	check(sb.battle.terrain_at(Vector2i(10, 7)) == "ruins", "painting terrain works")
	sb._brush = "unit:scout"
	sb._paint(Vector2i(10, 7), MOUSE_BUTTON_LEFT)
	check(sb.battle.unit_at(Vector2i(10, 7)) != null, "placing a unit works")
	sb._paint(Vector2i(10, 7), MOUSE_BUTTON_RIGHT)
	check(sb.battle.unit_at(Vector2i(10, 7)) == null, "right-click removes a unit")
	sb._width.value = 26
	sb._resize()
	check(sb.battle.width == 26, "the map resizes")
	sb._save_layout()
	sb._load_layout()
	var before: int = sb.battle.units.size()

	sb._toggle_battle()
	check(sb.battle.started, "the battle starts")
	var movers := sb.battle.team_units(Battle.TEAM_PLAYER).filter(func(u):
		return u.can_act_after_moving() and sb.battle.reachable(u).size() > 1)
	var mover: BattleUnit = movers[0]
	sb._play_click(mover.cell, MOUSE_BUTTON_LEFT)
	check(sb._view.selected == mover, "clicking a unit selects it")
	var from := mover.cell
	var free: Vector2i = sb._view.move_cells.keys().filter(func(c): return sb.battle.unit_at(c) == null)[0]
	sb._play_click(free, MOUSE_BUTTON_LEFT)
	check(not mover.has_moved and sb._view.selected == null, "left-click only selects")
	sb._play_click(from, MOUSE_BUTTON_LEFT)
	for c in sb._view.move_cells:
		if c != mover.cell:
			sb._play_click(c, MOUSE_BUTTON_RIGHT)
			break
	check(mover.has_moved, "right-clicking a blue cell moves the unit")
	var animator := sb._view.animator
	check(animator.is_playing() and animator.cell_of(mover) == Vector2(from), "the unit sets off from its old cell")
	for i in 200:
		if not animator.is_playing():
			break
		await create_timer(0.01).timeout
	check(not animator.is_playing() and animator.cell_of(mover) == Vector2(mover.cell), "and walks to its new one")
	check(sb._view.strip_colour(mover) != BattleView.STRIP, "a unit that can still act is marked")
	var other: BattleUnit = movers[1]
	for c in sb.battle.reachable(other):
		if c != other.cell and sb.battle.move_unit(other, c):
			break
	check(animator.is_playing() and sb._view.strip_colour(mover) != BattleView.STRIP, "and stays marked while another walks")
	check(sb._view.strip_colour(other) == BattleView.STRIP, "which is only marked once it arrives")
	animator.finish()
	# A killing blow: the victim is shown until the blow has played.
	var victim: BattleUnit = sb.battle.team_units(Battle.TEAM_ENEMY)[0]
	victim.hp = 0
	sb.battle.units.erase(victim)
	sb.battle.struck.emit(mover, victim, "ranged", 5)
	check(animator.hp_of(victim) == 5 and animator.ghosts.has(victim), "the fallen stand until the shot lands")
	sb._end_turn()
	check(animator.ghosts.is_empty() or animator.ghosts[0] != victim, "ending the turn skips ahead")
	# A unit leaving the field is shown until it is over the edge.
	var runner: BattleUnit = sb.battle.team_units(sb.battle.turn_team)[0]
	runner.cell = Vector2i(sb.battle.width - 1 if sb.battle.turn_team == Battle.TEAM_ENEMY else 0, 0)
	runner.has_acted = false
	animator.finish()
	check(sb.battle.flee(runner) and animator.ghosts.has(runner), "a fleeing unit is still shown running")
	animator.advance(5.0)
	check(animator.ghosts.is_empty(), "until it is gone")
	sb._animations.button_pressed = false
	check(not animator.is_playing(), "animations can be switched off")
	sb._player_ai.button_pressed = true
	sb._ai_timer.wait_time = 0.01
	for i in 3000:
		if sb.battle.winner() != "":
			break
		await create_timer(0.01).timeout
	check(sb.battle.winner() != "", "the AI fights the battle to a finish")
	sb._toggle_battle()
	check(not sb.battle.started and sb.battle.units.size() == before, "back to editing restores the layout")
	# Boarding a Stormcraft and landing from it, by mouse.
	sb._load_preset("Empty field")
	sb._player_ai.button_pressed = false
	sb._enemy_ai.button_pressed = false
	var craft: BattleUnit = sb.battle.add_unit("stormcraft", Vector2i(4, 4))
	var squad: BattleUnit = sb.battle.add_unit("line", Vector2i(3, 4))
	sb.battle.add_unit("raider", Vector2i(18, 4))
	sb._toggle_battle()
	sb._play_click(squad.cell, MOUSE_BUTTON_LEFT)
	sb._play_click(craft.cell, MOUSE_BUTTON_RIGHT)
	check(craft.passenger == squad and sb._view.selected == craft, "right-clicking a Stormcraft boards it")
	check(sb._unload_button.visible and sb._view.drop_cells.is_empty(), "the landing button shows up")
	sb._show_landing()
	check(sb._view.drop_cells.has(Vector2i(6, 5)), "and shows where the squad can land")
	sb._select(craft)
	sb._play_click(Vector2i(9, 4), MOUSE_BUTTON_RIGHT)
	check(craft.cell == Vector2i(9, 4) and sb._view.drop_cells.has(Vector2i(11, 4)), "as does flying there")
	sb._play_click(Vector2i(11, 4), MOUSE_BUTTON_RIGHT)
	check(squad.cell == Vector2i(11, 4) and craft.passenger == null and sb._view.selected == squad, "right-clicking sets it down")
	check(not sb._unload_button.visible, "and the button goes")
	# The panel tells what cover a large unit really gets.
	sb._load_preset("Empty field")
	sb.battle.terrain.fill("open")
	var tank: BattleUnit = sb.battle.add_unit("levy_tank", Vector2i(2, 2))
	sb.battle.add_unit("raider", Vector2i(18, 4))
	for c: Vector2i in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(4, 2), Vector2i(4, 3), Vector2i(3, 3)]:
		sb.battle.set_terrain(c, "ruins")
	sb.battle.set_terrain(Vector2i(3, 3), "open")
	sb._toggle_battle()
	sb._select(tank)
	sb._show_info(tank.cell)
	check(sb._info.get_parsed_text().contains("Cover 0% (its"), "one open square leaves a tank without cover")
	sb.battle.set_terrain(Vector2i(3, 3), "rough")
	sb._show_info(tank.cell)
	check(sb._info.get_parsed_text().contains("Cover 15% (its"), "its worst square counts")
	sb._select(tank)
	sb._show_info(Vector2i(5, 5))
	check(sb._info.get_parsed_text().contains("0% if it moves here"), "and so it does where it might go")
	sb._view.hover = Vector2i(5, 5)
	sb._play_click(Vector2i(5, 5), MOUSE_BUTTON_RIGHT)
	check(tank.cell == Vector2i(5, 5) and sb._info.get_parsed_text().contains("Cover 0% (its"), "the panel keeps up when it goes there")
	main._show_setup()
	await process_frame
	print("Sandbox smoke OK")
	quit(0)


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		quit(1)
