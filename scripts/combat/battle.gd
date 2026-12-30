class_name Battle
extends RefCounted
## A turn-based squad battle on a square grid, with no UI so it can be tested
## headless. The model is close to Advance Wars:
##
## - Teams take turns. Each squad may move once and then attack or heal once.
## - Damage is mostly deterministic: the attacker's weapon power, scaled by the
##   share of its figures still standing, cut by the defender's cover, armour,
##   range and evasion, with a little luck.
## - A defender that survives strikes back at once if it can reach the
##   attacker, with whatever strength it has left. Indirect fire (artillery)
##   ignores line of sight, cannot fire after moving, and is never answered.
## - Flyers cross any terrain and get no cover from it. Only flyers can fight
##   flyers hand to hand, unless they trail along the ground, indirect fire can't hit them, and nothing blocks a
##   shot from or at them.
## - Vehicles can be larger than one cell; a unit's `cell` is its top-left.

signal changed
signal event(text: String)
## What happened, for the screen to animate; the rules have already resolved.
## `path` runs from the unit's old cell to its new one.
signal moved(u: BattleUnit, path: Array[Vector2i])
signal struck(attacker: BattleUnit, target: BattleUnit, mode: String, hp_before: int)
signal left_field(u: BattleUnit, exit: Vector2i)
signal healed(healer: BattleUnit, target: BattleUnit, hp_before: int)

const TEAM_PLAYER := "player"
const TEAM_ENEMY := "enemy"
## What any attack does at least, whatever the armour: otherwise two units could
## be stuck hitting each other for good.
const MIN_DAMAGE := 1.0
const NOWHERE := Vector2i(-999, -999)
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
## Whether the battle is indoors: then nothing flies or fires over walls, and
## indirect weapons have no room to fire at all.
var roofed := false
var units: Array[BattleUnit] = []
## Squads wiped out this battle, kept for the report.
var fallen: Array[BattleUnit] = []
## Units that got away over the edge of the field.
var fled: Array[BattleUnit] = []
## Figures lost per side this battle.
var losses: Dictionary = {}
var started := false
var turn_team: String = TEAM_PLAYER
var round_number: int = 0
var log_lines: Array[String] = []
var _next_id: int = 1
## See begin_scan().
var _scanning := false
var _friends: Dictionary = {}
var _opaque: Dictionary = {}
## Health of every unit when the battle started, by id, for the report.
var _start_models: Dictionary = {}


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
	if u and not fits(u, u.cell):
		units.erase(u)
	changed.emit()


func is_passable(c: Vector2i) -> bool:
	return in_bounds(c) and bool(terrain_info(c)["passable"])


func blocks_sight(c: Vector2i) -> bool:
	return bool(terrain_info(c)["blocks_sight"])


func cover_at(c: Vector2i) -> int:
	return int(terrain_info(c)["cover"])


## A large unit gets the cover of its most exposed cell, a flyer none.
func unit_cover(u: BattleUnit, anchor: Vector2i) -> int:
	if u.is_flyer():
		return 0
	var best := 100
	for c in u.cells_at(anchor):
		best = mini(best, cover_at(c))
	return best


## True when a unit of this size could stand here, terrain-wise.
func fits(u: BattleUnit, anchor: Vector2i) -> bool:
	for c in u.cells_at(anchor):
		if not (in_bounds(c) if u.is_flyer() and not roofed else is_passable(c)):
			return false
	return true


# --- Units -------------------------------------------------------------------

func unit_at(c: Vector2i) -> BattleUnit:
	for u in units:
		if u.covers(c):
			return u
	return null


func unit_by_id(unit_id: int) -> BattleUnit:
	for u in units:
		if u.id == unit_id:
			return u
	return null


## True when the unit could stand at anchor without overlapping anyone else.
func is_free_for(u: BattleUnit, anchor: Vector2i) -> bool:
	if not fits(u, anchor):
		return false
	for c in u.cells_at(anchor):
		var other := unit_at(c)
		if other != null and other != u:
			return false
	return true


## A unit with an id of its own that is not on the map yet.
func make_unit(type: String) -> BattleUnit:
	var u := BattleUnit.create(data, type)
	u.id = _next_id
	_next_id += 1
	return u


