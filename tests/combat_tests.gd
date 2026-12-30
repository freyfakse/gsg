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
	check(b.reachable(u).has(Vector2i(u.move(), 0)), "a line squad moves its full speed over open ground")
	check(not b.reachable(u).has(Vector2i(u.move() + 1, 0)), "but no further")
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


func test_own_side_blocks_direct_fire() -> void:
	var b := field(16, 8)
	var line := b.add_unit("line", Vector2i(0, 3))
	var heavy := b.add_unit("heavy", Vector2i(0, 4))
	var raider := b.add_unit("raider", Vector2i(4, 3))
	check(b.attack_mode(line, raider) == "ranged", "a clear shot")
	var levy := b.add_unit("levy_trooper", Vector2i(2, 3))
	check(b.attack_mode(line, raider) == "", "no shooting through the Levy")
	check(b.attack_mode(raider, line) == "ranged", "the enemy may shoot past them")
	check(b.attack_mode(levy, raider) == "ranged", "the front rank still fires")
	check(b.attack_mode(heavy, raider) == "ranged", "indirect weapons fire over them")
	check(b.attack_mode(line, raider, Vector2i(0, 1)) == "ranged", "stepping aside clears the shot")


func test_only_melee_fighters_pin() -> void:
	var b := field(16, 8)
	var gunners := b.add_unit("raider_gunner", Vector2i(5, 3))
	var art := b.add_unit("levy_artillery", Vector2i(6, 3))
	var far := b.add_unit("line", Vector2i(5, 7))
	check(b.attack_mode(gunners, art) == "ranged", "gunners shoot the battery they stand next to")
	check(b.damage_estimate(gunners, art, "ranged", gunners.cell, 1.0) > 5.0, "and hurt it")
	check(b.attack_mode(gunners, far) == "ranged", "a battery pins nobody")
	var line := b.add_unit("line", Vector2i(4, 3))
	check(b.attack_mode(gunners, line) == "melee" and b.attack_mode(line, gunners) == "melee", "infantry fights hand to hand")
	check(b.is_pinned(gunners, gunners.cell) and b.attack_mode(gunners, far) == "", "pinned, they can't shoot at others either")
	check(b.attack_mode(gunners, art) == "melee", "nor at the battery")
	check(not b.cells_in_range(gunners, gunners.cell).values().has(true), "and their range shows it")
	var tank := b.add_unit("levy_tank", Vector2i(10, 1))
	var foe := b.add_unit("raider", Vector2i(12, 1))
	check(not b.is_pinned(tank, tank.cell) and b.attack_mode(tank, foe) == "ranged", "tanks are not pinned")
	var assault := b.add_unit("assault", Vector2i(13, 5))
	b.remove_unit(foe)
	check(b.attack_mode(assault, b.add_unit("raider", Vector2i(13, 6))) == "melee", "assault squads still charge")


func test_every_attack_does_some_damage() -> void:
	var b := field()
	var raider := b.add_unit("raider", Vector2i(0, 0))
	var tank := b.add_unit("levy_tank", Vector2i(1, 0))
	check(b.damage_estimate(raider, tank, "melee", raider.cell, 0.1) == 1.0, "even a few raiders wear down a tank")


func test_one_squad_holds_a_choke_point() -> void:
	var b := field(16, 7)
	for y in 7:
		if y != 3:
			b.set_terrain(Vector2i(5, y), "wall")
	var line := b.add_unit("line", Vector2i(4, 3))
	for x in range(6, 10):
		b.add_unit("raider", Vector2i(x, 3))
	var able := b.team_units(Battle.TEAM_ENEMY).filter(func(r): return b.attack_mode(r, line) != "")
	check(able.size() == 1, "only the first gang in the column can attack")


