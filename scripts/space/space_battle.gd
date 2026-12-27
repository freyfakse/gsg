class_name SpaceBattle
extends RefCounted
## The rules of a battle in space, with no UI. Sides take turns, as on the
## ground. In its turn a ship can move once, flying ahead and turning as far as
## its movement allows, and then fire each of its weapons once. Firing ends its
## movement.

signal changed
signal event(text: String)
## Each step of the path is Vector3i(x, y, facing).
signal moved(ship: SpaceShip, path: Array[Vector3i], jumped: bool)
## `hit` has "shield" and "hull", the damage done to each, and the target's
## "shield_left" and "hull_left".
signal fired(ship: SpaceShip, weapon: Dictionary, target: SpaceShip, hit: Dictionary)

var data: SpaceData
var width: int = 20
var height: int = 16
## Vector2i -> key into SpaceData.terrain. Empty space isn't listed.
var terrain: Dictionary = {}
var ships: Array[SpaceShip] = []
var lost: Array[SpaceShip] = []
var started := false
var turn_team: String = Battle.TEAM_PLAYER
var round_number: int = 1
var rng := RandomNumberGenerator.new()

var _next_id: int = 1


static func create(w := 20, h := 16) -> SpaceBattle:
	var b := SpaceBattle.new()
	b.data = SpaceData.load_default()
	b.width = w
	b.height = h
	b.rng.randomize()
	return b


# --- Setting up --------------------------------------------------------------

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func terrain_info(c: Vector2i) -> Dictionary:
	return data.terrain[terrain[c]] if terrain.has(c) else {}


func is_passable(c: Vector2i) -> bool:
	return in_bounds(c) and not terrain_info(c).get("impassable", false)


func ship_at(c: Vector2i) -> SpaceShip:
	for s in ships:
		if s.cell == c:
			return s
	return null


## Puts a new ship on the map, on its side's usual team unless told otherwise. Null if there is no room for it there.
func add_ship(type: String, c: Vector2i, facing := -1, ship_name := "", fittings: Array[String] = [], team := "") -> SpaceShip:
	if not is_passable(c) or ship_at(c):
		return null
	var s := SpaceShip.create(data, type, ship_name, fittings)
	s.id = _next_id
	_next_id += 1
	s.cell = c
	if team != "":
		s.team = team
	s.facing = facing if facing >= 0 else (0 if s.team == Battle.TEAM_PLAYER else 4)
	if ship_name == "":
		# Several of a kind are told apart by number.
		var n := 1
		while ships.any(func(o): return o.name == "%s %d" % [s.type_name(), n]):
			n += 1
		s.name = "%s %d" % [s.type_name(), n]
	ships.append(s)
	changed.emit()
	return s


func remove_ship(s: SpaceShip) -> void:
	ships.erase(s)
	changed.emit()


## Lays terrain, or clears it with "". Ships can't be buried.
func set_terrain(c: Vector2i, id: String) -> void:
	if not in_bounds(c) or terrain.get(c, "") == id:
		return
	if id == "":
		terrain.erase(c)
	elif not (data.terrain[id].get("impassable", false) and ship_at(c)):
		terrain[c] = id
	changed.emit()


func start() -> void:
	started = true
	turn_team = Battle.TEAM_PLAYER
	round_number = 1
	event.emit("The fleets close in.")
	changed.emit()


func team_ships(team: String) -> Array[SpaceShip]:
	var out: Array[SpaceShip] = []
	for s in ships:
		if s.team == team:
			out.append(s)
	return out


func enemies_of(s: SpaceShip) -> Array[SpaceShip]:
	return team_ships(Battle.TEAM_ENEMY if s.team == Battle.TEAM_PLAYER else Battle.TEAM_PLAYER)


## The team that has won, or "" while both still have ships.
func winner() -> String:
	if not started:
		return ""
	if team_ships(Battle.TEAM_ENEMY).is_empty():
		return Battle.TEAM_PLAYER
	if team_ships(Battle.TEAM_PLAYER).is_empty():
		return Battle.TEAM_ENEMY
	return ""


