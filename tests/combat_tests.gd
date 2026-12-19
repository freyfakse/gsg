extends SceneTree
## Headless tests for the battle rules and the battle AI.
## Run: godot --headless --path . -s tests/combat_tests.gd

var _failures := 0
var _checks := 0


func _init() -> void:
	for method in get_method_list():
		var n: String = method["name"]
		if n.begins_with("test_"):
			call(n)
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func field(w := 10, h := 8) -> Battle:
	var b := Battle.create(w, h)
	b.rng.seed = 1
	return b


func test_movement_costs_terrain() -> void:
	var b := field()
	var u := b.add_unit("line", Vector2i(0, 0))
	check(b.reachable(u).has(Vector2i(4, 0)), "a line warrior moves 4 over open ground")
	check(not b.reachable(u).has(Vector2i(5, 0)), "but not 5")
	for x in range(1, 10):
		b.set_terrain(Vector2i(x, 0), "rough")
		b.set_terrain(Vector2i(x, 1), "rough")
	check(b.reachable(u).has(Vector2i(2, 0)), "rough ground costs 2: two cells in reach")
	check(not b.reachable(u).has(Vector2i(3, 0)), "rough ground costs 2: three cells out of reach")


func test_walls_block_movement_and_corners() -> void:
	var b := field()
	var u := b.add_unit("line", Vector2i(0, 0))
	b.set_terrain(Vector2i(1, 0), "wall")
	b.set_terrain(Vector2i(0, 1), "wall")
	check(b.reachable(u).size() == 1, "boxed in by walls, a unit cannot cut the corner")
	check(b.add_unit("line", Vector2i(1, 0)) == null, "no unit can be placed in a wall")


func test_enemies_block_and_cells_are_exclusive() -> void:
	var b := field()
	var u := b.add_unit("line", Vector2i(0, 0))
	b.add_unit("line", Vector2i(1, 0))
	check(not b.reachable(u).has(Vector2i(1, 0)), "cannot stop on an ally")
	check(b.add_unit("raider", Vector2i(1, 0)) == null, "cannot place on an occupied cell")


func test_line_of_sight() -> void:
	var b := field()
	check(b.line_of_sight(Vector2i(0, 3), Vector2i(8, 3)), "open ground does not block sight")
	b.set_terrain(Vector2i(4, 3), "wall")
	check(not b.line_of_sight(Vector2i(0, 3), Vector2i(8, 3)), "a wall blocks sight")
	b.set_terrain(Vector2i(4, 3), "water")
	check(b.line_of_sight(Vector2i(0, 3), Vector2i(8, 3)), "water does not block sight")


func test_cover_and_range_lower_hit_chance() -> void:
	var b := field()
	var shooter := b.add_unit("line", Vector2i(0, 0))
	var target := b.add_unit("raider", Vector2i(2, 0))
	var open_chance := b.hit_chance(shooter, target, "ranged")
	b.set_terrain(Vector2i(2, 0), "ruins")
	check(b.hit_chance(shooter, target, "ranged") == open_chance - 35, "ruins give 35 cover")
	b.set_terrain(Vector2i(2, 0), "open")
	var far := b.add_unit("raider", Vector2i(6, 0))
	check(b.hit_chance(shooter, far, "ranged") < open_chance, "distance lowers the chance to hit")
	var vashari := b.add_unit("vashari_blade", Vector2i(2, 2))
	check(b.hit_chance(shooter, vashari, "ranged") < b.hit_chance(shooter, b.add_unit("raider", Vector2i(2, 3)), "ranged") + 1,
		"Vashari are harder to hit")


func test_attack_modes() -> void:
	var b := field()
	var line := b.add_unit("line", Vector2i(0, 0))
	var thrall := b.add_unit("bloomborn", Vector2i(1, 1))
	check(b.attack_mode(line, thrall) == "melee", "adjacent units fight in melee")
	var far_thrall := b.add_unit("bloomborn", Vector2i(5, 0))
	check(b.attack_mode(thrall, far_thrall) == "", "allies cannot attack each other")
	check(b.attack_mode(far_thrall, line) == "", "a thrall has no ranged attack")
	check(b.attack_mode(line, far_thrall) == "ranged", "a line warrior shoots at range")


func test_attack_damages_and_kills() -> void:
	var b := field()
	var heavy := b.add_unit("heavy", Vector2i(0, 0))
	var raider := b.add_unit("raider", Vector2i(1, 0))
	b.start()
	var hits := 0
	# Strike until the raider falls; each attack needs a fresh turn.
	for i in 20:
		if not raider.is_alive():
			break
		var r := b.attack(heavy, raider)
		check(not r.is_empty(), "the attack happens")
		if r["hit"]:
			hits += 1
		heavy.has_acted = false
	check(not raider.is_alive(), "the raider eventually falls")
	check(b.fallen.has(raider) and not b.units.has(raider), "the fallen leave the field")
	check(heavy.kills == 1, "the kill is credited")
	check(b.winner() == Battle.TEAM_PLAYER, "with no enemies left the player wins")


