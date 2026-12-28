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
	check(b.reachable(big)[Vector3i(3, 3, 1)]["cost"] == 2, "a Commandery turns at double the cost")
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


## A ship beside an enemy whose shields are down.
func grapple(type: String, target: String, fittings: Array[String] = [], gap := 2) -> Array:
	var b := space()
	var s := b.add_ship(type, Vector2i(5, 6), 0, "", fittings)
	var foe := b.add_ship(target, Vector2i(5 + gap, 6), 4, "", [] as Array[String], Battle.TEAM_ENEMY)
	b.add_ship("raider_cutter", Vector2i(18, 14))
	b.start()
	foe.shield = 0
	return [b, s, foe]


func test_human_ships_of_a_class_are_of_a_size() -> void:
	var data := SpaceData.load_default()
	var classes := ["Frigate", "Cruiser", "Battleship", "Dreadnought"]
	for a in data.ships.values():
		check(classes.has(a.get("class")) == (a.get("race", "Human") == "Human"), "%s has a class if it is human" % a["name"])
		for b in data.ships.values():
			if a.has("class") and b.has("class") and classes.find(a["class"]) < classes.find(b["class"]):
				check(a["length"] < b["length"] and a["hull"] < b["hull"], "%s is smaller than %s" % [a["name"], b["name"]])
	check(data.class_text("raider_hulk") == "Cruiser class" and data.class_text("navy_cruiser") == "", "shown where the name doesn't say it")


func test_ships_are_named_in_the_style_of_their_side() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	for type in SpaceData.load_default().ships:
		var taken := []
		for i in 60:
			var n := ShipNames.pick(type, taken, dice)
			if n != "":
				check(not taken.has(n) and n.length() <= 30 and not n.contains("{"), "%s is a new name for a %s" % [n, type])
				taken.append(n)
		check(taken.size() == (0 if type == "bloom_seed" else 60), "a %s never runs out of names" % type)
	var b := space()
	check(b.add_ship("navy_cruiser", Vector2i(1, 1)).name.begins_with("CNS "), "the Navy's ships carry its prefix")
	b.add_ship("bloom_seed", Vector2i(3, 1))
	check(b.add_ship("bloom_seed", Vector2i(5, 1)).name == "Bloom seed 2", "seeds are only numbered")
	var all := b.ships[0].name
	check(SpaceBattle.from_dict(b.to_dict()).ships[0].name == all, "a ship keeps its name when the layout is loaded again")


func test_boarders_need_the_shields_down() -> void:
	var g := grapple("cruiser", "vashari_glaive")
	var b: SpaceBattle = g[0]
	check(b.can_board(g[1], g[2]), "boarding craft reach a ship nearby")
	g[2].shield = 1
	check(not b.can_board(g[1], g[2]), "but not through shields")
	check(not b.can_board(b.add_ship("navy_cruiser", Vector2i(5, 5)), g[2]), "and only the Order carries boarders")
	var pods := grapple("cruiser", "vashari_glaive", [Ship.DROP_PODS] as Array[String], 5)
	pods[2].shield = 20
	check(pods[0].can_board(pods[1], pods[2]), "drop pods go further, and through shields")
	pods[0].launch_boarders(pods[1], pods[2])
	check(pods[1].troops == 1, "with one squad in each")
	check(not grapple("cruiser", "bloom_seed")[0].can_board(g[1], g[2]), "nobody boards a Bloom seed")


func test_a_ship_taken_changes_sides() -> void:
	var g := grapple("cruiser", "navy_frigate")
	var b: SpaceBattle = g[0]
	b.launch_boarders(g[1], g[2])
	b.settle_boarding(g[1], g[2], true, 2.0)
	check(g[2].team == Battle.TEAM_PLAYER and g[2].flag() == "order" and g[2].crew == 2, "it flies the Order's colours, with the boarders as its crew")
	check(g[1].troops == 0 and b.is_done(g[2]), "who are gone from their own ship, and need a turn to settle in")
	b.end_turn()
	b.end_turn()
	check(b.can_move(g[2]), "then it fights for its new owner")


func test_boarders_who_fail_wear_the_crew_down() -> void:
	var g := grapple("corvette", "navy_battleship")
	var before: float = g[0].defence_of(g[2])
	g[0].launch_boarders(g[1], g[2])
	g[0].settle_boarding(g[1], g[2], false, 5.0)
	check(g[2].team == Battle.TEAM_ENEMY and g[0].defence_of(g[2]) < before and g[1].troops == 0, "the ship holds, with fewer to defend it")