# --- Turns -------------------------------------------------------------------

func end_turn() -> void:
	if not started or winner() != "":
		return
	for s in team_ships(turn_team):
		s.slowed = 0
	if turn_team == Battle.TEAM_PLAYER:
		turn_team = Battle.TEAM_ENEMY
	else:
		turn_team = Battle.TEAM_PLAYER
		round_number += 1
		event.emit("[color=#8a90a0]Round %d[/color]" % round_number)
	for s in team_ships(turn_team):
		s.has_moved = false
		s.has_fired = false
		s.jump_rest = maxi(0, s.jump_rest - 1)
		for i in s.reloading.size():
			s.reloading[i] = maxi(0, s.reloading[i] - 1)
		s.hull = mini(s.max_hull(), s.hull + s.regrow())
		if shields_work(s, s.cell):
			s.shield = mini(s.max_shield(), s.shield + s.recharge())
	changed.emit()


## Whether it is this ship's turn to act.
func is_active(s: SpaceShip) -> bool:
	return started and winner() == "" and s.team == turn_team and s.is_alive()


func can_move(s: SpaceShip) -> bool:
	return is_active(s) and not s.has_moved and not s.has_fired


## Whether the ship has nothing left to do this turn.
func is_done(s: SpaceShip) -> bool:
	if can_move(s):
		return false
	return not enemies_of(s).any(func(t): return can_fire(s, t))


# --- Moving ------------------------------------------------------------------

## Badly damaged ships are slower and hit less hard.
func is_crippled(s: SpaceShip) -> bool:
	return s.hull <= s.max_hull() * data.rule("crippled_at")


func move_of(s: SpaceShip) -> int:
	return maxi(1, s.base_move() - (int(data.rule("crippled_move")) if is_crippled(s) else 0) - s.slowed)


## Every way the ship can end its move: Vector3i(x, y, facing) -> {"cost",
## "from": the step before it, "jump"}. Its present position is one of them.
func reachable(s: SpaceShip) -> Dictionary:
	var start_at := Vector3i(s.cell.x, s.cell.y, s.facing)
	var budget := move_of(s)
	var occupied := {}
	for other in ships:
		if other != s:
			occupied[other.cell] = true
	var out := {start_at: {"cost": 0, "from": start_at, "jump": false}}
	# Costs are small whole numbers, so steps can wait in one list per cost.
	var waiting: Array[Array] = []
	for i in budget + 1:
		waiting.append([])
	waiting[0].append(start_at)
	for cost in budget + 1:
		for at: Vector3i in waiting[cost]:
			if out[at]["cost"] < cost:
				continue
			var ahead := Vector2i(at.x, at.y) + SpaceShip.DIRECTIONS[at.z]
			var next: Array = [
				[Vector3i(at.x, at.y, posmod(at.z + 1, 8)), s.turn_cost()],
				[Vector3i(at.x, at.y, posmod(at.z - 1, 8)), s.turn_cost()],
			]
			if is_passable(ahead) and not occupied.has(ahead):
				next.append([Vector3i(ahead.x, ahead.y, at.z), int(terrain_info(ahead).get("move_cost", 1))])
			for n in next:
				var total: int = cost + n[1]
				if total <= budget and (not out.has(n[0]) or total < out[n[0]]["cost"]):
					out[n[0]] = {"cost": total, "from": at, "jump": false}
					waiting[total].append(n[0])
	if s.jump_range() > 0 and s.jump_rest == 0 and not is_anchored(s, s.cell):
		for y in range(s.cell.y - s.jump_range(), s.cell.y + s.jump_range() + 1):
			for x in range(s.cell.x - s.jump_range(), s.cell.x + s.jump_range() + 1):
				var c := Vector2i(x, y)
				if not is_passable(c) or occupied.has(c) or not _within(s.cell, c, s.jump_range()) or is_anchored(s, c):
					continue
				for f in 8:
					var end := Vector3i(x, y, f)
					if not out.has(end):
						out[end] = {"cost": budget, "from": start_at, "jump": true}
	return out