func test_cover_and_range_lower_damage() -> void:
	var b := field()
	var shooter := b.add_unit("line", Vector2i(0, 0))
	var target := b.add_unit("raider", Vector2i(2, 0))
	var open_dmg := b.damage_estimate(shooter, target, "ranged", shooter.cell, 1.0)
	check(is_equal_approx(open_dmg, 22.0), "a full line squad does its full power in the open")
	b.set_terrain(Vector2i(2, 0), "ruins")
	check(is_equal_approx(b.damage_estimate(shooter, target, "ranged", shooter.cell, 1.0), 22.0 * 0.65), "ruins cut damage by 35%")
	b.set_terrain(Vector2i(2, 0), "open")
	var far := b.add_unit("raider", Vector2i(6, 0))
	check(b.damage_estimate(shooter, far, "ranged", shooter.cell, 1.0) < open_dmg, "distance lowers damage")
	var vashari := b.add_unit("vashari_lancer", Vector2i(2, 2))
	var raider := b.add_unit("raider", Vector2i(2, 3))
	check(b.damage_estimate(shooter, vashari, "ranged", shooter.cell, 1.0) < b.damage_estimate(shooter, raider, "ranged", shooter.cell, 1.0),
		"Vashari are harder to hurt")


func test_squad_strength_scales_damage() -> void:
	var b := field()
	var line := b.add_unit("line", Vector2i(0, 0))
	var raider := b.add_unit("raider", Vector2i(3, 0))
	check(line.models() == 8 and line.max_hp == 48, "a line squad is 8 figures of 6 health")
	var full := b.damage_estimate(line, raider, "ranged", line.cell, line.strength())
	line.hp = 34
	check(line.models() == 6, "a squad at 34 of 48 health has 6 figures left")
	check(is_equal_approx(b.damage_estimate(line, raider, "ranged", line.cell, line.strength()), full * 0.75),
		"with 6 of 8 figures left it does 75% damage")


func test_attack_modes() -> void:
	var b := field()
	var line := b.add_unit("line", Vector2i(0, 0))
	var thrall := b.add_unit("bloomborn", Vector2i(1, 1))
	check(b.attack_mode(line, thrall) == "melee", "adjacent units fight in melee")
	var far_thrall := b.add_unit("bloomborn", Vector2i(5, 0))
	check(b.attack_mode(thrall, far_thrall) == "", "allies cannot attack each other")
	check(b.attack_mode(far_thrall, line) == "", "a thrall has no ranged attack")
	check(b.attack_mode(line, far_thrall) == "", "a squad in melee can't shoot at others")
	b.remove_unit(thrall)
	check(b.attack_mode(line, far_thrall) == "ranged", "a line squad shoots at range")


func test_attack_kills_figures_and_squads() -> void:
	var b := field()
	var heavy := b.add_unit("heavy", Vector2i(0, 0))
	var raider := b.add_unit("raider", Vector2i(3, 0))
	b.start()
	var r := b.attack(heavy, raider)
	check(not r.is_empty() and r["damage"] > 0, "the attack lands")
	check(raider.models() < raider.max_models(), "damage kills figures")
	check(heavy.kills == raider.max_models() - raider.models(), "killed figures are credited")
	for i in 20:
		if not raider.is_alive():
			break
		heavy.has_acted = false
		heavy.has_moved = false
		heavy.hp = heavy.max_hp
		b.attack(heavy, raider)
	check(not raider.is_alive(), "the gang is eventually wiped out")
	check(b.fallen.has(raider) and not b.units.has(raider), "wiped-out squads leave the field")
	check(int(b.losses["enemy"]) == raider.max_models(), "all its figures count as losses")
	check(b.winner() == Battle.TEAM_PLAYER, "with no enemies left the player wins")


func test_counterattack() -> void:
	var b := field()
	var line := b.add_unit("line", Vector2i(0, 0))
	var thrall := b.add_unit("bloomborn", Vector2i(1, 0))
	b.start()
	var f := b.forecast(line, thrall)
	check(f["counter"] > 0, "the forecast shows a counterattack")
	var r := b.attack(line, thrall)
	check(r["counter"] > 0 and line.hp < line.max_hp, "a surviving defender strikes back")
	var far := b.add_unit("bloomborn", Vector2i(5, 0))
	b.attack(b.add_unit("scout", Vector2i(0, 3)), far)
	check(b.unit_by_id(far.id) == null or far.hp < far.max_hp, "a target without a ranged weapon cannot answer fire")