func add_unit(type: String, c: Vector2i, specialist: String = "") -> BattleUnit:
	var u := BattleUnit.create(data, type)
	u.fit_out(data, "", specialist)
	u.cell = c
	if not is_free_for(u, c):
		return null
	u.id = _next_id
	_next_id += 1
	if u.side == "order":
		var sergeant := NameGen.warrior_name(rng)
		u.name = "%s (%s)" % [u.type_name(), sergeant.split(" ")[1]]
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
	return a.side != b.side and team_of(a) != team_of(b)


func team_units(team: String) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in units:
		if team_of(u) == team:
			out.append(u)
	return out


# --- Movement ----------------------------------------------------------------

func _step_cost(u: BattleUnit, anchor: Vector2i) -> int:
	var cost := 1
	if u.is_flyer():
		return cost
	for c in u.cells_at(anchor):
		cost = maxi(cost, int(terrain_info(c)["move_cost"]))
	return cost


## Enemies bar the way, except that flyers and ground units pass each other by.
func _enemy_blocks(u: BattleUnit, anchor: Vector2i, taken: Dictionary) -> bool:
	for c in u.cells_at(anchor):
		var other: BattleUnit = taken.get(c)
		if other and other != u and are_enemies(u, other) and other.is_flyer() == u.is_flyer():
			return true
	return false


## Anchor cells the unit can move to this turn, mapped to movement cost.
## Units may pass through allies but not enemies, and cannot stop on anyone.
## `came_from`, if given, is filled with the cell before each cell on the way.
func reachable(u: BattleUnit, came_from: Dictionary = {}) -> Dictionary:
	var taken := _occupied()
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
			if not fits(u, nxt):
				continue
			# No cutting corners past walls or water.
			if d.x != 0 and d.y != 0 and (not fits(u, cur + Vector2i(d.x, 0)) or not fits(u, cur + Vector2i(0, d.y))):
				continue
			if _enemy_blocks(u, nxt, taken):
				continue
			var cost: int = costs[cur] + _step_cost(u, nxt)
			if cost > u.move_left():
				continue
			if not costs.has(nxt) or cost < costs[nxt]:
				costs[nxt] = cost
				came_from[nxt] = cur
				frontier.append(nxt)
	var out := {}
	for c in costs:
		if fits(u, c) and u.cells_at(c).all(func(part): return taken.get(part, u) == u):
			out[c] = costs[c]
	return out


## Cell -> the unit there, as unit_at() would find it.
func _occupied() -> Dictionary:
	var out := {}
	for u in units:
		for c in u.cells():
			if not out.has(c):
				out[c] = u
	return out


## Cost of getting from the nearest of `sources` to every cell that can be
## entered, on foot or flying, ignoring units and size. Used by the AI to find its way around walls.
func path_distances(sources: Array[Vector2i], flying := false) -> Dictionary:
	var over_walls := flying and not roofed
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
			if not (in_bounds(nxt) if over_walls else is_passable(nxt)):
				continue
			# No cutting corners, as in reachable().
			if not over_walls and d.x != 0 and d.y != 0 and not (is_passable(cur + Vector2i(d.x, 0)) and is_passable(cur + Vector2i(0, d.y))):
				continue
			var cost: int = dist[cur] + (1 if flying else int(terrain_info(nxt)["move_cost"]))
			if not dist.has(nxt) or cost < dist[nxt]:
				dist[nxt] = cost
				frontier.append(nxt)
	return dist


func can_move(u: BattleUnit) -> bool:
	if not started or team_of(u) != turn_team or u.move_left() <= 0:
		return false
	return u.has_trait("hit_and_run") or (not u.has_moved and not u.has_acted)


func move_unit(u: BattleUnit, c: Vector2i) -> bool:
	var came_from := {}
	if not can_move(u) or c == u.cell:
		return false
	var costs := reachable(u, came_from)
	if not costs.has(c):
		return false
	var path: Array[Vector2i] = [c]
	while path[0] != u.cell:
		path.push_front(came_from[path[0]])
	u.cell = c
	u.has_moved = true
	u.move_spent += costs[c]
	moved.emit(u, path)
	changed.emit()
	return true


