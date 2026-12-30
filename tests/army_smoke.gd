extends SceneTree
## Designs a squad and plans a cohort through the Army page, then sees it in a
## deployment dialogue. Pass a folder after -- to save screenshots there (needs
## a window, so without --headless).
## Run: godot --headless --path . -s tests/army_smoke.gd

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
	game._open("Army")
	game._select_cohort(2)
	await process_frame
	await shot("army_auto")

	# Picking the last cohort leaves the list where it was scrolled to.
	await process_frame
	var bar := list_bar(game)
	bar.value = bar.max_value
	await process_frame
	var place := bar.value
	check(place > 0.0, "the cohorts don't all fit in the list")
	var list := list_of(game)
	list.item_selected.emit(gs.order.cohorts.size() - 1)
	check(list.is_inside_tree(), "the list lasts until it has handled the click")
	for i in 3:
		await process_frame
	check(game._selected_cohort == gs.order.cohorts[-1].number, "the last cohort is selected")
	check(is_equal_approx(list_bar(game).value, place), "the list stays at %d, not %d" % [place, list_bar(game).value])
	await shot("army_last_cohort")
	game._select_cohort(1)
	for i in 3:
		await process_frame
	check(list_bar(game).value < 10.0, "a cohort selected elsewhere is scrolled to")
	game._select_cohort(2)

	press(game, "Squad designs")
	press(game, "New design")
	var d: SquadDesign = gs.order.designs[-1]
	check(game._army_page.selected_design == d.id, "a new design is selected")
	var name_edit: LineEdit = find(game._page_body, func(n): return n is LineEdit)
	name_edit.text_changed.emit("Purifiers")
	choose(game, "Weapons", 1)
	choose(game, "Specialist", 1)
	check(d.name == "Purifiers" and d.weapon == "line_burners" and d.specialist == "strainkeeper", "the editor changes the design")
	await process_frame
	await shot("army_design")

	press(game, "Cohorts")
	for i in 2:
		press(game, "+", gs.order.designs.size() - 1)
	press(game, "+", 1)
	press(game, "+", 1)
	press(game, "+", 2)
	press(game, "+", 0)
	var c := gs.order.cohort(2)
	check(c.makeup.get(d.id) == 2 and c.planned_squads() == 6, "squads are planned with the + buttons")
	press(game, "Issue weapons (24 materiel)")
	check(gs.equip_cost(c) == 0, "the weapons are issued")
	await process_frame
	await shot("army_plan")
	for i in 6:
		gs.end_turn()

	var world := gs.sector.get_world("kessaly")
	world.threat_kind = World.THREAT_BLOOM
	world.threat = 30.0
	c.location = "kessaly"
	game.open_siege("kessaly")
	await process_frame
	var armed: BattleUnit = null
	for u in game._siege_screen.siege.squads:
		if u.weapon_id == "line_burners" and u.has_trait("heal"):
			armed = u
	check(armed != null, "the custom squad deploys with its kit")
	if armed:
		game._siege_screen._pick(armed)
		game._siege_screen._show_info(armed.cell)
		await shot("siege")
	if not _failed:
		print("Army smoke OK")
	quit(1 if _failed else 0)


func find(node: Node, test: Callable) -> Node:
	for child in node.get_children():
		if test.call(child):
			return child
		var below := find(child, test)
		if below:
			return below
	return null


func list_of(game: GameScreen) -> ItemList:
	return find(game._page_body, func(n): return n is ItemList)


func list_bar(game: GameScreen) -> VScrollBar:
	return list_of(game).get_v_scroll_bar()


## Presses the nth enabled or disabled button with this text on the page.
func press(game: GameScreen, text: String, nth := 0) -> void:
	var seen := [0]
	var b: Button = find(game._page_body, func(n):
		if n is Button and n.text == text:
			seen[0] += 1
			return seen[0] == nth + 1
		return false)
	check(b != null and not b.disabled, "there is a '%s' button to press" % text)
	if b:
		b.pressed.emit()


func choose(game: GameScreen, label: String, index: int) -> void:
	var l: Label = find(game._page_body, func(n): return n is Label and n.text == label)
	var b: OptionButton = l.get_parent().get_child(1)
	b.item_selected.emit(index)


func shot(shot_name: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		return
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [args[0], shot_name])


func check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		printerr("FAIL: " + message)
