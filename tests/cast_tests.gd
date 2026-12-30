extends SceneTree
## Headless tests for the people of the other factions and dealings with them.
## Run: godot --headless --path . -s tests/cast_tests.gd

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


func make_state(rng_seed := 42) -> GameState:
	var s := CampaignSettings.new()
	s.apply_preset("Full Charter (easy)")
	s.rng_seed = rng_seed
	return GameState.new_campaign(s)


func test_every_faction_has_people_and_a_neutral_start() -> void:
	var cast := make_state().order.cast
	check(cast.people.size() == 21, "the campaign opens with 21 people")
	for faction in [Factions.ASSEMBLY] + Factions.ORDER:
		check(cast.of(faction).size() == 3, "%s has three" % faction)
		check(is_equal_approx(cast.standing(faction), Cast.baseline(faction)), "%s starts at its baseline" % faction)
		check((cast.leader(faction) != null) == (faction != Factions.SISTERS), "%s has a leader, unless it is many orders" % faction)
	for c in cast.people:
		check(c.traits.size() == 2 and c.traits.all(func(t): return Cast.data()["traits"].has(t)), "%s has two known traits" % c.name)
		check(not c.friends.is_empty() or not c.rivals.is_empty(), "%s knows somebody" % c.name)
		check(not c.friends.any(func(id): return c.rivals.has(id)), "nobody is both friend and rival of %s" % c.name)
		for id in c.friends:
			check(cast.person(id).friends.has(c.id), "friendship goes both ways")


func test_the_navy_answers_a_new_order() -> void:
	for rng_seed in 20:
		var gs := make_state(rng_seed + 1)
		check(gs.order.opinions[Factions.NAVY] >= Navy.CALL_AT, "the Navy starts out just willing to come")


func test_influence_weighs_opinions() -> void:
	var cast := make_state().order.cast
	var before := cast.standing(Factions.NAVY)
	cast.leader(Factions.NAVY).opinion += 10.0
	var by_leader := cast.standing(Factions.NAVY) - before
	cast.leader(Factions.NAVY).opinion -= 10.0
	cast.of(Factions.NAVY)[2].opinion += 10.0
	check(by_leader > (cast.standing(Factions.NAVY) - before) * 2.0, "the leader counts for much more")


func test_gifts_depend_on_who_gets_them() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var greedy := cast.person(2)
	var rival := cast.person(1)
	var before := [greedy.opinion, rival.opinion]
	var credits := gs.order.credits
	check(cast.send_gift(gs, greedy) and is_equal_approx(greedy.opinion, before[0] + 12.0), "gifts count double with the greedy")
	check(rival.opinion < before[1] and gs.order.credits == credits - 100, "their rival minds, and it costs credits")
	check(is_equal_approx(cast.gift_effect(greedy), 6.0), "a second gift within a year does half as much")
	var principled := cast.person(3)
	var was := principled.opinion
	cast.send_gift(gs, principled)
	check(principled.opinion < was, "the principled take offence")
	check(not cast.send_gift(gs, cast.person(5)), "there are two audiences a month")
	gs.end_turn()
	check(cast.audiences_left == 2, "and new ones the next")


func test_keeping_a_promise_earns_a_debt() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var c := cast.person(5)
	var was := c.opinion
	var r := cast.make_request(gs, c, "materiel")
	gs.order.materiel = 0
	cast.accept(gs, r)
	check(not cast.deliver(gs, r), "you can't send what you don't have")
	gs.order.materiel = 500
	check(cast.deliver(gs, r) and gs.order.materiel == 500 - r["amount"], "goods are delivered from the stores")
	check(c.debts == 1 and c.opinion > was and cast.requests.is_empty(), "and leave them in your debt")
	was = gs.order.vael_cultures
	var sister := cast.person(16)
	sister.debts = 1
	check(cast.call_in_debt(gs, sister) and gs.order.vael_cultures == was + 2 and sister.debts == 0, "a debt is settled once")
	check(not cast.call_in_debt(gs, sister), "and only once")


func test_breaking_a_threat_keeps_the_promise() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var r := cast.make_request(gs, cast.person(4), "relieve")
	cast.accept(gs, r)
	var hawk := cast.person(8).opinion
	gs._reward_broken_threat(gs.sector.get_world(r["world"]))
	check(cast.person(4).debts == 1 and cast.requests.is_empty(), "relieving the world keeps your word")
	check(cast.person(8).opinion > hawk, "and hawks approve")