func test_artillery_fires_indirectly() -> void:
	var b := field(16, 10)
	var art := b.add_unit("levy_artillery", Vector2i(0, 0))
	check(art != null, "artillery is placed")
	for y in 10:
		b.set_terrain(Vector2i(5, y), "wall")
	var raider := b.add_unit("raider", Vector2i(8, 0))
	var close := b.add_unit("raider", Vector2i(2, 2))
	check(b.attack_mode(art, raider) == "ranged", "artillery fires over walls")
	check(b.attack_mode(art, close) == "", "artillery cannot hit what is too close")
	b.start()
	var before := art.hp
	b.attack(art, raider)
	check(art.hp == before, "nobody answers artillery fire")
	art.has_acted = false
	b.end_turn()
	b.end_turn()
	b.move_unit(art, Vector2i(0, 2))
	check(not b.can_attack(art, raider), "artillery cannot fire after moving")


func test_vehicles_are_large() -> void:
	var b := field()
	var tank := b.add_unit("levy_tank", Vector2i(2, 2))
	check(tank != null, "a tank squadron is placed")
	check(tank.max_models() == 4 and tank.max_hp == 60, "a tank squadron is 4 tanks")
	for c in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)]:
		check(b.unit_at(c) == tank, "the tank covers %s" % c)
	check(b.add_unit("line", Vector2i(3, 3)) == null, "nothing can stand under a tank")
	check(b.add_unit("levy_tank", Vector2i(9, 7)) == null, "a tank cannot hang off the map")
	# A one-cell gap in a wall lets infantry through but not a tank.
	for y in 8:
		if y != 4:
			b.set_terrain(Vector2i(5, y), "wall")
	b.start()
	var line := b.add_unit("line", Vector2i(4, 4))
	check(b.reachable(line).has(Vector2i(6, 4)), "infantry slips through a gap")
	var through := false
	tank.cell = Vector2i(3, 4)
	for c in b.reachable(tank):
		through = through or c.x >= 6
	check(not through, "a tank cannot squeeze through a one-cell gap")


func test_small_arms_barely_scratch_vehicles() -> void:
	var b := field()
	var line := b.add_unit("line", Vector2i(0, 0))
	var heavy := b.add_unit("heavy", Vector2i(0, 2))
	var tank := b.add_unit("levy_tank", Vector2i(4, 0))
	var raider := b.add_unit("raider", Vector2i(4, 4))
	var line_vs_tank := b.damage_estimate(line, tank, "ranged", line.cell, 1.0)
	var heavy_vs_tank := b.damage_estimate(heavy, tank, "ranged", heavy.cell, 1.0)
	check(line_vs_tank < heavy_vs_tank / 3.0, "heavy weapons are what kill tanks")
	check(b.damage_estimate(tank, raider, "ranged", tank.cell, 1.0) > 20.0, "a tank shreds a raider gang")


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
	thrall.hp -= 5
	b.start()
	b.end_turn()
	check(trooper.hp == trooper.max_hp - 4, "spores choke a Levy platoon")
	check(warrior.hp == warrior.max_hp, "Vael-bonded warriors are immune to spores")
	b.end_turn()
	check(thrall.hp == thrall.max_hp - 3, "Bloomborn heal on spores")


func test_spore_node_spreads() -> void:
	var b := field()
	b.add_unit("spore_node", Vector2i(5, 4))
	b.add_unit("line", Vector2i(0, 0))
	b.start()
	b.end_turn()
	b.end_turn()
	check(b.terrain.count("spores") == 1, "a spore node spreads one cell of spores a turn")


func test_brutes_burst_into_spores() -> void:
	var b := field()
	var line := b.add_unit("line", Vector2i(2, 3))
	var brute := b.add_unit("bloom_brute", Vector2i(3, 3))
	brute.hp = 1
	b.start()
	b.attack(line, brute)
	check(not brute.is_alive() and b.terrain_at(Vector2i(3, 3)) == "spores", "shock troops leave spores where they die")
	check(b.terrain.count("spores") == 1, "and nowhere else")