## Whether an enemy's anchor keeps the ship from jumping out of or into a cell.
func is_anchored(s: SpaceShip, c: Vector2i) -> bool:
	return enemies_of(s).any(func(e): return e.anchor_range() > 0 and _within(e.cell, c, e.anchor_range()))


## Moves a ship to one of the ends that reachable() gives.
func move_ship(s: SpaceShip, end: Vector3i) -> bool:
	if not can_move(s):
		return false
	var options := reachable(s)
	var start_at := Vector3i(s.cell.x, s.cell.y, s.facing)
	if not options.has(end) or end == start_at:
		return false
	var path: Array[Vector3i] = [end]
	while path[0] != start_at:
		path.push_front(options[path[0]]["from"])
	var jumped: bool = options[end]["jump"]
	s.cell = Vector2i(end.x, end.y)
	s.facing = end.z
	s.has_moved = true
	if jumped:
		s.jump_rest = s.jump_cooldown()
		event.emit("%s jumps." % _named(s))
	if not shields_work(s, s.cell):
		s.shield = 0
	moved.emit(s, path, jumped)
	changed.emit()
	return true


# --- Firing ------------------------------------------------------------------

func shields_work(_s: SpaceShip, c: Vector2i) -> bool:
	return not terrain_info(c).get("no_shields", false)


func _within(a: Vector2i, b: Vector2i, cells: float) -> bool:
	return Vector2(a).distance_to(b) <= cells + 0.5


## Whether nothing solid lies between two cells.
func has_clear_shot(a: Vector2i, b: Vector2i) -> bool:
	var steps := ceili(Vector2(a).distance_to(b) * 4.0)
	for i in range(1, steps):
		var c := Vector2i(Vector2(a).lerp(b, float(i) / steps).round())
		if c != a and c != b and terrain_info(c).get("blocks_sight", false):
			return false
	return true


## Whether a weapon could hit a cell from a position, ready or not.
func weapon_reaches(w: Dictionary, from: Vector2i, facing: int, target: Vector2i) -> bool:
	if from == target or not _within(from, target, w["range"]):
		return false
	if w.has("min_range") and _within(from, target, w["min_range"] - 1):
		return false
	return SpaceShip.bears(w["arc"], from, facing, target) and has_clear_shot(from, target)


## Damage a weapon is likely to do to a target, before shields. The part of it
## the target turns towards the attacker matters: the bow is best protected,
## and the engines at the stern the least.
func expected_damage(s: SpaceShip, w: Dictionary, target: SpaceShip, from: Vector2i) -> float:
	var power := float(w["power"])
	if is_crippled(s):
		power *= data.rule("crippled_power")
	match side_hit(target, from):
		"bow":
			power *= data.rule("bow_factor")
		"stern":
			power *= data.rule("stern_factor")
	power *= 1.0 - float(terrain_info(target.cell).get("cover", 0)) / 100.0
	if not w.get("tracking", false):
		power *= 1.0 - target.evasion() / 100.0
	return maxf(1.0, power - target.armour())


## "bow", "side" or "stern": what an attacker at a cell would hit.
func side_hit(target: SpaceShip, from: Vector2i) -> String:
	var a := absf(SpaceShip.bearing(target.cell, target.facing, from))
	return "bow" if a <= 45.1 else ("stern" if a >= 134.9 else "side")


## Mounts that could fire at a target now.
func mounts_on(s: SpaceShip, target: SpaceShip) -> Array[int]:
	var out: Array[int] = []
	if not is_active(s) or target.team == s.team or not target.is_alive():
		return out
	for i in s.weapons.size():
		if s.ready_to_fire(i) and weapon_reaches(s.weapons[i], s.cell, s.facing, target.cell):
			out.append(i)
	return out


