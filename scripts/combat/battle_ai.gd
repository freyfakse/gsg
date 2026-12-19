class_name BattleAI
extends RefCounted
## A simple opponent: each unit heals a badly hurt neighbour if it can,
## otherwise moves to wherever it gets the best shot (preferring cover), and
## if nothing is in reach, closes on the nearest enemy.

## Weight of the target cell's cover when picking where to stand.
const COVER_WEIGHT := 0.05


## Plays every unit of the team whose turn it is, then ends the turn.
static func take_turn(battle: Battle) -> void:
	var team := battle.turn_team
	for u in battle.team_units(team):
		if not u.is_alive() or battle.winner() != "":
			continue
		act(battle, u)
	battle.end_turn()


static func act(battle: Battle, u: BattleUnit) -> void:
	if _try_heal(battle, u):
		return
	var here := _best_attack_from(battle, u, u.cell)
	var best_cell := u.cell
	var best_score: float = here["score"] + _cover_score(battle, u.cell)
	if battle.can_move(u):
		for c in battle.reachable(u):
			var opt := _best_attack_from(battle, u, c)
			var score: float = opt["score"] + _cover_score(battle, c)
			if score > best_score:
				best_score = score
				best_cell = c
		if best_score <= _cover_score(battle, best_cell) + 0.001:
			# Nothing to hit anywhere in reach: advance on the nearest enemy.
			best_cell = _closest_cell_to_enemy(battle, u)
	if best_cell != u.cell:
		battle.move_unit(u, best_cell)
	var opt := _best_attack_from(battle, u, u.cell)
	if opt["target"] != null:
		battle.attack(u, opt["target"])


static func _try_heal(battle: Battle, u: BattleUnit) -> bool:
	if not u.has_trait("heal"):
		return false
	var worst: BattleUnit = null
	for other in battle.units:
		if battle.can_heal(u, other) and float(other.hp) / other.max_hp < 0.6:
			if worst == null or other.hp < worst.hp:
				worst = other
	return worst != null and battle.heal(u, worst)


## Expected damage of the best attack the unit could make standing at `cell`.
static func _best_attack_from(battle: Battle, u: BattleUnit, cell: Vector2i) -> Dictionary:
	var real := u.cell
	u.cell = cell
	var best := {"score": 0.0, "target": null}
	for t in battle.units:
		var mode := battle.attack_mode(u, t)
		if mode == "":
			continue
		var dmg := battle.expected_damage(u, t, mode)
		var score := battle.hit_chance(u, t, mode) / 100.0 * dmg
		if dmg >= t.hp:
			score *= 1.5
		if score > best["score"]:
			best = {"score": score, "target": t}
	u.cell = real
	return best


static func _cover_score(battle: Battle, cell: Vector2i) -> float:
	return battle.cover_at(cell) * COVER_WEIGHT


static func _closest_cell_to_enemy(battle: Battle, u: BattleUnit) -> Vector2i:
	var sources: Array[Vector2i] = []
	for t in battle.units:
		if battle.are_enemies(u, t):
			sources.append(t.cell)
	var field := battle.path_distances(sources)
	var best := u.cell
	var best_d: float = field.get(u.cell, INF)
	for c in battle.reachable(u):
		var d: float = field.get(c, INF)
		if d < best_d:
			best_d = d
			best = c
	return best