func test_living_guns() -> void:
	var b := field(16, 8)
	var tank := b.add_unit("levy_tank", Vector2i(1, 3))
	var line := b.add_unit("line", Vector2i(5, 0))
	var cannon := b.add_unit("bloom_cannon", Vector2i(10, 3))
	var spitter := b.add_unit("bloom_spitter", Vector2i(9, 0))
	b.set_terrain(Vector2i(6, 3), "wall")
	b.set_terrain(Vector2i(6, 4), "wall")
	b.start()
	b.end_turn()
	check(b.attack(cannon, tank).get("damage", 0) > 0, "a Cannoncap fires over walls")
	check(tank.cells().all(func(c): return b.terrain_at(c) == "spores"), "and leaves spores under its target")
	check(b.attack(spitter, line).get("mode", "") == "ranged", "Spitcaps shoot from afar")
	check(b.terrain_at(line.cell) == "open", "their spit leaves no spores")


func test_bloom_threats_bring_guns() -> void:
	var small := BattlePresets.siege_enemies(World.THREAT_BLOOM, 15.0)
	check(small.has("bloom_spitter") and not small.has("bloom_cannon"), "a small infestation has gunners but no artillery")
	var big := BattlePresets.siege_enemies(World.THREAT_BLOOM, 80.0)
	check(big.count("bloom_cannon") == 2 and big.has("bloom_brute"), "a big one has it all")


func test_flyers_cross_anything() -> void:
	var b := field(16, 8)
	for y in 8:
		b.set_terrain(Vector2i(4, y), "wall")
	var ship := b.add_unit("levy_gunship", Vector2i(1, 3))
	var line := b.add_unit("line", Vector2i(3, 6))
	var foe := b.add_unit("raider", Vector2i(3, 3))
	b.start()
	check(b.reachable(ship).has(Vector2i(6, 3)), "a flyer crosses walls and enemies on the ground")
	check(not b.reachable(line).has(Vector2i(5, 6)), "infantry do not")
	check(b.move_unit(ship, Vector2i(4, 3)) and b.units.has(ship), "it can hover over a wall")
	check(b.unit_cover(ship, ship.cell) == 0, "but finds no cover")
	check(foe.is_alive(), "and nobody is run over")


func test_who_can_hit_a_flyer() -> void:
	var b := field(20, 8)
	var ship := b.add_unit("levy_gunship", Vector2i(5, 3))
	var blade := b.add_unit("vashari_blade", Vector2i(7, 3))
	var cannon := b.add_unit("bloom_cannon", Vector2i(12, 3))
	var gang := b.add_unit("raider", Vector2i(7, 5))
	var gunner := b.add_unit("raider_gunner", Vector2i(9, 5))
	b.set_terrain(Vector2i(8, 5), "wall")
	b.start()
	check(b.attack_mode(blade, ship) == "", "ground melee can't reach a flyer")
	check(b.attack_mode(cannon, ship) == "", "nor can indirect fire")
	check(b.attack_mode(gang, ship) == "ranged", "small arms can, even from next to it")
	check(b.attack_mode(gunner, ship) == "ranged", "and walls don't hide it")
	check(b.attack_mode(ship, blade) == "ranged" and not b.is_pinned(ship, ship.cell), "melee doesn't pin it")
	var on_ground := b.damage_estimate(gang, ship, "ranged", gang.cell, 1.0)
	check(is_equal_approx(on_ground, 16 * b.data.rule("vs_flyer_factor") - ship.armour()), "ordinary guns lose some power")
	var heavy := b.damage_estimate(gunner, ship, "ranged", gunner.cell, 1.0)
	check(heavy > on_ground * 2.0 and heavy < ship.max_hp * 0.6, "anti-vehicle guns lose less")
	var line := b.add_unit("line", Vector2i(9, 0))
	var seekers := b.make_unit("line")
	seekers.fit_out(b.data, "line_seekers", "")
	seekers.cell = line.cell
	b.units.erase(line)
	b.units.append(seekers)
	check(b.damage_estimate(seekers, ship, "ranged", seekers.cell, 1.0) > b.damage_estimate(line, ship, "ranged", line.cell, 1.0) * 1.8, "anti-air guns lose nothing")