## The cell just off the map that a unit standing here can escape to, or the
## cell itself if there is none. Nobody flees past the enemy's side.
func exit_from(u: BattleUnit, anchor: Vector2i) -> Vector2i:
	var home := Vector2i.LEFT if team_of(u) == TEAM_PLAYER else Vector2i.RIGHT
	for d: Vector2i in [home, Vector2i.UP, Vector2i.DOWN]:
		for c in u.cells_at(anchor):
			if not in_bounds(c + d):
				return anchor + d
	return anchor


## Takes a unit at the edge of the field out of the battle, alive.
func flee(u: BattleUnit) -> bool:
	var exit := exit_from(u, u.cell)
	if not can_act(u) or exit == u.cell:
		return false
	units.erase(u)
	fled.append(u)
	left_field.emit(u, exit)
	_log("%s flee the field." % u.name)
	changed.emit()
	return true


## Marks a unit as running for the edge. There is no way back: it never
## rejoins the fight.
func break_and_run(u: BattleUnit) -> void:
	if not u.fleeing:
		u.fleeing = true
		_log("%s break and run!" % u.name)


# --- Sight and distance ------------------------------------------------------

static func distance(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a).distance_to(Vector2(b))


static func is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return a != b and absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1


## Shortest distance between any cell of `a` standing at `a_anchor` and any cell of `b`.
func unit_distance(a: BattleUnit, a_anchor: Vector2i, b: BattleUnit) -> float:
	return Vector2(_gap(a, a_anchor, b)).length()


## Steps between the nearest edges of two units each way, 0 where they overlap.
func _gap(a: BattleUnit, a_anchor: Vector2i, b: BattleUnit) -> Vector2i:
	var reach_a := a.size() - 1
	var reach_b := b.size() - 1
	return Vector2i(maxi(0, maxi(b.cell.x - a_anchor.x - reach_a, a_anchor.x - b.cell.x - reach_b)),
		maxi(0, maxi(b.cell.y - a_anchor.y - reach_a, a_anchor.y - b.cell.y - reach_b)))


func units_adjacent(a: BattleUnit, a_anchor: Vector2i, b: BattleUnit) -> bool:
	var gap := _gap(a, a_anchor, b)
	if gap == Vector2i.ZERO:
		return a.size() > 1 or b.size() > 1
	return gap.x <= 1 and gap.y <= 1


## True when no sight-blocking cell, nor any cell in `also_blocked`, lies
## strictly between the two cells.
func line_of_sight(from: Vector2i, to: Vector2i, also_blocked: Dictionary = {}) -> bool:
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
		if c != from and c != to and (also_blocked.has(c) or (_opaque.has(c) if _scanning else blocks_sight(c))):
			return false
	return true


## Cells held by the rest of the unit's team. It can't fire through them.
func friends_in_the_way(u: BattleUnit) -> Dictionary:
	if _scanning and _friends.has(u):
		return _friends[u]
	var out := {}
	for other in units:
		if other != u and not are_enemies(u, other) and not other.is_flyer():
			for c in other.cells():
				out[c] = true
	if _scanning:
		_friends[u] = out
	return out


## While the AI compares places a unit could go, nobody else moves, so who
## stands in whose way is only worked out once. Must be ended before anything
## happens on the field.
func begin_scan() -> void:
	_opaque.clear()
	for y in height:
		for x in width:
			if blocks_sight(Vector2i(x, y)):
				_opaque[Vector2i(x, y)] = true
	_scanning = true


func end_scan() -> void:
	_scanning = false
	_friends.clear()


## Whether `a` has a clear line of fire to `b`: past walls and its own side,
## or through the air. Indoors walls stop those shots too.
func has_clear_shot(a: BattleUnit, a_anchor: Vector2i, b: BattleUnit) -> bool:
	var in_the_air := a.is_flyer() or b.is_flyer()
	if in_the_air and not roofed:
		return true
	var friends := {} if in_the_air else friends_in_the_way(a)
	for ca in a.cells_at(a_anchor):
		for cb in b.cells():
			if line_of_sight(ca, cb, friends):
				return true
	return false


# --- Attacks -----------------------------------------------------------------