func test_alien_ships_are_destroyed_not_taken() -> void:
	for type in ["bloom_sporeship", "vashari_dart", "vashari_glaive"]:
		var g := grapple("capital", type)
		g[0].launch_boarders(g[1], g[2])
		g[0].settle_boarding(g[1], g[2], true, 4.0)
		check(not g[0].ships.has(g[2]) and g[0].lost.has(g[2]) and g[1].troops == 4, "the boarders destroy a %s and come back" % type)


func test_boardings_can_be_played_out() -> void:
	for type in ["raider_hulk", "vashari_glaive", "bloom_sporeship", "navy_cruiser", "gate_anchor", "capital"]:
		var g := grapple("capital", type)
		var o := Boarding.create(g[0], g[1], g[2])
		check(o.battle.team_units(Battle.TEAM_PLAYER).size() == 7, "every squad sent is there")
		check(o.battle.team_units(Battle.TEAM_ENEMY).size() == o.garrison().size(), "%s is defended" % type)
		var reach := o.battle.path_distances([o.battle.team_units(Battle.TEAM_PLAYER)[0].cell] as Array[Vector2i])
		check(o.battle.units.all(func(u): return reach.has(u.cell)), "%s has a way to everyone aboard" % type)
	var g := grapple("cruiser", "raider_cutter")
	var o := Boarding.create(g[0], g[1], g[2])
	check(g[1].troops == 4 and not g[1].has_boarded, "nothing is spent while the player decides")
	o.begin()
	check(g[1].troops == 0 and g[1].has_boarded, "but once they go, they are gone")
	while o.battle.winner() == "" and o.battle.round_number < 30:
		BattleAI.take_turn(o.battle)
	o.settle()
	check(g[2].team == Battle.TEAM_PLAYER, "clearing the decks takes the ship")


func test_ships_differ_inside() -> void:
	var data := SpaceData.load_default()
	var seen := {}
	for type in data.ships:
		if int(data.ships[type]["crew"]) == 0:
			continue
		var s := SpaceShip.create(data, type)
		seen[s.interior()] = true
		var maps := {}
		for deck_seed in 30:
			var extent := ShipDecks.size_of(s.interior(), s.length())
			var b := Battle.create(extent.x, extent.y)
			b.rng.seed = deck_seed
			ShipDecks.lay(b, s.interior())
			maps[",".join(b.terrain)] = true
			var reached := b.path_distances([Vector2i.ZERO] as Array[Vector2i])
			var room := 0
			var bow := 0
			for y in b.height:
				for x in range(ShipDecks.OUTSIDE, b.width):
					if b.is_passable(Vector2i(x, y)):
						room += int(x >= ShipDecks.OUTSIDE + 3)
						bow = maxi(bow, x)
						if not reached.has(Vector2i(x, y)):
							room = -1000
			check(room >= 22 and bow >= b.width - 6, "%s %d has room, a way through, and no closed pockets" % [type, deck_seed])
		check(maps.size() > 20, "no two of %s need be alike" % type)
	check(seen.size() == ShipDecks.HEIGHTS.size(), "every kind of interior is in use")


func test_the_player_picks_who_boards() -> void:
	var g := grapple("cruiser", "raider_hulk", [Ship.DROP_PODS] as Array[String])
	var o := Boarding.create(g[0], g[1], g[2])
	check(o.deployed().size() == 4 and o.pods_used() == 0, "all go in by the breach at first")
	check(o.squads.filter(func(u): return u.type_id == "captain").size() == 1, "led by a Captain")
	var heavy := o.rearm(o.squads[1], "heavy")
	check(o.squads.has(heavy) and heavy.type_id == "heavy" and o.is_deployed(heavy), "a squad can be armed another way")
	check(heavy.is_indirect(), "and keeps its usual weapons, useful aboard or not")
	var guns := o.rearm(heavy, "heavy", "heavy_autocannons")
	check(o.squads[1] == guns and guns.weapon_id == "heavy_autocannons" and not guns.is_indirect(), "unless the player picks others")
	check(guns.cell == heavy.cell and Boarding.leader_of(guns) == Boarding.leader_of(heavy), "with the same people in the same place")
	check(o.rearm(guns, "line").weapon_id == "", "a squad of another type starts with standard arms")
	o.rearm(o.squads[1], "line", "line_breachers")
	check(o.squads[1].ranged()["range"] == 2, "line squads can take breach guns")
	o.rearm(o.squads[2], "captain")
	check(o.squads.filter(func(u): return u.type_id == "captain").size() == 1, "but there is only one Captain")
	o.hold_back(o.squads[3])
	var far := Vector2i(o.battle.width - 2, 4)
	o.battle.set_terrain(far, "open")
	for u in o.battle.units.duplicate():
		if u.cell == far:
			o.battle.units.erase(u)
	check(o.deploy(o.squads[0], far) and o.in_pod(o.squads[0]) and o.pods_used() == 1, "a pod lands anywhere aboard")
	o.begin()
	check(g[1].troops == 1, "a squad held back stays with its ship")