func test_skimmers_hit_and_run() -> void:
	var b := field(24, 8)
	var line := b.add_unit("line", Vector2i(2, 3))
	var skimmer := b.add_unit("vashari_skimmer", Vector2i(13, 3))
	b.start()
	b.end_turn()
	check(b.move_unit(skimmer, Vector2i(8, 3)) and skimmer.move_left() == 5, "a Skimmer keeps the movement it didn't use")
	b.attack(skimmer, line)
	check(not b.reachable(skimmer).has(Vector2i(14, 3)), "it can't outrun its speed")
	check(b.move_unit(skimmer, Vector2i(13, 3)) and skimmer.is_done(), "but gets away after shooting")
	check(not b.can_move(skimmer), "and then it is done")
	b.end_turn()
	b.end_turn()
	check(skimmer.move_left() == 10, "rested for the next turn")
	BattleAI.act(b, skimmer)
	check(skimmer.has_acted and b.unit_distance(skimmer, skimmer.cell, line) > 6.0, "the AI strikes and withdraws")


func test_helpless_squads_flee_from_flyers() -> void:
	var b := field(16, 8)
	b.add_unit("levy_gunship", Vector2i(2, 3))
	var blade := b.add_unit("vashari_blade", Vector2i(9, 3))
	var born := b.add_unit("bloomborn", Vector2i(9, 6))
	b.start()
	b.end_turn()
	BattleAI.act(b, blade)
	BattleAI.act(b, born)
	check(blade.fleeing and not born.fleeing, "those who can't touch a flyer run, but the Bloom never does")


func test_flak_is_for_flyers() -> void:
	var b := field(16, 8)
	var flak := b.add_unit("levy_flak", Vector2i(1, 3))
	var skimmer := b.add_unit("vashari_skimmer", Vector2i(7, 3))
	var gang := b.add_unit("raider", Vector2i(7, 4))
	b.start()
	check(b.forecast(flak, skimmer)["destroys"], "a flak battery swats Skimmers")
	check(b.forecast(flak, gang)["damage"] < 15, "but does little to infantry")


func test_drifters_trail_and_shed() -> void:
	var b := field(16, 8)
	var drifter := b.add_unit("bloom_drifter", Vector2i(7, 3))
	var line := b.add_unit("line", Vector2i(6, 3))
	var ship := b.add_unit("levy_gunship", Vector2i(8, 3))
	b.start()
	check(b.attack_mode(line, drifter) == "melee" and b.is_pinned(line, line.cell), "a Drifter hangs low enough to grapple and be struck")
	check(b.attack_mode(drifter, ship) == "melee", "and grabs other flyers")
	b.end_turn()
	b.end_turn()
	check(b.terrain.count("spores") == 9, "it sheds spores all around")
	b.terrain.fill("open")
	drifter.hp = 1
	b.attack(line, drifter)
	check(not drifter.is_alive() and b.terrain.count("spores") == 9, "and bursts the same way")


func carrier_field() -> Dictionary:
	var b := field(20, 8)
	var out := {"battle": b, "craft": b.add_unit("stormcraft", Vector2i(2, 3)), "line": b.add_unit("line", Vector2i(1, 3)),
		"foe": b.add_unit("raider", Vector2i(12, 3))}
	b.start()
	return out


func test_stormcraft_carries_a_squad() -> void:
	var s := carrier_field()
	var b: Battle = s["battle"]
	var craft: BattleUnit = s["craft"]
	var line: BattleUnit = s["line"]
	var trooper := b.add_unit("levy_trooper", Vector2i(1, 4))
	check(not b.can_board(trooper, craft), "only the Order's own squads board")
	check(b.board(line, craft) and not b.units.has(line) and b.aboard() == [line], "a squad climbs aboard")
	check(b.move_unit(craft, Vector2i(9, 3)), "and is flown off")
	check(b.unload(craft, Vector2i(11, 3)) and line.cell == Vector2i(11, 3), "it can be set down at once")
	check(not b.can_attack(line, s["foe"]), "but has spent its turn boarding")
	s = carrier_field()
	b = s["battle"]
	craft = s["craft"]
	line = s["line"]
	b.board(line, craft)
	b.end_turn()
	check(b.unload_cells(craft).is_empty(), "nobody lands on the enemy's turn")
	b.end_turn()
	b.move_unit(craft, Vector2i(9, 3))
	check(not b.unload(craft, Vector2i(14, 3)), "a squad lands next to the craft")
	check(b.unload(craft, Vector2i(11, 3)) and not b.can_move(line), "having used its move")
	check(b.can_attack(line, s["foe"]) and b.can_attack(craft, s["foe"]), "but both can attack")


