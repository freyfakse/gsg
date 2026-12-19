class_name Battle
extends RefCounted
## A turn-based battle on a square grid, with no UI so it can be tested headless.
##
## Teams take turns: every player-team unit (the Order and the Levy) may move
## once and then attack or heal once, then the enemy team does the same.
## Movement is 8-directional and costs each cell's terrain move cost. Ranged
## attacks need line of sight; ruins and walls block it. Cover on the target's
## cell and distance lower the chance to hit, armour lowers damage.

signal changed
signal event(text: String)

const TEAM_PLAYER := "player"
const TEAM_ENEMY := "enemy"
const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var data: CombatData
var rng := RandomNumberGenerator.new()
var width: int = 20
var height: int = 14
## Terrain id per cell, row by row.
var terrain: Array[String] = []
var units: Array[BattleUnit] = []
## Units that have fallen this battle, kept for the report.
var fallen: Array[BattleUnit] = []
var started := false
var turn_team: String = TEAM_PLAYER
var round_number: int = 0
var log_lines: Array[String] = []
var _next_id: int = 1


static func create(w: int, h: int, combat_data: CombatData = null) -> Battle:
	var b := Battle.new()
	b.data = combat_data if combat_data else CombatData.load_default()
	b.width = w
	b.height = h
	b.terrain.resize(w * h)
	b.terrain.fill("open")
	return b


# --- Map ---------------------------------------------------------------------

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func terrain_at(c: Vector2i) -> String:
	return terrain[c.y * width + c.x]


func terrain_info(c: Vector2i) -> Dictionary:
	return data.terrain[terrain_at(c)]


func set_terrain(c: Vector2i, id: String) -> void:
	if not in_bounds(c) or terrain_at(c) == id:
		return
	terrain[c.y * width + c.x] = id
	# A unit cannot stand in a wall or deep water.
	var u := unit_at(c)
	if u and not is_passable(c):
		units.erase(u)
	changed.emit()


func is_passable(c: Vector2i) -> bool:
	return in_bounds(c) and bool(terrain_info(c)["passable"])


func blocks_sight(c: Vector2i) -> bool:
	return bool(terrain_info(c)["blocks_sight"])


func cover_at(c: Vector2i) -> int:
	return int(terrain_info(c)["cover"])


# --- Units -------------------------------------------------------------------

func unit_at(c: Vector2i) -> BattleUnit:
	for u in units:
		if u.cell == c:
			return u
	return null


func unit_by_id(unit_id: int) -> BattleUnit:
	for u in units:
		if u.id == unit_id:
			return u
	return null


func add_unit(type: String, c: Vector2i) -> BattleUnit:
	if not is_passable(c) or unit_at(c) != null:
		return null
	var u := BattleUnit.create(data, type)
	u.id = _next_id
	_next_id += 1
	u.cell = c
	if u.side == "order":
		u.name = NameGen.warrior_name(rng)
	else:
		u.name = "%s %d" % [u.type_name(), u.id]
	units.append(u)
	changed.emit()
	return u


func remove_unit(u: BattleUnit) -> void:
	units.erase(u)
	changed.emit()


func team_of(u: BattleUnit) -> String:
	return data.team_of_side(u.side)


func are_enemies(a: BattleUnit, b: BattleUnit) -> bool:
	return team_of(a) != team_of(b)


func team_units(team: String) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in units:
		if team_of(u) == team:
			out.append(u)
	return out


# --- Movement ----------------------------------------------------------------

## Cells the unit can move to this turn, mapped to their movement cost.
## Units may pass through allies but not enemies, and cannot stop on anyone.
func reachable(u: BattleUnit) -> Dictionary:
	var costs := {u.cell: 0}
	var frontier: Array[Vector2i] = [u.cell]
	while not frontier.is_empty():
		# Small grids, so a linear scan for the cheapest cell is fine.
		var best := 0
		for i in frontier.size():
			if costs[frontier[i]] < costs[frontier[best]]:
				best = i
		var cur: Vector2i = frontier[best]
		frontier.remove_at(best)
		for d in DIRS:
			var nxt := cur + d
			if not is_passable(nxt):
				continue
			# No cutting corners past walls or water.
			if d.x != 0 and d.y != 0 and (not is_passable(cur + Vector2i(d.x, 0)) or not is_passable(cur + Vector2i(0, d.y))):
				continue
			var other := unit_at(nxt)
			if other and are_enemies(u, other):
				continue
			var cost: int = costs[cur] + int(terrain_info(nxt)["move_cost"])
			if cost > u.move():
				continue
			if not costs.has(nxt) or cost < costs[nxt]:
				costs[nxt] = cost
				frontier.append(nxt)
	var out := {}
	for c in costs:
		if c == u.cell or unit_at(c) == null:
			out[c] = costs[c]
	return out


