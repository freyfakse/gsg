class_name BattleAI
extends RefCounted
## A simple opponent: each squad heals a badly hurt neighbour if it can,
## otherwise moves to wherever it gets the best trade (damage dealt against
## counterattack taken, preferring cover), and if nothing is in reach, closes
## on the nearest enemy. A squad that can attack does, however bad the trade,
## unless its nerve has broken: then it only takes good trades, and otherwise
## runs for the edge of the field and never turns back. If it can't get
## away it fights. So does one left with nobody it could ever harm. Artillery
## fires from where it stands when it can. Hit-and-run units strike, then use
## the rest of their movement to get away.

## Score of standing in cover, per percent of cover.
const COVER_WEIGHT := 0.05
## How much the AI minds taking a counterattack, against dealing damage.
const COUNTER_WEIGHT := 0.8
const DESTROY_BONUS := 10.0
## How much a hit-and-run unit minds each step it won't have for getting away.
const STEP_WEIGHT := 1.0


## Plays every unit of the team whose turn it is, then ends the turn.
static func take_turn(battle: Battle) -> void:
	for u in battle.team_units(battle.turn_team):
		if not u.is_alive() or battle.winner() != "":
			continue
		act(battle, u)
	battle.end_turn()


static func act(battle: Battle, u: BattleUnit) -> void:
	_fight_or_flee(battle, u)
	if u.has_trait("hit_and_run") and u.has_acted and battle.units.has(u):
		_withdraw(battle, u)
	if u.passenger and battle.units.has(u):
		_set_down(battle, u)


## Lands the squad aboard a carrier where it can do the most, and lets it fight.
static func _set_down(battle: Battle, craft: BattleUnit) -> void:
	var u := craft.passenger
	var best := Battle.NOWHERE
	var best_score := -INF
	for c in battle.unload_cells(craft):
		var score: float = _best_attack_from(battle, u, c)["score"] + _cover_score(battle, u, c)
		if score > best_score:
			best_score = score
			best = c
	if best != Battle.NOWHERE and battle.unload(craft, best) and battle.can_act(u):
		_fight_or_flee(battle, u)


static func _fight_or_flee(battle: Battle, u: BattleUnit) -> void:
	var here := _best_attack_from(battle, u, u.cell)
	if u.fleeing or (_wants_out(battle, u) and not _has_good_fight(battle, u)):
		if _try_flee(battle, u):
			return
	if u.fleeing:
		# Its way out is blocked: it lashes out, but doesn't go looking for a fight.
		if here["target"] != null:
			battle.attack(u, here["target"])
		return
	# A squad with a good shot takes it rather than tend the wounded.
	if here["score"] < u.heal_amount(battle.data) and _try_heal(battle, u):
		return
	if u.is_indirect():
		# Artillery cannot fire after moving: shoot if it can, else reposition.
		if here["target"] != null:
			battle.attack(u, here["target"])
		elif battle.can_move(u):
			battle.move_unit(u, _closest_cell_to_enemy(battle, u))
		return
	var best_cell := u.cell
	var any_attack: bool = here["target"] != null
	var best_score: float = here["score"] + _cover_score(battle, u, u.cell) if any_attack else -INF
	if battle.can_move(u):
		var costs := battle.reachable(u)
		battle.begin_scan()
		for c in costs:
			var opt := _best_attack_from(battle, u, c)
			if opt["target"] == null:
				continue
			any_attack = true
			var score: float = opt["score"] + _cover_score(battle, u, c)
			if u.has_trait("hit_and_run"):
				score -= costs[c] * STEP_WEIGHT
			if score > best_score:
				best_score = score
				best_cell = c
		battle.end_scan()
		if not any_attack:
			best_cell = _closest_cell_to_enemy(battle, u)
	if best_cell != u.cell:
		battle.move_unit(u, best_cell)
	var opt := _best_attack_from(battle, u, u.cell)
	if opt["target"] != null:
		battle.attack(u, opt["target"])


static func _wants_out(battle: Battle, u: BattleUnit) -> bool:
	if u.is_shaken():
		return true
	return u.can_break() and not battle.units.any(func(t): return battle.are_enemies(u, t) and u.can_harm(t))