func test_a_crash_costs_half_the_squad() -> void:
	var s := carrier_field()
	var b: Battle = s["battle"]
	b.board(s["line"], s["craft"])
	b.end_turn()
	s["craft"].hp = 1
	s["foe"].cell = Vector2i(6, 3)
	b.attack(s["foe"], s["craft"])
	check(b.units.has(s["line"]) and s["line"].models() == 4, "half the squad crawls from the wreck")
	check(b.losses["order"] == 5, "the others are counted, and so is the craft")
	s = carrier_field()
	b = s["battle"]
	b.board(s["line"], s["craft"])
	b.end_turn()
	for c in s["craft"].cells():
		b.set_terrain(c, "water")
	s["craft"].hp = 1
	s["foe"].cell = Vector2i(6, 3)
	b.attack(s["foe"], s["craft"])
	check(b.fallen.has(s["line"]) and b.winner() == Battle.TEAM_ENEMY, "over water nobody does")


func test_ai_sets_a_squad_down() -> void:
	var s := carrier_field()
	var b: Battle = s["battle"]
	b.board(s["line"], s["craft"])
	b.end_turn()
	b.end_turn()
	BattleAI.act(b, s["craft"])
	check(b.units.has(s["line"]) and s["line"].has_acted, "the AI lands the squad and lets it fight")


func test_strainkeeper_heals() -> void:
	var b := field()
	var keeper := b.add_unit("line", Vector2i(0, 0), "strainkeeper")
	var line := b.add_unit("line", Vector2i(1, 0))
	var tank := b.add_unit("levy_tank", Vector2i(0, 1))
	check(tank != null, "the tank fits")
	b.add_unit("raider", Vector2i(9, 7))
	line.hp = 10
	tank.hp = 10
	b.start()
	check(not b.can_heal(keeper, tank), "a Strainkeeper cannot heal a tank")
	check(not b.can_heal(line, line), "a squad without one cannot heal")
	check(b.heal(keeper, line) and line.hp == 16 and line.models() == 3, "a Strainkeeper puts fallen figures back on their feet")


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


## A squad down to its last figure, `gap` cells from a full line squad, on
## the enemy's turn.
func last_one(type: String, gap: int, x := 3) -> Dictionary:
	var b := field(16, 8)
	var out := {"battle": b, "line": b.add_unit("line", Vector2i(x, 3)), "weak": b.add_unit(type, Vector2i(x + gap, 3)), "blows": []}
	out["weak"].hp = out["weak"].hp_per_model()
	b.start()
	b.end_turn()
	b.struck.connect(func(attacker, _t, _m, _hp): if attacker == out["weak"]: out["blows"].append(attacker))
	return out


func test_the_bloom_never_flees() -> void:
	for gap in [1, 4]:
		var s := last_one("bloomborn", gap)
		BattleAI.act(s["battle"], s["weak"])
		check(s["blows"].size() == 1 and not s["weak"].fleeing, "one last Bloomborn attacks from %d cells away" % gap)


func test_broken_squads_flee_the_field() -> void:
	for type in ["raider", "raider_gunner", "vashari_blade"]:
		var s := last_one(type, 3)
		var b: Battle = s["battle"]
		var weak: BattleUnit = s["weak"]
		var hp := weak.hp
		var turns := 0
		while b.units.has(weak) and turns < 10:
			BattleAI.act(b, weak)
			check(weak.fleeing, "%s runs" % type)
			b.end_turn()
			b.end_turn()
			turns += 1
		check(b.fled.has(weak) and not b.fallen.has(weak) and weak.hp == hp, "%s gets away alive" % type)
		check(turns > 1, "but not before the player has had a turn to stop it")
		check(s["blows"].is_empty(), "without a fight")
		check(b.winner() == Battle.TEAM_PLAYER, "and with nobody left the player wins")