func test_garrisons_are_counted_by_the_month() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var r := cast.make_request(gs, cast.person(1), "garrison")
	r["world"] = gs.order.home_world
	cast.accept(gs, r)
	for i in Cast.GARRISON_MONTHS:
		check(cast.person(1).debts == 0, "not before the time is up")
		gs.month_index += 1
		cast.month = gs.month_index
		cast._advance_requests(gs)
	check(cast.person(1).debts == 1, "cohorts on the ground count")


func test_broken_and_ignored_promises() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var c := cast.person(14)
	var r := cast.make_request(gs, c, "credits")
	cast.accept(gs, r)
	var was := c.opinion
	cast.month = r["due"]
	cast._advance_requests(gs)
	check(cast.requests.is_empty() and is_equal_approx(c.opinion, was - 15.0), "a missed deadline is a broken word")
	r = cast.make_request(gs, c, "credits")
	was = c.opinion
	cast.month = r["due"] + 1
	cast._advance_requests(gs)
	check(cast.requests.is_empty() and is_equal_approx(c.opinion, was - 3.0), "an unanswered letter costs a little")


func test_shunning_someone() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var r := cast.make_request(gs, cast.person(1), "shun")
	check(r["target"] == 2, "people ask you to shun their rivals")
	cast.accept(gs, r)
	cast.month = r["due"]
	cast._advance_requests(gs)
	check(cast.person(1).debts == 1, "staying away to the end keeps the promise")
	r = cast.make_request(gs, cast.person(1), "shun")
	cast.accept(gs, r)
	var was := cast.person(1).opinion
	cast.audiences_left = 2
	cast.send_gift(gs, cast.person(2))
	check(cast.requests.is_empty() and cast.person(1).opinion < was - 20.0, "a gift to the rival breaks it, twice as badly with the proud")


func test_leaving_a_world_to_the_vashari() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var r := cast.make_request(gs, cast.person(19), "leave")
	check(r["world"] == "mareth", "they ask about a world they threaten")
	cast.accept(gs, r)
	var was := cast.person(19).opinion
	gs._reward_broken_threat(gs.sector.get_world("mareth"))
	check(cast.requests.is_empty() and cast.person(19).opinion < was - 20.0, "driving them off breaks the promise")
	gs = make_state()
	cast = gs.order.cast
	cast.accept(gs, cast.make_request(gs, cast.person(19), "leave"))
	gs.order.ships[0].location = "mareth"
	var orbit := gs.prepare_orbit("mareth")
	AutoBattle.for_orbit(orbit).run()
	gs.resolve_orbit(orbit)
	check(cast.requests.is_empty() and cast.person(19).debts == 0, "and so does fighting their fleet")


func test_the_secret_truce() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	cast.person(20).debts = 1
	check(not cast.call_in_debt(gs, cast.person(20)), "someone who despises you won't settle a debt")
	cast.person(20).opinion = 40.0
	check(cast.call_in_debt(gs, cast.person(20)) and cast.has_truce(), "a Vashari debt buys a truce")
	check(not gs.sector.get_world("mareth").has_threat(), "they leave the worlds they threaten")
	check(gs.sector.get_world("mareth").fleet.is_empty(), "and take their fleet with them")
	var standing := gs.order.charter_standing
	for i in 1000:
		cast._risk_the_truce(gs)
	check(gs.order.charter_standing == standing - 10.0, "being found out costs standing")
	for i in 400:
		gs._spawn_threat()
	check(not gs.sector.all_worlds().any(func(w): return w.threat_kind == World.THREAT_VASHARI), "and they start nothing new")
	cast.month = cast.truce_until + 1
	check(not cast.has_truce(), "until it runs out")


func test_other_debts() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	for c in cast.people:
		c.debts = 1
	var ship := gs.order.ships[0]
	check(cast.debt_problem(gs, cast.person(10)) != "", "the Gatewrights need a ship under way")
	gs.move_ship(ship, "wendel")
	var months := ship.months_to_arrive
	cast.call_in_debt(gs, cast.person(11))
	check(ship.months_to_arrive == months - 1 and ship.is_travelling(), "they speed it up")
	gs.end_turn()
	var world := gs.sector.get_world("ilken")
	world.threat = 25.0
	cast.call_in_debt(gs, cast.person(9))
	check(world.threat == 5.0, "the Navy sweeps the lanes")
	gs.end_turn()
	var stores := gs.order.materiel
	cast.call_in_debt(gs, cast.person(13))
	check(gs.order.materiel == stores + 150, "a leader can do half as much again")
	cast.person(4).opinion = 10.0
	check(not cast.call_in_debt(gs, cast.person(4)), "nobody who despises you honours a debt")