## "melee", "ranged", or "" if the attacker, standing at `from` (its own cell
## by default), could not attack the target. Ignores whose turn it is.
func attack_mode(attacker: BattleUnit, target: BattleUnit, from := NOWHERE) -> String:
	if from == NOWHERE:
		from = attacker.cell
	if not are_enemies(attacker, target):
		return ""
	if not attacker.can_harm(target):
		return ""
	var melee := attacker.has_melee() and attacker.on_level_with(target) and units_adjacent(attacker, from, target)
	if melee and target.has_melee():
		return "melee"
	if can_shoot_here(attacker) and attacker.reaches(unit_distance(attacker, from, target)):
		if not is_pinned(attacker, from):
			if attacker.is_indirect() or has_clear_shot(attacker, from, target):
				# Next to somebody who can't fight back hand to hand: the better weapon.
				if not melee or damage_estimate(attacker, target, "ranged", from, 1.0) > damage_estimate(attacker, target, "melee", from, 1.0):
					return "ranged"
	return "melee" if melee else ""


## Whether an adjacent enemy keeps the unit from using its ranged weapon. Only
## enemies who can fight hand to hand pin, and only units who can do so too are
## pinned: tanks and artillery neither pin nor are pinned.
func is_pinned(u: BattleUnit, anchor: Vector2i) -> bool:
	if not u.has_melee():
		return false
	return units.any(func(t): return units_adjacent(u, anchor, t) and t.has_melee() and are_enemies(u, t) and t.on_level_with(u))


## Whether the unit has a ranged weapon that works on this field.
func can_shoot_here(u: BattleUnit) -> bool:
	return u.has_ranged() and not (roofed and u.is_indirect())


## Cells the unit's ranged weapon reaches from `from`, mapped to whether it
## also has a clear shot at them, which a pinned unit never has. Indirect
## weapons fire over everything.
func cells_in_range(u: BattleUnit, from: Vector2i) -> Dictionary:
	var out := {}
	if not can_shoot_here(u):
		return out
	var own := u.cells_at(from)
	var friends := {} if u.is_flyer() else friends_in_the_way(u)
	var pinned := is_pinned(u, from)
	var over_everything := u.is_indirect() or (u.is_flyer() and not roofed)
	var airborne := {}
	for t in units:
		if t.is_flyer() and are_enemies(u, t):
			for c in t.cells():
				airborne[c] = true
	for y in height:
		for x in width:
			var c := Vector2i(x, y)
			var best := INF
			for mine in own:
				best = minf(best, distance(mine, c))
			if best > 0.0 and u.reaches(best):
				out[c] = not pinned and (over_everything or (airborne.has(c) and not roofed)
					or own.any(func(mine): return line_of_sight(mine, c, {} if airborne.has(c) else friends)))
	return out


## Whether the unit could still attack or heal somebody from where it stands.
func has_use_for_action(u: BattleUnit) -> bool:
	return units.any(func(t): return can_attack(u, t) or (can_act(u) and can_heal(u, t)))


## Expected damage before luck, with the attacker at `from` and `strength`.
func damage_estimate(attacker: BattleUnit, target: BattleUnit, mode: String, from: Vector2i, strength: float) -> float:
	if mode == "":
		return 0.0
	var weapon := attacker.melee() if mode == "melee" else attacker.ranged()
	var dmg := float(weapon["power"]) * strength
	if is_commanded(attacker, from):
		dmg *= 1.0 + data.rule("command_bonus") / 100.0
	dmg *= 1.0 + attacker.veteran_bonus(data) / 100.0
	if target.is_flyer():
		# Hard to hit from the ground.
		if mode == "ranged" and not attacker.is_flyer():
			dmg *= _share_against_flyers(attacker)
	elif target.has_trait("vehicle") and not weapon.get("anti_vehicle", false):
		dmg *= data.rule("vs_vehicle_factor")
	for t in weapon.get("bonus_vs", {}):
		if target.has_trait(t):
			dmg *= float(weapon["bonus_vs"][t])
	if mode == "ranged":
		if not weapon.get("ignores_cover", false):
			dmg *= 1.0 - unit_cover(target, target.cell) / 100.0
		var dist := unit_distance(attacker, from, target)
		var falloff := maxf(0.0, dist - data.rule("falloff_starts_at")) * data.rule("range_falloff_per_cell")
		if not attacker.is_indirect():
			dmg *= maxf(0.2, 1.0 - falloff / 100.0)
		if target.has_trait("evasive") and not weapon.get("ignores_evasion", false):
			dmg *= 1.0 - data.rule("evasive_reduction") / 100.0
	return maxf(MIN_DAMAGE, dmg - target.armour())