func can_fire(s: SpaceShip, target: SpaceShip) -> bool:
	return not mounts_on(s, target).is_empty()


## What firing everything that bears would likely do: {"shield", "hull",
## "destroys", "side", "weapons": their names}.
func forecast(s: SpaceShip, target: SpaceShip) -> Dictionary:
	var shield := target.shield
	var hull := target.hull
	var names: Array[String] = []
	for i in mounts_on(s, target):
		var w := s.weapons[i]
		names.append(w["name"])
		var damage := roundi(expected_damage(s, w, target, s.cell))
		var soaked := 0 if w.get("pierces", false) else mini(shield, damage)
		shield -= soaked
		hull = maxi(0, hull - damage + soaked)
	return {"shield": target.shield - shield, "hull": target.hull - hull, "destroys": hull == 0,
		"side": side_hit(target, s.cell), "weapons": names}


## Fires every weapon that bears on the target.
func fire(s: SpaceShip, target: SpaceShip) -> bool:
	var any := false
	for i in mounts_on(s, target):
		if target.is_alive() and s.is_alive():
			any = fire_mount(s, i, target) or any
	return any


func fire_mount(s: SpaceShip, mount: int, target: SpaceShip) -> bool:
	if not mounts_on(s, target).has(mount):
		return false
	var w := s.weapons[mount]
	var luck := data.rule("luck")
	var damage := maxi(1, roundi(expected_damage(s, w, target, s.cell) * rng.randf_range(1.0 - luck, 1.0 + luck)))
	var soaked := 0 if w.get("pierces", false) else mini(target.shield, damage)
	var through := mini(target.hull, damage - soaked)
	target.shield -= soaked
	target.hull -= through
	s.has_fired = true
	s.reloading[mount] = 1 + int(w.get("reload", 0))
	target.slowed = maxi(target.slowed, int(w.get("slows", 0)))
	var arms: String = w["name"] if w["effect"] == "craft" else String(w["name"]).to_lower()
	var text := "%s hits %s with its %s: " % [_named(s), _named(target), arms]
	if soaked > 0:
		text += "%d to the shields" % soaked + (", " if through > 0 else ".")
	if through > 0:
		text += "%d to the hull." % through
	event.emit(text)
	fired.emit(s, w, target, {"shield": soaked, "hull": through, "shield_left": target.shield, "hull_left": target.hull})
	if w.get("spends", false):
		s.hull = 0
	if not target.is_alive():
		s.kills += 1
		_lose(target)
		event.emit("[b]%s is destroyed.[/b]" % _named(target))
	if not s.is_alive():
		_lose(s)
	if winner() != "":
		event.emit("[b]The battle is over.[/b]")
	changed.emit()
	return true


func _lose(s: SpaceShip) -> void:
	ships.erase(s)
	lost.append(s)


func _named(s: SpaceShip) -> String:
	return "[color=#%s]%s[/color]" % [SpaceData.colour_of_side(s.flag()).lightened(0.25).to_html(false), s.name]


# --- Layouts -----------------------------------------------------------------

## The map and where everyone starts, not a battle under way.
func to_dict() -> Dictionary:
	var t := []
	for c in terrain:
		t.append([c.x, c.y, terrain[c]])
	return {"width": width, "height": height, "terrain": t, "ships": ships.map(func(s): return s.to_dict())}


static func from_dict(d: Dictionary) -> SpaceBattle:
	var b := create(int(d["width"]), int(d["height"]))
	for t in d["terrain"]:
		if b.data.terrain.has(t[2]):
			b.terrain[Vector2i(int(t[0]), int(t[1]))] = t[2]
	for sd in d["ships"]:
		if b.data.ships.has(sd["type"]):
			var fittings: Array[String] = []
			fittings.assign(sd["fittings"])
			b.add_ship(sd["type"], Vector2i(int(sd["x"]), int(sd["y"])), int(sd["facing"]), sd["name"], fittings, sd.get("team", ""))
	return b
