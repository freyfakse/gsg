class_name SpaceAI
extends RefCounted
## Plays one ship at a time: it weighs every place and facing it could reach by
## the damage it would do from there against the damage it would invite, then
## fires each weapon where it does the most good. It boards when the odds are fair.

## How much an expected point of damage taken weighs against one dealt.
const CAUTION := 0.45
## Caution fades over this many rounds, so that nobody circles for ever.
const PATIENCE := 16.0
const KILL_BONUS := 25.0
## Odds at which it sends its troops across, and those at which it does so
## before firing, to take the ship in one piece.
const BOARD_AT := 0.5
const BOARD_FIRST_AT := 0.7
## What a ship taken is worth, per point of its hull left.
const PRIZE := 0.7
## Share of its hull below which a ship may leave a battle that is lost, and
## how strong its side then is at most, next to the enemy.
const HURT := 0.7
const ROUTED := 0.35


static func act(b: SpaceBattle, s: SpaceShip) -> void:
	if not b.is_active(s) or b.enemies_of(s).is_empty():
		return
	if _wants_out(b, s) and _run(b, s):
		return
	if b.can_move(s):
		var here := Vector3i(s.cell.x, s.cell.y, s.facing)
		var best := here
		var best_score := -INF
		var options := b.reachable(s)
		var enemies := b.enemies_of(s)
		for end: Vector3i in options:
			var score := _score(b, s, end, enemies)
			# Don't wander about, or waste a jump, for nothing.
			score -= options[end]["cost"] * 0.01 + (3.0 if options[end]["jump"] else 0.0)
			if score > best_score:
				best_score = score
				best = end
		if best != here:
			b.move_ship(s, best)
	_board(b, s, BOARD_FIRST_AT)
	_fire_all(b, s)
	_board(b, s, BOARD_AT)


## Whether a ship should save itself: it is crippled and its side is losing, or
## it is hurt and its side is losing badly.
static func _wants_out(b: SpaceBattle, s: SpaceShip) -> bool:
	if not b.can_retreat or s.team != Battle.TEAM_PLAYER or s.hull > s.max_hull() * HURT:
		return false
	var share := _might(b.team_ships(s.team)) / _might(b.enemies_of(s))
	return share < (1.0 if b.is_crippled(s) else ROUTED)


static func _might(fleet: Array[SpaceShip]) -> float:
	var total := 0.0
	for s in fleet:
		total += s.hull + s.shield
	return total


## Makes for the way out by the shortest route. Gives whether it got away; if
## not, it can still fire.
static func _run(b: SpaceBattle, s: SpaceShip) -> bool:
	if b.can_move(s) and not b.can_leave(s):
		var best := Vector3i(s.cell.x, s.cell.y, s.facing)
		var best_cost := INF
		var options := b.reachable(s)
		for end: Vector3i in options:
			# Once at the edge it no longer matters where it points.
			var cost := 0.0
			if end.x > 0:
				cost = end.x + s.turn_cost() * maxf(0.0, absf(SpaceShip.bearing(Vector2i.ZERO, end.z, Vector2i.LEFT)) - 45.0) / 45.0
			cost += options[end]["cost"] * 0.01
			if cost < best_cost:
				best_cost = cost
				best = end
		b.move_ship(s, best)
	return b.leave(s)


static func _board(b: SpaceBattle, s: SpaceShip, least_odds: float) -> void:
	var best: SpaceShip = null
	var best_score := 0.0
	for t in b.enemies_of(s):
		if b.can_board(s, t):
			var odds := b.boarding_odds(s, s.cell, t)
			if odds >= least_odds and odds * t.hull > best_score:
				best_score = odds * t.hull
				best = t
	if best:
		b.board(s, best)


static func _score(b: SpaceBattle, s: SpaceShip, end: Vector3i, enemies: Array[SpaceShip]) -> float:
	var at := Vector2i(end.x, end.y)
	var dealt := 0.0
	var best_shots := {}
	for i in s.weapons.size():
		if not s.ready_to_fire(i):
			continue
		var best := 0.0
		var at_whom: SpaceShip = null
		for t in enemies:
			if b.weapon_reaches(s.weapons[i], at, end.z, t.cell):
				var damage := minf(b.expected_damage(s, s.weapons[i], t, at), t.hull + t.shield)
				if damage > best:
					best = damage
					at_whom = t
		if at_whom:
			dealt += best
			best_shots[at_whom] = best_shots.get(at_whom, 0.0) + best
	for t in best_shots:
		if best_shots[t] >= t.hull + t.shield:
			dealt += KILL_BONUS

	var prize := 0.0
	if s.troops > 0:
		for t in enemies:
			if b.boarders_reach(s, at, t):
				var odds := b.boarding_odds(s, at, t)
				if odds >= BOARD_AT:
					prize = maxf(prize, odds * t.hull * PRIZE)
	dealt += prize

	# What the enemy could fire back without moving, at the side shown to it.
	var taken := 0.0
	var nearest := INF
	var quarry: SpaceShip = null
	var was_cell := s.cell
	var was_facing := s.facing
	s.cell = at
	s.facing = end.z
	for t in enemies:
		var distance := Vector2(at).distance_to(t.cell)
		if distance < nearest:
			nearest = distance
			quarry = t
		for w in t.weapons:
			if b.weapon_reaches(w, t.cell, t.facing, at):
				taken += b.expected_damage(t, w, s, t.cell)
	s.cell = was_cell
	s.facing = was_facing

	var score := dealt - taken * CAUTION * maxf(0.0, 1.0 - b.round_number / PATIENCE) - nearest * 0.6
	if dealt == 0.0:
		# Nobody in reach: close in, and come about towards the nearest however
		# many turns that takes.
		score -= nearest * 2.0 + absf(SpaceShip.bearing(at, end.z, quarry.cell)) / 45.0 * 3.0
	if not b.shields_work(s, at):
		score -= s.shield * 0.5
	return score


static func _fire_all(b: SpaceBattle, s: SpaceShip) -> void:
	for i in s.weapons.size():
		var best: SpaceShip = null
		var best_score := 0.0
		for t in b.enemies_of(s):
			if not s.is_alive() or not b.mounts_on(s, t).has(i):
				continue
			var damage := b.expected_damage(s, s.weapons[i], t, s.cell)
			var left := t.hull + (0 if s.weapons[i].get("pierces", false) else t.shield)
			# Finish off the weakened first.
			var score := minf(damage, left) + 20.0 * damage / left + (KILL_BONUS if damage >= left else 0.0)
			if score > best_score:
				best_score = score
				best = t
		if best:
			b.fire_mount(s, i, best)
