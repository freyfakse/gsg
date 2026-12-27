extends SceneTree
## Headless tests for battles in space.
## Run: godot --headless --path . -s tests/space_tests.gd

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


func space() -> SpaceBattle:
	var b := SpaceBattle.create()
	b.rng.seed = 1
	return b


## A cruiser facing right at (10, 6), and an enemy hulk at a distance from it.
func duel(offset: Vector2i, hulk_facing := 4) -> Array:
	var b := space()
	var ours := b.add_ship("cruiser", Vector2i(10, 6), 0)
	var theirs := b.add_ship("raider_hulk", Vector2i(10, 6) + offset, hulk_facing)
	b.start()
	return [b, ours, theirs]


func names(b: SpaceBattle, s: SpaceShip, t: SpaceShip) -> Array:
	return b.mounts_on(s, t).map(func(i): return s.weapons[i]["name"])


func test_ships_fly_ahead_and_pay_for_turning() -> void:
	var b := space()
	var s := b.add_ship("cruiser", Vector2i(10, 6), 0)
	b.add_ship("raider_hulk", Vector2i(18, 13))
	b.start()
	var ends := b.reachable(s)
	check(ends.has(Vector3i(15, 6, 0)) and not ends.has(Vector3i(16, 6, 0)), "a cruiser flies 5 cells ahead")
	check(not ends.has(Vector3i(9, 6, 0)), "but never backwards")
	check(ends[Vector3i(10, 6, 2)]["cost"] == 2 and ends.has(Vector3i(10, 9, 2)), "a right angle costs 2 of its 5")
	var big := b.add_ship("capital", Vector2i(3, 3), 0)
	check(b.reachable(big)[Vector3i(3, 3, 1)]["cost"] == 2, "a capital ship turns at double the cost")
	check(b.move_ship(s, Vector3i(12, 7, 1)) and s.cell == Vector2i(12, 7) and s.facing == 1, "it goes where it is sent")
	check(not b.move_ship(s, Vector3i(13, 8, 1)), "once a turn")


func test_terrain_and_ships_are_in_the_way() -> void:
	var b := space()
	var s := b.add_ship("cruiser", Vector2i(10, 6), 0)
	b.set_terrain(Vector2i(11, 6), "planetoid")
	b.start()
	check(not b.reachable(s).has(Vector3i(11, 6, 0)), "nobody flies into a planetoid")
	b.set_terrain(Vector2i(11, 6), "asteroids")
	check(b.reachable(s).has(Vector3i(14, 6, 0)) and not b.reachable(s).has(Vector3i(15, 6, 0)), "asteroids cost double")
	b.add_ship("corvette", Vector2i(12, 6))
	check(not b.reachable(s).has(Vector3i(12, 6, 0)), "ships don't share a cell")


func test_weapons_bear_by_arc_and_range() -> void:
	var d := duel(Vector2i(3, 0))
	check(names(d[0], d[1], d[2]) == ["Bow lance", "Turrets"], "ahead: lance and turrets")
	d = duel(Vector2i(0, 3))
	check(names(d[0], d[1], d[2]) == ["Starboard broadside", "Turrets"], "to the right: one broadside")
	d = duel(Vector2i(0, -5))
	check(names(d[0], d[1], d[2]) == ["Port broadside"], "to the left: the other, further than turrets reach")
	d = duel(Vector2i(-3, 0))
	check(names(d[0], d[1], d[2]) == ["Turrets"], "behind: turrets only")
	d = duel(Vector2i(0, 4))
	d[0].set_terrain(Vector2i(10, 8), "planetoid")
	check(not d[0].can_fire(d[1], d[2]), "a planetoid blocks fire")


func test_each_weapon_fires_once_and_ends_movement() -> void:
	var d := duel(Vector2i(0, 3))
	var b: SpaceBattle = d[0]
	var other := b.add_ship("raider_cutter", Vector2i(10, 3))
	check(b.fire(d[1], d[2]) and not b.can_fire(d[1], d[2]), "a target takes everything that bears, once")
	check(not b.can_move(d[1]), "and then the ship can't move")
	check(names(b, d[1], other) == ["Port broadside"], "but the other broadside is still loaded")
	b.end_turn()
	b.end_turn()
	check(b.can_fire(d[1], d[2]) and b.can_move(d[1]), "all is ready next round")


func test_the_side_that_is_hit_matters() -> void:
	var damage := {}
	for facing in [4, 2, 0]:
		var d := duel(Vector2i(3, 0), facing)
		damage[d[0].side_hit(d[2], d[1].cell)] = d[0].expected_damage(d[1], d[1].weapons[0], d[2], d[1].cell)
	check(damage["stern"] > damage["side"] and damage["side"] > damage["bow"], "the stern is weakest and the bow strongest")


func test_shields_soak_and_recharge() -> void:
	var b := space()
	var s := b.add_ship("cruiser", Vector2i(10, 6), 0)
	var foe := b.add_ship("vashari_glaive", Vector2i(10, 9), 0)
	b.start()
	b.fire_mount(s, 2, foe)
	check(foe.shield < 45 and foe.hull == foe.max_hull(), "shields take the first hits")
	var left := foe.shield
	b.end_turn()
	check(foe.shield == mini(45, left + 15), "and recharge on their own turn")
	b.set_terrain(Vector2i(11, 6), "nebula")
	b.end_turn()
	b.move_ship(s, Vector3i(11, 6, 0))
	check(s.shield == 0, "in a nebula shields fail")