## How much of its damage a unit on the ground does to flyers.
func _share_against_flyers(shooter: BattleUnit) -> float:
	if shooter.ranged().get("anti_air", false):
		return 1.0
	if shooter.ranged().get("anti_vehicle", false):
		return data.rule("heavy_vs_flyer_factor")
	return data.rule("vael_vs_flyer_factor" if shooter.has_trait("vael") else "vs_flyer_factor")


## True when a Captain of the unit's own side stands within command range
## of `anchor`. A Captain does not command themselves.
func is_commanded(u: BattleUnit, anchor: Vector2i) -> bool:
	if not data.rules.has("command_bonus"):
		return false
	for other in units:
		if other != u and other.side == u.side and other.has_trait("command") \
				and unit_distance(u, anchor, other) <= data.rule("command_radius") + 0.5:
			return true
	return false


## What an attack from `from` would do, for the UI and the AI: expected
## damage and figures killed, and the same for the counterattack.
func forecast(attacker: BattleUnit, target: BattleUnit, from := NOWHERE) -> Dictionary:
	if from == NOWHERE:
		from = attacker.cell
	var mode := attack_mode(attacker, target, from)
	if mode == "":
		return {}
	var dmg := damage_estimate(attacker, target, mode, from, attacker.strength())
	var hp_after := maxi(0, target.hp - roundi(dmg))
	var models_after := ceili(float(hp_after) / target.hp_per_model())
	var result := {
		"mode": mode, "damage": roundi(dmg), "kills": target.models() - models_after,
		"counter": 0, "counter_kills": 0, "destroys": hp_after <= 0,
	}
	if hp_after > 0 and mode != "" and not attacker.is_indirect():
		var real := attacker.cell
		attacker.cell = from
		var cmode := attack_mode(target, attacker)
		if cmode != "" and not target.is_indirect():
			var cdmg := damage_estimate(target, attacker, cmode, target.cell, float(models_after) / target.max_models())
			result["counter"] = roundi(cdmg)
			result["counter_kills"] = attacker.models() - ceili(float(maxi(0, attacker.hp - roundi(cdmg))) / attacker.hp_per_model())
		attacker.cell = real
	return result


func can_act(u: BattleUnit) -> bool:
	return started and team_of(u) == turn_team and not u.has_acted


func can_attack(attacker: BattleUnit, target: BattleUnit) -> bool:
	if not can_act(attacker) or attack_mode(attacker, target) == "":
		return false
	if attacker.has_moved and attacker.is_indirect() and attack_mode(attacker, target) == "ranged":
		return false
	return true


func attack(attacker: BattleUnit, target: BattleUnit) -> Dictionary:
	if not can_attack(attacker, target):
		return {}
	var mode := attack_mode(attacker, target)
	attacker.has_acted = true
	attacker.has_moved = true
	var result := {"mode": mode}
	result["damage"] = _strike(attacker, target, mode)
	result["destroyed"] = not target.is_alive()
	result["counter"] = 0
	if target.is_alive() and not attacker.is_indirect():
		var cmode := attack_mode(target, attacker)
		if cmode != "" and not target.is_indirect():
			result["counter"] = _strike(target, attacker, cmode, true)
	changed.emit()
	return result


func _strike(attacker: BattleUnit, target: BattleUnit, mode: String, counter := false) -> int:
	var dmg := damage_estimate(attacker, target, mode, attacker.cell, attacker.strength())
	var luck := data.rule("luck") / 100.0
	dmg *= 1.0 + rng.randf_range(-luck, luck)
	var amount := mini(target.hp, maxi(0, roundi(dmg)))
	var before := target.models()
	var hp_before := target.hp
	target.hp -= amount
	struck.emit(attacker, target, mode, hp_before)
	var killed := before - target.models()
	attacker.kills += killed
	losses[target.side] = int(losses.get(target.side, 0)) + killed
	var verb := "strikes back at" if counter else ("charges" if mode == "melee" else "fires on")
	var what := "%d dmg" % amount
	if target.is_squad() and killed > 0:
		if target.has_trait("vehicle"):
			what += ", %d destroyed" % killed
		else:
			what += ", %d %s" % [killed, "figure falls" if killed == 1 else "figures fall"]
	_log("%s %s %s: %s." % [attacker.name, verb, target.name, what])
	if mode == "ranged" and attacker.ranged().get("seeds_spores", false):
		_seed_spores(target)
	if not target.is_alive():
		_kill(target)
	return amount