func test_every_stormcraft_has_room_and_a_squad_of_choice() -> void:
	var bays: Array[String] = []
	bays.resize(5)
	bays.fill(Ship.STORMCRAFT_BAY)
	for type in ["raider_cutter", "corvette", "gate_cutter", "vashari_dart", "navy_frigate", "raider_hulk", "navy_dreadnought"]:
		var ships := grapple("capital", type, bays)
		var all := Boarding.create(ships[0], ships[1], ships[2])
		check(all.craft.size() == 5 and all.craft.all(all.is_deployed) and all.deployed().size() == all.squads.size(),
			"five Stormcraft and every squad fit outside a %s" % type)
	var g := grapple("capital", "raider_cutter", bays)
	var o := Boarding.create(g[0], g[1], g[2])
	var a := o.squads[0]
	var b := o.squads[1]
	var stood := b.cell
	check(o.assign(o.craft[0], a) and o.craft[0].passenger == a and not o.battle.units.has(a), "a squad is picked for a Stormcraft")
	check(o.assign(o.craft[0], b) and o.craft[0].passenger == b and a.cell == stood and o.battle.units.has(a), "another takes its place, and it theirs")
	o.assign(o.craft[1], a)
	check(o.assign(o.craft[1], b) and o.craft[1].passenger == b and o.craft[0].passenger == a, "two Stormcraft swap squads")
	check(o.assign(o.craft[1], null) and o.craft[1].passenger == null and o.battle.units.has(b), "nobody can be picked too")
	check(o.deployed().size() == o.squads.size(), "and no squad is lost on the way")
	g[2].shield = 40
	var far := Boarding.create(g[0], g[1], g[2])
	var flying := far.craft[0].passenger
	check(not far.has_breach and far.assign(far.craft[0], null) and not far.is_deployed(flying), "with no breach whoever gets out stays behind")


func test_pods_and_stormcraft_go_through_shields() -> void:
	var fittings: Array[String] = [Ship.DROP_PODS, Ship.STORMCRAFT_BAY]
	var g := grapple("capital", "navy_cruiser", fittings, 5)
	g[2].shield = 40
	var o := Boarding.create(g[0], g[1], g[2])
	check(not o.has_breach and o.deployed().size() == 4, "three squads go by pod and one by Stormcraft")
	check(o.craft[0].passenger != null and o.pods_used() == 3, "each in its place")
	o.hold_back(o.craft[0])
	check(o.deployed().size() == 3 and not o.embark(o.squads[0], o.craft[0]), "without the Stormcraft its squad stays too")
	o.deploy_all()
	o.begin()
	check(g[1].troops == 3 and g[0].stormcraft_ready(g[1]) == 0, "the Stormcraft can't fly again at once")
	for u in o.deployed():
		u.hp = 0
		o.battle.units.erase(u)
	o.craft[0].passenger = null
	o.battle.changed.emit()
	check(o.battle.winner() == Battle.TEAM_ENEMY, "Stormcraft don't take a ship alone")
	o.craft[0].hp = 0
	o.settle()
	check(g[1].craft_mount() == -1 and g[2].team == Battle.TEAM_ENEMY, "one that is shot down is lost with its bay")


func test_every_drop_pod_bay_counts() -> void:
	var bays: Array[String] = []
	for i in 5:
		bays.append(Ship.DROP_PODS)
	for type in ["navy_battleship", "raider_cutter"]:
		var g := grapple("capital", type, bays, 5)
		g[2].shield = 10
		check(g[1].troops == 15 and g[0].boarders_sent(g[1], g[1].cell, g[2]) == 15, "five bays bring and send 15 squads")
		var o := Boarding.create(g[0], g[1], g[2])
		check(o.deployed().size() == 15 and o.pods_used() == 15, "and there is room for all of them aboard a %s" % type)
	check(grapple("capital", "raider_cutter", [Ship.DROP_PODS] as Array[String])[1].troops == 7, "one bay takes from the squads there are")