## Walking cost from the nearest of `sources` to every passable cell,
## ignoring units. Used by the AI to find its way around walls.
func path_distances(sources: Array[Vector2i]) -> Dictionary:
	var dist := {}
	var frontier: Array[Vector2i] = []
	for s in sources:
		dist[s] = 0
		frontier.append(s)
	while not frontier.is_empty():
		var best := 0
		for i in frontier.size():
			if dist[frontier[i]] < dist[frontier[best]]:
				best = i
		var cur: Vector2i = frontier[best]
		frontier.remove_at(best)
		for d in DIRS:
			var nxt := cur + d
			if not is_passable(nxt):
				continue
			var cost: int = dist[cur] + int(terrain_info(nxt)["move_cost"])
			if not dist.has(nxt) or cost < dist[nxt]:
				dist[nxt] = cost
				frontier.append(nxt)
	return dist


func can_move(u: BattleUnit) -> bool:
	return started and team_of(u) == turn_team and not u.has_moved and not u.has_acted and u.move() > 0


func move_unit(u: BattleUnit, c: Vector2i) -> bool:
	if not can_move(u) or c == u.cell or not reachable(u).has(c):
		return false
	u.cell = c
	u.has_moved = true
	changed.emit()
	return true


# --- Sight and attacks -------------------------------------------------------

static func distance(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a).distance_to(Vector2(b))


static func is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return a != b and absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1


## True when no sight-blocking cell lies strictly between the two cells.
func line_of_sight(from: Vector2i, to: Vector2i) -> bool:
	var steps := maxi(absi(to.x - from.x), absi(to.y - from.y)) * 2
	if steps == 0:
		return true
	var a := Vector2(from) + Vector2(0.5, 0.5)
	var b := Vector2(to) + Vector2(0.5, 0.5)
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		# A line passing exactly through a grid corner only grazes the cells
		# around it, so it is not blocked there.
		if is_zero_approx(p.x - roundf(p.x)) and is_zero_approx(p.y - roundf(p.y)):
			continue
		var c := Vector2i(floori(p.x), floori(p.y))
		if c != from and c != to and blocks_sight(c):
			return false
	return true


## "melee", "ranged", or "" if the attacker cannot attack the target now.
func attack_mode(attacker: BattleUnit, target: BattleUnit) -> String:
	if not are_enemies(attacker, target):
		return ""
	if is_adjacent(attacker.cell, target.cell) and attacker.has_melee():
		return "melee"
	if attacker.has_ranged() and distance(attacker.cell, target.cell) <= float(attacker.ranged()["range"]) + 0.5 \
			and line_of_sight(attacker.cell, target.cell):
		return "ranged"
	return ""


func hit_chance(attacker: BattleUnit, target: BattleUnit, mode: String) -> int:
	var chance := 0.0
	if mode == "melee":
		chance = float(attacker.melee()["accuracy"])
	elif mode == "ranged":
		chance = float(attacker.ranged()["accuracy"])
		chance -= cover_at(target.cell)
		var dist := distance(attacker.cell, target.cell)
		chance -= maxf(0.0, dist - data.rule("falloff_starts_at")) * data.rule("range_falloff_per_cell")
		if target.has_trait("evasive"):
			chance -= data.rule("evasive_bonus")
	else:
		return 0
	return int(clampf(roundf(chance), data.rule("min_hit"), data.rule("max_hit")))


func expected_damage(attacker: BattleUnit, target: BattleUnit, mode: String) -> int:
	var weapon := attacker.melee() if mode == "melee" else attacker.ranged()
	return maxi(1, int(weapon["damage"]) - target.armour())


func can_act(u: BattleUnit) -> bool:
	return started and team_of(u) == turn_team and not u.has_acted


func attack(attacker: BattleUnit, target: BattleUnit) -> Dictionary:
	var mode := attack_mode(attacker, target)
	if not can_act(attacker) or mode == "":
		return {}
	var chance := hit_chance(attacker, target, mode)
	var result := {"mode": mode, "chance": chance, "hit": false, "damage": 0, "killed": false}
	attacker.has_acted = true
	attacker.has_moved = true
	if rng.randi_range(1, 100) <= chance:
		var weapon := attacker.melee() if mode == "melee" else attacker.ranged()
		var dmg := maxi(1, int(weapon["damage"]) + rng.randi_range(-1, 1) - target.armour())
		result["hit"] = true
		result["damage"] = dmg
		target.hp -= dmg
		var verb := "strikes" if mode == "melee" else "hits"
		_log("%s %s %s for %d (%d%%)." % [attacker.name, verb, target.name, dmg, chance])
		if target.hp <= 0:
			result["killed"] = true
			attacker.kills += 1
			_kill(target)
	else:
		_log("%s misses %s (%d%%)." % [attacker.name, target.name, chance])
	changed.emit()
	return result


func can_heal(healer: BattleUnit, target: BattleUnit) -> bool:
	return healer.has_trait("heal") and not are_enemies(healer, target) \
		and not target.has_trait("vehicle") and target.hp < target.max_hp \
		and (healer == target or is_adjacent(healer.cell, target.cell))