## Moves as far as possible from every enemy that could harm the unit.
static func _withdraw(battle: Battle, u: BattleUnit) -> void:
	if not battle.can_move(u):
		return
	var threats := battle.units.filter(func(t): return battle.are_enemies(u, t) and t.can_harm(u))
	if threats.is_empty():
		return
	var room := func(c: Vector2i) -> float:
		return threats.map(func(t): return battle.unit_distance(u, c, t)).min()
	var best := u.cell
	var best_room: float = room.call(u.cell)
	for c in battle.reachable(u):
		var r: float = room.call(c)
		if r > best_room:
			best_room = r
			best = c
	if best != u.cell:
		battle.move_unit(u, best)


## Whether some attack this turn would hurt the enemy more than the squad,
## and more than a scratch.
static func _has_good_fight(battle: Battle, u: BattleUnit) -> bool:
	var cells := [u.cell]
	if battle.can_move(u) and not u.is_indirect():
		cells = battle.reachable(u).keys()
	battle.begin_scan()
	var found := cells.any(func(c): return _best_attack_from(battle, u, c)["score"] > Battle.MIN_DAMAGE)
	battle.end_scan()
	return found


## Leaves the field from its edge, or else runs towards it.
static func _try_flee(battle: Battle, u: BattleUnit) -> bool:
	if battle.exit_from(u, u.cell) != u.cell:
		battle.break_and_run(u)
		return battle.flee(u)
	if not battle.can_move(u):
		return false
	var exits: Array[Vector2i] = []
	for y in battle.height:
		for x in battle.width:
			var c := Vector2i(x, y)
			if ((u.is_flyer() and not battle.roofed) or battle.is_passable(c)) and battle.exit_from(u, c) != c:
				exits.append(c)
	var goal := _closest_cell(battle, u, battle.path_distances(exits, u.is_flyer()))
	if goal == u.cell:
		return false
	battle.break_and_run(u)
	return battle.move_unit(u, goal)


static func _try_heal(battle: Battle, u: BattleUnit) -> bool:
	if not u.has_trait("heal"):
		return false
	var worst: BattleUnit = null
	for other in battle.units:
		if battle.can_heal(u, other) and float(other.hp) / other.max_hp < 0.7:
			if worst == null or float(other.hp) / other.max_hp < float(worst.hp) / worst.max_hp:
				worst = other
	return worst != null and battle.heal(u, worst)


## The best trade the unit could make standing at `cell`.
static func _best_attack_from(battle: Battle, u: BattleUnit, cell: Vector2i) -> Dictionary:
	var best := {"score": -INF, "target": null}
	for t in battle.units:
		var f := battle.forecast(u, t, cell)
		if f.is_empty():
			continue
		var score: float = f["damage"] - COUNTER_WEIGHT * f["counter"]
		if f["destroys"]:
			score += DESTROY_BONUS
		if score > best["score"]:
			best = {"score": score, "target": t}
	if best["target"] == null:
		best["score"] = 0.0
	return best


static func _cover_score(battle: Battle, u: BattleUnit, cell: Vector2i) -> float:
	return battle.unit_cover(u, cell) * COVER_WEIGHT


static func _closest_cell_to_enemy(battle: Battle, u: BattleUnit) -> Vector2i:
	var enemies := battle.units.filter(func(t): return battle.are_enemies(u, t))
	var prey := enemies.filter(func(t): return u.can_harm(t))
	var sources: Array[Vector2i] = []
	for t in (enemies if prey.is_empty() else prey):
		sources.append_array(t.cells())
	return _closest_cell(battle, u, battle.path_distances(sources, u.is_flyer()))


## The cell in reach with the lowest value in a field of distances.
static func _closest_cell(battle: Battle, u: BattleUnit, field: Dictionary) -> Vector2i:
	var best := u.cell
	var best_d := _field_at(field, u, u.cell)
	for c in battle.reachable(u):
		var d := _field_at(field, u, c)
		if d < best_d:
			best_d = d
			best = c
	return best


static func _field_at(field: Dictionary, u: BattleUnit, anchor: Vector2i) -> float:
	var best := INF
	for c in u.cells_at(anchor):
		best = minf(best, float(field.get(c, INF)))
	return best