func test_squads_with_fight_left_do_not_flee() -> void:
	var s := last_one("raider", 1)
	s["weak"].hp = s["weak"].max_hp
	BattleAI.act(s["battle"], s["weak"])
	check(s["blows"].size() == 1 and not s["weak"].fleeing, "a full gang fights")
	s = last_one("raider", 1)
	s["line"].hp = 1
	s["weak"].hp = s["weak"].max_hp / 4
	BattleAI.act(s["battle"], s["weak"])
	check(s["blows"].size() == 1 and not s["weak"].fleeing, "a broken one still takes an easy kill")


func test_fleeing_squads_do_not_come_back() -> void:
	var s := last_one("raider", 3)
	var b: Battle = s["battle"]
	s["weak"].hp = s["weak"].max_hp / 4
	BattleAI.act(b, s["weak"])
	check(s["weak"].fleeing, "it runs")
	s["line"].hp = 1
	s["line"].cell = s["weak"].cell + Vector2i(-1, 0)
	s["weak"].has_moved = false
	s["weak"].has_acted = false
	check(BattleAI._has_good_fight(b, s["weak"]), "an easy kill comes along")
	BattleAI.act(b, s["weak"])
	check(s["weak"].fleeing and s["blows"].is_empty(), "but it keeps running")


func test_cornered_squads_fight() -> void:
	var s := last_one("raider", 1)
	var at: Vector2i = s["weak"].cell
	for d in Battle.DIRS:
		if s["battle"].unit_at(at + d) == null:
			s["battle"].set_terrain(at + d, "wall")
	BattleAI.act(s["battle"], s["weak"])
	check(s["blows"].size() == 1, "with no way out a broken squad attacks")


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


func test_order_squads_outpace_the_levy() -> void:
	var d := CombatData.load_default()
	check(not d.units.has("strainkeeper"), "Strainkeepers are not a unit of their own")
	check(d.units["heavy"]["move"] == d.units["line"]["move"], "heavies keep up with the line")
	for t in d.unit_ids_for_side("order"):
		check(d.units[t]["move"] > d.units["levy_trooper"]["move"], "%s is faster than a Levy platoon" % t)


func test_old_layouts_with_strainkeepers_load() -> void:
	var b := field()
	b.add_unit("line", Vector2i(3, 3))
	var saved := b.to_dict()
	saved["units"][0]["type"] = "strainkeeper"
	var u := Battle.from_dict(saved).unit_at(Vector2i(3, 3))
	check(u != null and u.type_id == "line" and u.has_trait("heal"), "they become line squads with one attached")


func test_range_shown_matches_what_can_be_shot() -> void:
	for type in ["line", "heavy", "levy_tank", "levy_artillery"]:
		var b := field(24, 12)
		var u := b.add_unit(type, Vector2i(2, 5))
		for y in range(3, 7):
			b.set_terrain(Vector2i(6, y), "wall")
		b.add_unit("levy_trooper", Vector2i(4, 8))
		var shown := b.cells_in_range(u, u.cell)
		var ok := true
		for y in b.height:
			for x in b.width:
				var t := b.add_unit("raider", Vector2i(x, y))
				if t == null:
					continue
				if not b.units_adjacent(u, u.cell, t):
					ok = ok and (b.attack_mode(u, t) == "ranged") == shown.get(t.cell, false)
				b.remove_unit(t)
		check(ok and not shown.is_empty(), "the range shown for %s is its real one" % type)
	var melee := field()
	check(melee.cells_in_range(melee.add_unit("bloomborn", Vector2i(3, 3)), Vector2i(3, 3)).is_empty(), "melee units have no range")


func test_moved_units_know_if_they_can_still_act() -> void:
	var b := field(24, 8)
	var line := b.add_unit("line", Vector2i(0, 0))
	var raider := b.add_unit("raider", Vector2i(23, 7))
	b.start()
	b.move_unit(line, Vector2i(1, 0))
	check(not line.is_done() and not b.has_use_for_action(line), "nobody in reach yet")
	raider.cell = Vector2i(4, 0)
	check(b.has_use_for_action(line), "now there is")
	b.attack(line, raider)
	check(not b.has_use_for_action(line), "and only until it has attacked")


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