func heal(healer: BattleUnit, target: BattleUnit) -> bool:
	if not can_act(healer) or not can_heal(healer, target):
		return false
	var amount := mini(int(data.rule("heal_amount")), target.max_hp - target.hp)
	target.hp += amount
	healer.has_acted = true
	healer.has_moved = true
	_log("%s tends %s (+%d)." % [healer.name, target.name, amount])
	changed.emit()
	return true


func _kill(u: BattleUnit) -> void:
	units.erase(u)
	fallen.append(u)
	_log("%s falls." % u.name)


# --- Turns -------------------------------------------------------------------

func start() -> void:
	started = true
	round_number = 1
	turn_team = TEAM_PLAYER
	fallen.clear()
	for u in units:
		u.has_moved = false
		u.has_acted = false
	_log("Round 1. The Order moves first.")
	changed.emit()


## Ends the current team's turn: spores hurt its units, Bloom heals and spreads,
## then the other team's units are made ready.
func end_turn() -> void:
	if not started or winner() != "":
		return
	var ending := turn_team
	for u in team_units(ending):
		if terrain_at(u.cell) == "spores":
			if u.has_trait("bloom"):
				u.hp = mini(u.max_hp, u.hp + 1)
			elif not u.has_trait("vael") and not u.has_trait("vehicle"):
				u.hp -= int(terrain_info(u.cell).get("damage", 0))
				_log("%s chokes on Bloom spores." % u.name)
				if u.hp <= 0:
					_kill(u)
		if u.is_alive() and u.has_trait("spreads_spores"):
			_spread_spores(u.cell)
	turn_team = TEAM_ENEMY if ending == TEAM_PLAYER else TEAM_PLAYER
	if turn_team == TEAM_PLAYER:
		round_number += 1
		_log("Round %d." % round_number)
	for u in team_units(turn_team):
		u.has_moved = false
		u.has_acted = false
	var w := winner()
	if w != "":
		_log("The battle is over: %s." % ("victory" if w == TEAM_PLAYER else "defeat"))
	changed.emit()


func _spread_spores(from: Vector2i) -> void:
	var options: Array[Vector2i] = []
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var c := from + Vector2i(dx, dy)
			if is_passable(c) and terrain_at(c) != "spores":
				options.append(c)
	if not options.is_empty():
		var c: Vector2i = options[rng.randi_range(0, options.size() - 1)]
		terrain[c.y * width + c.x] = "spores"


## "player" or "enemy" once one team has no units left, otherwise "".
func winner() -> String:
	if not started:
		return ""
	if team_units(TEAM_ENEMY).is_empty():
		return TEAM_PLAYER
	if team_units(TEAM_PLAYER).is_empty():
		return TEAM_ENEMY
	return ""


## A short readable account of the battle so far.
func report() -> String:
	var lines: Array[String] = []
	var w := winner()
	var outcome := "Victory" if w == TEAM_PLAYER else ("Defeat" if w == TEAM_ENEMY else "Battle in progress")
	lines.append("%s, round %d" % [outcome, round_number])
	for side in data.sides:
		var standing := 0
		var hurt: Array[String] = []
		for u in units:
			if u.side == side:
				standing += 1
				if u.hp < u.max_hp:
					hurt.append("%s (%d/%d)" % [u.name, u.hp, u.max_hp])
		var lost: Array[String] = []
		for u in fallen:
			if u.side == side:
				lost.append(u.name)
		if standing == 0 and lost.is_empty():
			continue
		lines.append("%s: %d standing, %d fallen" % [data.sides[side]["name"], standing, lost.size()])
		if side == "order":
			if not lost.is_empty():
				lines.append("  Fallen: " + ", ".join(lost))
			if not hurt.is_empty():
				lines.append("  Wounded: " + ", ".join(hurt))
			var keepers := 0
			for u in units:
				if u.has_trait("heal") and u.side == "order":
					keepers += 1
			if keepers > 0 and not lost.is_empty():
				lines.append("  A Strainkeeper survives to recover the fallen's Vael.")
	return "\n".join(lines)


func _log(text: String) -> void:
	log_lines.append(text)
	event.emit(text)


# --- Saving layouts ----------------------------------------------------------

func to_dict() -> Dictionary:
	var us: Array = []
	for u in units:
		us.append(u.to_dict())
	return {"width": width, "height": height, "terrain": terrain, "units": us, "next_id": _next_id}


static func from_dict(d: Dictionary, combat_data: CombatData = null) -> Battle:
	var b := create(int(d["width"]), int(d["height"]), combat_data)
	b.terrain.assign(d["terrain"])
	for ud in d["units"]:
		b.units.append(BattleUnit.from_dict(b.data, ud))
	b._next_id = int(d.get("next_id", b.units.size() + 1))
	return b