func can_heal(healer: BattleUnit, target: BattleUnit) -> bool:
	return healer.has_trait("heal") and not are_enemies(healer, target) \
		and not target.has_trait("vehicle") and target.hp < target.max_hp \
		and (healer == target or units_adjacent(healer, healer.cell, target))


func heal(healer: BattleUnit, target: BattleUnit) -> bool:
	if not can_act(healer) or not can_heal(healer, target):
		return false
	var amount := mini(healer.heal_amount(data), target.max_hp - target.hp)
	var before := target.models()
	target.hp += amount
	healed.emit(healer, target, target.hp - amount)
	healer.has_acted = true
	healer.has_moved = true
	var back := target.models() - before
	_log("%s tend %s (+%d%s)." % [healer.name, target.name, amount, ", %d back on their feet" % back if back > 0 else ""])
	changed.emit()
	return true


# --- Carriers ----------------------------------------------------------------

## Squads inside a carrier: in the battle, but not on the field.
func aboard() -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in units:
		if u.passenger:
			out.append(u.passenger)
	return out


## A squad on foot next to an empty carrier of its own side may climb in.
func can_board(u: BattleUnit, craft: BattleUnit) -> bool:
	return can_act(u) and craft.has_trait("carrier") and craft.passenger == null and craft.side == u.side \
		and u.size() == 1 and not u.has_trait("vehicle") and units_adjacent(u, u.cell, craft)


## Boarding takes the rest of the squad's turn.
func board(u: BattleUnit, craft: BattleUnit) -> bool:
	if not can_board(u, craft):
		return false
	u.has_moved = true
	u.has_acted = true
	units.erase(u)
	craft.passenger = u
	left_field.emit(u, _nearest(craft.cells(), u.cell))
	_log("%s board %s." % [u.name, craft.name])
	changed.emit()
	return true


## Free cells next to a carrier where it can set down the squad aboard, at any
## point in its turn.
func unload_cells(craft: BattleUnit) -> Dictionary:
	var out := {}
	if not started or craft.passenger == null or team_of(craft) != turn_team:
		return out
	for from in craft.cells():
		for d in DIRS:
			if is_free_for(craft.passenger, from + d):
				out[from + d] = 0
	return out


## The squad has used its move, but may attack at once unless it boarded this
## very turn.
func unload(craft: BattleUnit, c: Vector2i) -> bool:
	if not unload_cells(craft).has(c):
		return false
	var u := craft.passenger
	craft.passenger = null
	u.has_moved = true
	_step_out(craft, u, c)
	_log("%s land from %s." % [u.name, craft.name])
	changed.emit()
	return true


func _step_out(craft: BattleUnit, u: BattleUnit, c: Vector2i) -> void:
	u.cell = c
	units.append(u)
	var path: Array[Vector2i] = [_nearest(craft.cells(), c), c]
	moved.emit(u, path)


func _nearest(cells: Array[Vector2i], to: Vector2i) -> Vector2i:
	var best := cells[0]
	for c in cells:
		if distance(c, to) < distance(best, to):
			best = c
	return best


func _kill(u: BattleUnit) -> void:
	units.erase(u)
	fallen.append(u)
	_log("%s %s." % [u.name, "is destroyed" if u.has_trait("vehicle") or not u.is_squad() else "is wiped out"])
	if u.has_trait("bursts"):
		_log("%s burst into spores." % u.name)
		_seed_spores(u, u.has_trait("sheds_spores"))
	if u.passenger:
		_bail_out(u)