func test_backing_a_challenger() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var old := cast.leader(Factions.LEVY)
	var rival := cast.person(6)
	rival.influence = 10.0
	old.influence = 1.0
	check(not cast.back(gs, rival), "there is nothing to back without a contest")
	var sides: Array[int] = [old.id, rival.id]
	cast._start_contest(gs, Factions.LEVY, sides)
	gs.order.renown = 40
	check(cast.back(gs, rival) and not cast.back(gs, old), "you can take one side")
	for i in Cast.CONTEST_MONTHS:
		cast._advance_contests(gs)
	check(cast.leader(Factions.LEVY) == rival and rival.debts == 1, "a winner you backed owes you")
	check(old.post == "Colonel of the Durn Regiments" and not old.leader, "and the loser trades places")
	check(cast.contests.is_empty(), "the contest is over")


func test_deaths_leave_no_gaps() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	var heir_post := cast.person(3).post
	cast.kill(gs, cast.person(3))
	check(cast.person(3) == null and cast.of(Factions.ASSEMBLY).any(func(c): return c.post == heir_post), "someone new takes the post")
	cast.kill(gs, cast.leader(Factions.NAVY))
	check(cast.contests.has(Factions.NAVY), "a leader's death starts a contest")
	for i in Cast.CONTEST_MONTHS:
		cast._advance_contests(gs)
	check(cast.leader(Factions.NAVY) != null and cast.of(Factions.NAVY).size() == 3, "which finds a new one")
	cast.kill(gs, cast.leader(Factions.VASHARI))
	check(cast.leader(Factions.VASHARI) != null and cast.of(Factions.VASHARI).size() == 3, "the Vashari don't argue about it")


func test_a_century_holds_together() -> void:
	for rng_seed in [1, 2, 3]:
		var gs := make_state(rng_seed)
		var cast := gs.order.cast
		var letters := 0
		var asked := 0
		for i in 1200:
			gs.end_turn()
			for r in cast.unanswered():
				asked += 1
				if i % 3 == 0:
					cast.refuse(gs, r)
				else:
					cast.accept(gs, r)
			if not cast.people.is_empty() and i % 5 == 0:
				cast.send_gift(gs, cast.people[i % cast.people.size()])
		letters = cast._next_request
		check(cast.people.size() == 21, "there are always 21 people")
		for faction in Factions.ORDER:
			check(cast.of(faction).filter(func(c): return c.leader).size() <= 1, "never two leaders")
			check(faction == Factions.SISTERS or cast.leader(faction) != null or cast.contests.has(faction), "a leader, or a fight over it")
			check(cast.standing(faction) >= 0.0 and cast.standing(faction) <= 100.0, "opinions stay in range")
		for c in cast.people:
			for id in c.friends + c.rivals:
				check(cast.person(id) != null, "no ties to the dead")
		print("  seed %d: %d letters, %d of the opening cast left, %d leaderships contested, opinions %s" % [rng_seed, letters,
			cast.people.filter(func(c): return c.id <= 21).size(),
			gs.chronicle.filter(func(l): return l.contains("contest the post")).size(),
			str(Factions.ORDER.map(func(f): return roundi(cast.standing(f))))])


func test_everything_survives_saving() -> void:
	var gs := make_state()
	var cast := gs.order.cast
	for kind in ["shun", "relieve"]:
		cast.accept(gs, cast.make_request(gs, cast.person(1), kind))
	cast.make_request(gs, cast.person(9), "materiel")
	var sides: Array[int] = [13, 14]
	cast._start_contest(gs, Factions.TECHGUILDS, sides)
	cast.send_gift(gs, cast.person(5))
	var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(JSON.stringify(copy.order.cast.to_dict()) == JSON.stringify(cast.to_dict()), "a save keeps the whole cast")
	for i in 30:
		gs.end_turn()
		copy.end_turn()
	check(copy.chronicle == gs.chronicle and copy.order.cast.people.size() == cast.people.size(), "and the campaign goes on the same way")
	for c in cast.people:
		check(is_equal_approx(copy.order.cast.person(c.id).opinion, c.opinion), "with everyone thinking the same")