func test_nothing_goes_over_walls_aboard() -> void:
	var g := grapple("capital", "raider_hulk", [Ship.STORMCRAFT_BAY] as Array[String])
	var o := Boarding.create(g[0], g[1], g[2])
	var b := o.battle
	var flyer := o.craft[0]
	b.units.assign([flyer])
	b.terrain.fill("open")
	for y in b.height:
		b.set_terrain(Vector2i(6, y), "wall")
	flyer.cell = Vector2i(2, 3)
	b.start()
	check(b.reachable(flyer).keys().all(func(c): return c.x < 5), "a Stormcraft stays on its side of a bulkhead")
	var foe := b.add_unit("raider", Vector2i(7, 3))
	check(b.attack_mode(flyer, foe) == "" and b.attack_mode(foe, flyer) == "", "and neither fires through it")
	var heavy := b.add_unit("heavy", Vector2i(1, 6))
	b.set_terrain(Vector2i(6, 3), "open")
	check(b.attack_mode(flyer, foe) == "ranged", "but through a door they can")
	heavy.cell = Vector2i(2, 3)
	flyer.cell = Vector2i(0, 0)
	check(b.has_clear_shot(heavy, heavy.cell, foe) and b.attack_mode(heavy, foe) == "" and b.cells_in_range(heavy, heavy.cell).is_empty(),
		"indirect weapons don't fire aboard, even with a clear view")
	b.roofed = false
	check(b.reachable(flyer).keys().any(func(c): return c.x > 6) and b.attack_mode(heavy, foe) == "ranged", "outdoors both go over")


func test_navy_ships_fight_in_line_and_screen_each_other() -> void:
	var b := space()
	var s := b.add_ship("navy_cruiser", Vector2i(5, 6))
	var foe := b.add_ship("raider_hulk", Vector2i(8, 6))
	b.start()
	var alone := b.expected_damage(s, s.weapons[0], foe, s.cell)
	b.add_ship("navy_frigate", Vector2i(5, 8))
	check(b.expected_damage(s, s.weapons[0], foe, s.cell) > alone, "a Navy ship hits harder beside another")
	check(is_equal_approx(b.screen_over(s), 0.5), "and the two shoot down half of what is sent at them")
	var bomber := b.add_ship("cruiser", Vector2i(9, 6), 4, "", [Ship.STORMCRAFT_BAY] as Array[String], Battle.TEAM_ENEMY)
	var near := b.expected_damage(bomber, bomber.weapons[-1], s, bomber.cell)
	b.remove_ship(b.ship_at(Vector2i(5, 8)))
	check(b.expected_damage(bomber, bomber.weapons[-1], s, bomber.cell) > near, "Stormcraft do less to a screened ship")


func test_raiders_hunt_in_packs_and_lurk_in_asteroids() -> void:
	var b := space()
	var prey := b.add_ship("cruiser", Vector2i(10, 6))
	var first := b.add_ship("raider_cutter", Vector2i(10, 4), 2)
	var second := b.add_ship("raider_cutter", Vector2i(10, 8), 6)
	b.start()
	b.end_turn()
	var alone := b.expected_damage(second, second.weapons[0], prey, second.cell)
	b.fire(first, prey)
	check(b.expected_damage(second, second.weapons[0], prey, second.cell) > alone, "the second raider hits harder")
	b.end_turn()
	check(prey.hit_by.is_empty(), "until the turn is over")
	b.set_terrain(second.cell, "asteroids")
	b.set_terrain(prey.cell, "asteroids")
	check(b.cover_of(second) > b.cover_of(prey), "asteroids hide a raider best")


func test_the_bloom_eats_armour_and_multiplies() -> void:
	var b := space()
	var s := b.add_ship("cruiser", Vector2i(10, 6))
	var mother := b.add_ship("bloom_sporeship", Vector2i(12, 6))
	b.start()
	b.end_turn()
	b.fire(mother, s)
	check(s.armour() == 1, "two hits of acid cost two armour")
	for i in 4:
		b.end_turn()
	check(b.team_ships(Battle.TEAM_ENEMY).size() == 2, "and in time there is a new seed")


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