func test_moves_report_their_path() -> void:
	var b := Battle.create(8, 5)
	var u := b.add_unit("line", Vector2i(1, 2))
	b.add_unit("raider", Vector2i(7, 2))
	b.set_terrain(Vector2i(2, 2), "wall")
	b.start()
	var paths := []
	b.moved.connect(func(_u, path): paths.append(path))
	check(b.move_unit(u, Vector2i(3, 2)), "the squad can get around the wall")
	check(paths.size() == 1 and paths[0][0] == Vector2i(1, 2) and paths[0][-1] == Vector2i(3, 2), "the path runs from start to end")
	for i in range(1, paths[0].size()):
		check(Battle.is_adjacent(paths[0][i - 1], paths[0][i]) and b.is_passable(paths[0][i]), "each step is to a free neighbour")


func test_ways_round_do_not_cut_corners() -> void:
	var b := field()
	for y in b.height:
		b.set_terrain(Vector2i(3, y), "wall")
	b.set_terrain(Vector2i(3, 2), "open")
	b.set_terrain(Vector2i(2, 2), "wall")
	b.set_terrain(Vector2i(4, 2), "wall")
	check(not b.path_distances([Vector2i(0, 0)] as Array[Vector2i]).has(Vector2i(5, 2)), "a gap that nobody can walk through is no way round")


func test_units_have_drawings() -> void:
	for t in CombatData.load_default().unit_ids():
		check(Sprites.unit(t, 20, Color.RED) != null, "%s has a drawing" % t)


func test_veterans_hit_harder() -> void:
	var b := field(14, 8)
	var line := b.add_unit("line", Vector2i(0, 0))
	var raider := b.add_unit("raider", Vector2i(3, 0))
	var green := b.damage_estimate(line, raider, "ranged", line.cell, 1.0)
	var charge := b.damage_estimate(line, raider, "melee", line.cell, 1.0)
	var taken := b.damage_estimate(raider, line, "ranged", raider.cell, 1.0)
	line.veterans = 1.0
	check(is_equal_approx(b.damage_estimate(line, raider, "ranged", line.cell, 1.0), green * 1.2), "a squad of veterans shoots 20% harder")
	check(is_equal_approx(b.damage_estimate(line, raider, "melee", line.cell, 1.0), charge * 1.2), "and charges 20% harder")
	check(is_equal_approx(b.damage_estimate(raider, line, "ranged", raider.cell, 1.0), taken), "but is no harder to hurt")
	line.veterans = 0.5
	check(is_equal_approx(b.damage_estimate(line, raider, "ranged", line.cell, 1.0), green * 1.1), "half veterans, half the bonus")
	var copy := Battle.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
	check(is_equal_approx(copy.unit_at(Vector2i(0, 0)).veterans, 0.5), "a saved battle remembers the veterans")


func test_captain_commands_nearby_squads() -> void:
	var b := field(14, 8)
	var line := b.add_unit("line", Vector2i(0, 0))
	var raider := b.add_unit("raider", Vector2i(4, 0))
	var alone := b.damage_estimate(line, raider, "ranged", line.cell, 1.0)
	var captain := b.add_unit("captain", Vector2i(0, 2))
	check(captain.max_models() == 4, "a Captain's retinue is 4 figures")
	check(is_equal_approx(b.damage_estimate(line, raider, "ranged", line.cell, 1.0), alone * 1.15),
		"a squad within 2 cells of its Captain does 15% more damage")
	check(alone < b.damage_estimate(line, raider, "ranged", line.cell, 1.0), "command raises damage")
	captain.cell = Vector2i(0, 5)
	check(is_equal_approx(b.damage_estimate(line, raider, "ranged", line.cell, 1.0), alone), "out of range, no bonus")
	var levy := b.add_unit("levy_trooper", Vector2i(1, 5))
	check(not b.is_commanded(levy, levy.cell), "a Captain commands only the Order")
	check(not b.is_commanded(captain, captain.cell), "a Captain does not command themselves")


func test_levy_platoons_are_large() -> void:
	var d := CombatData.load_default()
	var b := field()
	var platoon := b.add_unit("levy_trooper", Vector2i(0, 0))
	check(platoon.max_models() == 25, "a Levy platoon is 25 troopers")
	check(int(d.units["levy_trooper"]["hp_per_model"]) < int(d.units["line"]["hp_per_model"]), "a trooper is frailer than a warrior")