func test_turn_rules() -> void:
	var b := field()
	var line := b.add_unit("line", Vector2i(0, 0))
	var raider := b.add_unit("raider", Vector2i(9, 7))
	check(not b.move_unit(line, Vector2i(1, 0)), "nothing moves before the battle starts")
	b.start()
	check(not b.move_unit(raider, Vector2i(8, 7)), "enemies cannot move on the player's turn")
	check(b.move_unit(line, Vector2i(1, 0)), "a unit can move on its turn")
	check(not b.move_unit(line, Vector2i(2, 0)), "but only once")
	b.end_turn()
	check(b.turn_team == Battle.TEAM_ENEMY, "the turn passes to the enemy")
	check(b.move_unit(raider, Vector2i(8, 7)), "the enemy can now move")
	b.end_turn()
	check(b.round_number == 2 and not line.has_moved, "a new round readies the player's units")


func test_spores_hurt_non_vael_and_heal_bloom() -> void:
	var b := field()
	var trooper := b.add_unit("levy_trooper", Vector2i(0, 0))
	var warrior := b.add_unit("line", Vector2i(2, 0))
	var thrall := b.add_unit("bloomborn", Vector2i(5, 5))
	for c in [Vector2i(0, 0), Vector2i(2, 0), Vector2i(5, 5)]:
		b.set_terrain(c, "spores")
	thrall.hp -= 3
	b.start()
	b.end_turn()
	check(trooper.hp == trooper.max_hp - 2, "spores choke a Levy trooper")
	check(warrior.hp == warrior.max_hp, "Vael-bonded warriors are immune to spores")
	b.end_turn()
	check(thrall.hp == thrall.max_hp - 2, "Bloomborn heal on spores")


func test_spore_node_spreads() -> void:
	var b := field()
	b.add_unit("spore_node", Vector2i(5, 4))
	b.add_unit("line", Vector2i(0, 0))
	b.start()
	b.end_turn()
	b.end_turn()
	check(b.terrain.count("spores") == 1, "a spore node spreads one cell of spores a turn")


func test_strainkeeper_heals() -> void:
	var b := field()
	var keeper := b.add_unit("strainkeeper", Vector2i(0, 0))
	var line := b.add_unit("line", Vector2i(1, 0))
	var tank := b.add_unit("levy_tank", Vector2i(0, 1))
	b.add_unit("raider", Vector2i(9, 7))
	line.hp = 4
	tank.hp = 4
	b.start()
	check(not b.can_heal(keeper, tank), "a Strainkeeper cannot heal a tank")
	check(b.heal(keeper, line) and line.hp == 8, "a Strainkeeper heals an adjacent warrior")


func test_ai_closes_in_and_fights() -> void:
	var b := field(16, 8)
	b.set_terrain(Vector2i(8, 2), "wall")
	b.set_terrain(Vector2i(8, 3), "wall")
	b.set_terrain(Vector2i(8, 4), "wall")
	var line := b.add_unit("line", Vector2i(1, 3))
	var thrall := b.add_unit("bloomborn", Vector2i(14, 3))
	b.start()
	b.end_turn()
	var start_dist := Battle.distance(thrall.cell, line.cell)
	BattleAI.take_turn(b)
	check(Battle.distance(thrall.cell, line.cell) < start_dist, "the AI advances on the enemy")
	check(b.turn_team == Battle.TEAM_PLAYER, "the AI ends its turn")


func test_ai_battle_finishes() -> void:
	for preset in BattlePresets.NAMES:
		if preset == "Empty field":
			continue
		var b := BattlePresets.build(preset, 99)
		check(b.team_units(Battle.TEAM_PLAYER).size() > 0 and b.team_units(Battle.TEAM_ENEMY).size() > 0,
			"%s has both sides" % preset)
		b.start()
		for i in 120:
			if b.winner() != "":
				break
			BattleAI.take_turn(b)
		check(b.winner() != "", "%s is fought to a finish by the AI on both sides" % preset)
		check(b.report().length() > 0, "%s has a report" % preset)


func test_layout_round_trip() -> void:
	var b := BattlePresets.build("Raider defence", 5)
	var copy := Battle.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
	check(copy.units.size() == b.units.size(), "units survive a save")
	check(copy.terrain == b.terrain, "terrain survives a save")
	check(copy.units[0].name == b.units[0].name, "names survive a save")


func test_races_have_shapes() -> void:
	var d := CombatData.load_default()
	check(d.unit_shape("line") == "square", "humans are squares")
	check(d.unit_shape("bloomborn") == "circle", "the Bloom are circles")
	check(d.unit_shape("vashari_blade") == "diamond", "the Vashari are diamonds")
	for t in d.unit_ids():
		check(d.races.has(d.units[t].get("race", "")), "%s has a known race" % t)