func test_torpedoes_pierce_shields_and_reload() -> void:
	var b := space()
	var tubes: Array[String] = [Ship.TORPEDO_TUBES, Ship.TORPEDO_TUBES]
	var s := b.add_ship("cruiser", Vector2i(4, 6), 0, "", tubes)
	var foe := b.add_ship("vashari_glaive", Vector2i(11, 6), 4)
	b.start()
	var mount := s.weapons.size() - 1
	check(s.weapons[mount]["power"] == 68, "two sets of tubes hit twice as hard")
	b.fire_mount(s, mount, foe)
	check(foe.shield == 45 and foe.hull < foe.max_hull(), "torpedoes go through shields")
	var quiet := 0
	while not s.ready_to_fire(mount):
		b.end_turn()
		b.end_turn()
		quiet += 1
	check(quiet == 3, "and take two rounds to reload")
	foe.cell = Vector2i(5, 6)
	check(not b.mounts_on(s, foe).has(mount), "too close for torpedoes")


func test_jumping_rests_the_drive() -> void:
	var b := space()
	b.add_ship("cruiser", Vector2i(2, 2))
	var s := b.add_ship("vashari_dart", Vector2i(12, 7), 4)
	b.start()
	b.end_turn()
	check(b.reachable(s)[Vector3i(18, 7, 4)]["jump"], "a Vashari ship can appear behind itself")
	check(b.move_ship(s, Vector3i(18, 7, 4)) and not b.reachable(s).has(Vector3i(12, 7, 0)), "but not twice in a row")


func test_tethers_slow_their_target_for_a_turn() -> void:
	var b := space()
	var s := b.add_ship("gate_cutter", Vector2i(5, 6))
	var foe := b.add_ship("raider_cutter", Vector2i(10, 6))
	b.start()
	b.fire(s, foe)
	b.end_turn()
	check(b.move_of(foe) == foe.base_move() - 3, "a tethered ship is slower in its next turn")
	b.end_turn()
	check(b.move_of(foe) == foe.base_move(), "and then breaks free")


func test_anchors_stop_enemies_jumping() -> void:
	var b := space()
	b.add_ship("gate_anchor", Vector2i(3, 7))
	var near := b.add_ship("vashari_dart", Vector2i(8, 7))
	var far := b.add_ship("vashari_dart", Vector2i(14, 7))
	b.start()
	b.end_turn()
	check(not b.reachable(near).values().any(func(o): return o["jump"]), "nobody jumps out of the field")
	var landings := b.reachable(far).keys().filter(func(e): return b.reachable(far)[Vector3i(18, 7, 4)]["jump"] and e.x < 9 and e.y == 7 and e.z == 0)
	check(b.reachable(far)[Vector3i(18, 7, 4)]["jump"] and landings.is_empty(), "or into it, though they can jump elsewhere")


func test_human_ships_can_fight_each_other() -> void:
	var b := space()
	var ours := b.add_ship("cruiser", Vector2i(5, 6))
	var foe := b.add_ship("navy_battleship", Vector2i(9, 6), -1, "", [] as Array[String], Battle.TEAM_ENEMY)
	check(foe.facing == 4, "an enemy squadron faces the player")
	b.start()
	check(b.can_fire(ours, foe), "and is fair game")
	var copy := SpaceBattle.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
	check(copy.team_ships(Battle.TEAM_ENEMY).size() == 1, "a layout keeps who fights for whom")


func test_bloom_seeds_burst_and_spore_ships_regrow() -> void:
	var b := space()
	var s := b.add_ship("cruiser", Vector2i(10, 6), 0)
	var seed_pod := b.add_ship("bloom_seed", Vector2i(11, 6))
	var mother := b.add_ship("bloom_sporeship", Vector2i(18, 6))
	mother.hull = 100
	b.start()
	b.end_turn()
	check(mother.hull == 100 + mother.regrow(), "a spore-ship regrows")
	b.fire(seed_pod, s)
	check(not b.ships.has(seed_pod) and s.hull < s.max_hull(), "a seed dies in the blast that hurts its target")


func test_layouts_survive() -> void:
	var b := SpacePresets.build("Raider ambush")
	var copy := SpaceBattle.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
	check(copy.to_dict() == b.to_dict(), "a layout comes back as it was")


func test_the_ai_comes_about() -> void:
	var b := space()
	var big := b.add_ship("capital", Vector2i(13, 4), 7)
	var foe := b.add_ship("raider_hulk", Vector2i(12, 14), 3)
	b.start()
	foe.hull = 40
	for i in 5:
		SpaceAI.act(b, big)
		b.end_turn()
		b.end_turn()
	check(foe.hull < 40, "a slow ship facing away still turns to fight")


func test_the_ai_finishes_every_scenario() -> void:
	for preset in SpacePresets.NAMES:
		if preset == "Empty space":
			continue
		var wins := 0
		var rounds := 0
		for battle_seed in 4:
			var b := SpacePresets.build(preset)
			b.rng.seed = battle_seed
			b.start()
			while b.winner() == "" and b.round_number < 40:
				for s in b.team_ships(b.turn_team):
					SpaceAI.act(b, s)
				b.end_turn()
			check(b.winner() != "", "%s ends" % preset)
			wins += int(b.winner() == Battle.TEAM_PLAYER)
			rounds += b.round_number
		print("  %s: %d of 4 won, %.1f rounds on average" % [preset, wins, rounds / 4.0])