## A carrier goes down with a squad aboard. Half of them crawl out of the
## wreck, if there is ground under it to stand on.
func _bail_out(craft: BattleUnit) -> void:
	var u := craft.passenger
	craft.passenger = null
	var before := u.models()
	var room := craft.cells().filter(func(c): return is_free_for(u, c))
	u.hp = 0 if room.is_empty() else floori(before / 2.0) * u.hp_per_model()
	losses[u.side] = int(losses.get(u.side, 0)) + before - u.models()
	if u.hp <= 0:
		_kill(u)
		return
	u.has_acted = true
	u.has_moved = true
	_step_out(craft, u, room[0])
	_log("%s crawl from the wreck: %d of %d live." % [u.name, u.models(), before])


# --- Turns -------------------------------------------------------------------

func start() -> void:
	started = true
	round_number = 1
	turn_team = TEAM_PLAYER
	fallen.clear()
	fled.clear()
	losses.clear()
	_start_models.clear()
	for u in units:
		u.ready_for_turn()
		u.fleeing = false
		_start_models[u.id] = u.models()
	_log("Round 1. The Order moves first.")
	changed.emit()


## Ends the current team's turn: spores hurt its units, Bloom heals and spreads,
## then the other team's units are made ready.
func end_turn() -> void:
	if not started or winner() != "":
		return
	var ending := turn_team
	for u in team_units(ending):
		var on_spores := false
		for c in u.cells():
			on_spores = on_spores or terrain_at(c) == "spores"
		if on_spores and not u.is_flyer():
			if u.has_trait("bloom"):
				u.hp = mini(u.max_hp, u.hp + 2)
			elif not u.has_trait("vael") and not u.has_trait("vehicle"):
				var before := u.models()
				u.hp -= int(data.terrain["spores"].get("damage", 0))
				losses[u.side] = int(losses.get(u.side, 0)) + before - u.models()
				_log("%s choke on Bloom spores." % u.name)
				if u.hp <= 0:
					_kill(u)
		if u.is_alive() and u.has_trait("spreads_spores"):
			_spread_spores(u.cell)
		if u.is_alive() and u.has_trait("sheds_spores"):
			_seed_spores(u, true)
	turn_team = TEAM_ENEMY if ending == TEAM_PLAYER else TEAM_PLAYER
	if turn_team == TEAM_PLAYER:
		round_number += 1
		_log("Round %d." % round_number)
	for u in team_units(turn_team):
		u.ready_for_turn()
		if u.passenger:
			u.passenger.ready_for_turn()
	var w := winner()
	if w != "":
		_log("The battle is over: %s." % ("victory" if w == TEAM_PLAYER else "defeat"))
	changed.emit()


## Covers the ground under a unit in spores, and the cells next to it if
## `around` is set.
func _seed_spores(under: BattleUnit, around := false) -> void:
	for c in under.cells():
		for d in ([Vector2i.ZERO] + DIRS if around else [Vector2i.ZERO]):
			if is_passable(c + d):
				terrain[(c.y + d.y) * width + c.x + d.x] = "spores"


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
		for u in units + aboard():
			if u.side == side:
				standing += 1
		var gone := 0
		for u in fallen:
			if u.side == side:
				gone += 1
		var away := fled.filter(func(u): return u.side == side).size()
		if standing == 0 and gone == 0 and away == 0:
			continue
		lines.append("%s: %d units standing, %d lost, %d figures fallen" % [
			data.sides[side]["name"], standing, gone, int(losses.get(side, 0))])
		if away > 0:
			lines[-1] += ", %d units fled" % away
		if side == "order":
			for u in units + aboard() + fallen:
				if u.side != "order":
					continue
				var at_start: int = _start_models.get(u.id, u.max_models())
				if u.models() < at_start:
					lines.append("  %s: %d of %d fell" % [u.name, at_start - u.models(), at_start])
			var keepers := false
			for u in units + aboard():
				keepers = keepers or (u.has_trait("heal") and u.side == "order")
			if keepers and int(losses.get("order", 0)) > 0:
				lines.append("  Strainkeepers survive to recover the fallen's Vael.")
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
		if ud["type"] == "strainkeeper":
			# Older layouts had Strainkeepers as a unit of their own.
			ud = ud.duplicate()
			ud["type"] = "line"
			ud["specialist"] = "strainkeeper"
		if b.data.units.has(ud["type"]):
			b.units.append(BattleUnit.from_dict(b.data, ud))
	b._next_id = int(d.get("next_id", b.units.size() + 1))
	return b
