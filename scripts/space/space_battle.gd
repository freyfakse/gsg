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
## `was_flag` is the target's flag() before.
signal boarded(ship: SpaceShip, target: SpaceShip, won: bool, was_flag: String)
## A ship has left the map.
signal withdrew(ship: SpaceShip)

var data: SpaceData
var width: int = 20
var height: int = 16
## Vector2i -> key into SpaceData.terrain. Empty space isn't listed.
var terrain: Dictionary = {}
var ships: Array[SpaceShip] = []
var lost: Array[SpaceShip] = []
## Guns of the world below. They fire for the player at the end of each of the
## player's turns, and nothing can hit them.
var batteries: Array[SpaceShip] = []
## Whether the player's ships can leave by the left edge of the map.
var can_retreat := false
## Ships that did.
var escaped: Array[SpaceShip] = []
var started := false
var turn_team: String = Battle.TEAM_PLAYER
var round_number: int = 1
var rng := RandomNumberGenerator.new()
## Picks names, apart from the dice of battle.
var _name_dice := RandomNumberGenerator.new()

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
		var taken := (ships + lost).map(func(o): return o.name)
		s.name = ShipNames.pick("oathbreakers" if s.flag() == "oathbreakers" else type, taken, _name_dice)
		# Those that nobody names are told apart by number.
		var n := 1
		while s.name == "" or taken.has(s.name):
			s.name = "%s %d" % [s.type_name(), n]
			n += 1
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
	if turn_team == Battle.TEAM_PLAYER:
		_fire_batteries()
		if winner() != "":
			return
	for s in team_ships(turn_team):
		s.slowed = 0
	for s in ships:
		s.hit_by.clear()
	if turn_team == Battle.TEAM_PLAYER:
		turn_team = Battle.TEAM_ENEMY
	else:
		turn_team = Battle.TEAM_PLAYER
		round_number += 1
		event.emit("[color=#8a90a0]Round %d[/color]" % round_number)
	for s in team_ships(turn_team):
		s.has_moved = false
		s.has_fired = false
		s.has_boarded = false
		s.jump_rest = maxi(0, s.jump_rest - 1)
		for i in s.reloading.size():
			s.reloading[i] = maxi(0, s.reloading[i] - 1)
		s.hull = mini(s.max_hull(), s.hull + s.regrow())
		if shields_work(s, s.cell):
			s.shield = mini(s.max_shield(), s.shield + s.recharge())
		if s.spawns() != "":
			_spawn(s)
	changed.emit()


## Puts guns on the ground below the map, spread along its lower edge.
func add_batteries(count: int) -> void:
	for i in count:
		var g := SpaceShip.create(data, "levy_battery", "Levy battery %d" % (i + 1) if count > 1 else "Levy battery")
		g.id = -1 - i
		g.team = Battle.TEAM_PLAYER
		g.cell = Vector2i(roundi((i + 1.0) * width / (count + 1.0)), height)
		g.facing = 6
		batteries.append(g)


## Each battery hits whatever it hurts most.
func _fire_batteries() -> void:
	for g in batteries:
		g.reloading.fill(0)
		var best: SpaceShip = null
		var best_score := 0.0
		for t in enemies_of(g):
			if mounts_on(g, t).is_empty():
				continue
			var damage := expected_damage(g, g.weapons[0], t, g.cell)
			var score := damage + 20.0 * damage / (t.hull + t.shield)
			if score > best_score:
				best_score = score
				best = t
		if best:
			fire_mount(g, 0, best)


## Counts down to a ship's next offspring, and launches it if there is room.
func _spawn(s: SpaceShip) -> void:
	s.spawn_rest = maxi(0, s.spawn_rest - 1)
	if s.spawn_rest > 0:
		return
	for i in [0, 1, -1, 2, -2, 3, -3, 4]:
		var facing := posmod(s.facing + i, 8)
		var young := add_ship(s.spawns(), s.cell + SpaceShip.DIRECTIONS[facing], facing, "", [] as Array[String], s.team)
		if young:
			s.spawn_rest = s.spawn_cooldown()
			event.emit("%s launches %s." % [_named(s), _named(young)])
			return


## Whether it is this ship's turn to act.
func is_active(s: SpaceShip) -> bool:
	return started and winner() == "" and s.team == turn_team and s.is_alive()


func can_move(s: SpaceShip) -> bool:
	return is_active(s) and not s.has_moved and not s.has_fired and not s.has_boarded


## Whether the ship has nothing left to do this turn.
func is_done(s: SpaceShip) -> bool:
	if can_move(s):
		return false
	return not enemies_of(s).any(func(t): return can_fire(s, t) or can_board(s, t))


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
				next.append([Vector3i(ahead.x, ahead.y, at.z), 1 if s.lurks() else int(terrain_info(ahead).get("move_cost", 1))])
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


## Whether a ship can leave the battle from where it is.
func can_leave(s: SpaceShip) -> bool:
	return can_retreat and is_active(s) and s.team == Battle.TEAM_PLAYER and s.cell.x == 0 and not s.has_fired and not s.has_boarded


func leave(s: SpaceShip) -> bool:
	if not can_leave(s):
		return false
	ships.erase(s)
	escaped.append(s)
	event.emit("%s leaves the battle." % _named(s))
	withdrew.emit(s)
	if winner() != "":
		event.emit("[b]The battle is over.[/b]")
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
	power *= 1.0 - cover_of(target) / 100.0
	power *= 1.0 + s.line_bonus() * mini(_line_mates(s, from), int(data.rule("line_ships"))) / 100.0
	if target.hit_by.any(func(id): return id != s.id):
		power *= 1.0 + s.pack_bonus() / 100.0
	if w["effect"] in ["torpedo", "craft"]:
		power *= 1.0 - screen_over(target)
	if not w.get("tracking", false):
		power *= 1.0 - target.evasion() / 100.0
	return maxf(1.0, power - target.armour())


## Percent off the damage a ship takes, from what floats around it.
func cover_of(s: SpaceShip) -> float:
	var ground := terrain_info(s.cell)
	if s.lurks() and terrain.get(s.cell, "") == "asteroids":
		return data.rule("lurk_cover")
	return float(ground.get("cover", 0))


## Ships that would fight in line with this one if it were at a cell.
func _line_mates(s: SpaceShip, at: Vector2i) -> int:
	if s.line_bonus() == 0:
		return 0
	return team_ships(s.team).filter(func(o): return o != s and o.line_bonus() > 0 and _within(at, o.cell, data.rule("near"))).size()


## Share of torpedoes, craft and boarders shot down on their way to a ship.
func screen_over(target: SpaceShip) -> float:
	var total := 0
	for s in team_ships(target.team):
		if s.screen() > 0 and _within(s.cell, target.cell, data.rule("near")):
			total += s.screen()
	return minf(total, data.rule("screen_most")) / 100.0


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
	target.corroded += int(w.get("corrodes", 0))
	if not target.hit_by.has(s.id):
		target.hit_by.append(s.id)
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


# --- Boarding ----------------------------------------------------------------

## Whether a ship could send boarders from a cell. Drop pods and Stormcraft go
## further than boarding craft, and through shields.
func boarders_reach(s: SpaceShip, from: Vector2i, target: SpaceShip) -> bool:
	return target.can_be_boarded() and boarders_sent(s, from, target) > 0


## Whether boarding craft can cross from a cell: they need the shields down.
func breach_open(from: Vector2i, target: SpaceShip) -> bool:
	return target.shield == 0 and _within(from, target.cell, data.rule("board_range")) and has_clear_shot(from, target.cell)


## Stormcraft a ship has that haven't flown lately.
func stormcraft_ready(s: SpaceShip) -> int:
	var mount := s.craft_mount()
	return s.fittings.count(Ship.STORMCRAFT_BAY) if mount >= 0 and s.ready_to_fire(mount) else 0


func can_board(s: SpaceShip, target: SpaceShip) -> bool:
	return is_active(s) and not s.has_boarded and target.team != s.team and target.is_alive() and boarders_reach(s, s.cell, target)


## The most squads a ship can send across: all it has or, where boarding craft
## can't go, as many as its pods and Stormcraft carry.
func boarders_sent(s: SpaceShip, from: Vector2i, target: SpaceShip) -> int:
	if s.troops == 0:
		return 0
	if breach_open(from, target):
		return s.troops
	if _within(from, target.cell, data.rule("pod_range")) and has_clear_shot(from, target.cell):
		return mini(s.troops, s.pods() + stormcraft_ready(s))
	return 0


## How strongly a ship is held, in squads. Damage thins its crew.
func defence_of(target: SpaceShip) -> float:
	return (target.crew + target.troops) * (0.5 + 0.5 * target.hull / target.max_hull())


## Chance that all the boarders a ship can send from a cell take a target.
func boarding_odds(s: SpaceShip, from: Vector2i, target: SpaceShip) -> float:
	return _odds(_weight(boarders_sent(s, from, target), stormcraft_ready(s)) * (1.0 - screen_over(target)), defence_of(target))


## What squads and the Stormcraft with them are worth together, in squads.
func _weight(squads: int, craft: int) -> float:
	return squads + craft * data.rule("craft_worth")


static func _odds(boarders: float, defence: float) -> float:
	return clampf(boarders * boarders / (boarders * boarders + defence * defence), 0.05, 0.95)


## Sends boarders off, all that can go unless told otherwise. Gives {"squads",
## "craft": the Stormcraft with them, "arriving": the share of them that gets
## past the target's screen, "sent": the real squads among them}, or nothing if
## they can't go. `chosen` says which squads of the roster go. settle_boarding()
## must follow.
func launch_boarders(s: SpaceShip, target: SpaceShip, squads := -1, craft := -1, chosen: Array[ShipSquad] = []) -> Dictionary:
	if not can_board(s, target) or squads == 0:
		return {}
	var most := boarders_sent(s, s.cell, target)
	squads = most if squads < 0 else mini(squads, most)
	craft = stormcraft_ready(s) if craft < 0 else mini(craft, stormcraft_ready(s))
	var sent: Array[ShipSquad] = chosen
	if s.mustered and sent.is_empty():
		sent = s.roster.slice(0, squads)
	var force := {"squads": squads, "craft": craft, "arriving": 1.0 - screen_over(target), "sent": sent}
	s.has_boarded = true
	s.troops -= squads
	for q in sent:
		s.roster.erase(q)
	s.ready_boarders()
	if craft > 0:
		var mount := s.craft_mount()
		s.reloading[mount] = 1 + int(s.weapons[mount].get("reload", 0))
	event.emit("%s sends %d %s%s to board %s." % [_named(s), squads, "squad" if squads == 1 else "squads",
		" and %d Stormcraft" % craft if craft > 0 else "", _named(target)])
	if force["arriving"] < 1.0:
		event.emit("Its escorts shoot down %d%% of them." % roundi((1.0 - force["arriving"]) * 100.0))
	return force


## Boards a ship and lets chance decide the fight.
func board(s: SpaceShip, target: SpaceShip) -> bool:
	var force := launch_boarders(s, target)
	if force.is_empty():
		return false
	var boarders: float = _weight(force["squads"], force["craft"]) * force["arriving"]
	var defence := defence_of(target)
	var won := rng.randf() < _odds(boarders, defence)
	var toll := 0.6 * rng.randf_range(0.6, 1.2) * (defence / boarders if won else boarders / defence)
	var share := clampf(1.0 - toll, 0.15, 1.0)
	ShipSquad.thin(force["sent"], share * force["arriving"] if won else 0.0, rng)
	settle_boarding(s, target, won, (force["squads"] * force["arriving"] if won else float(target.crew + target.troops)) * share, force["sent"])
	return true


## Ends a boarding. `left` is what remains of the winners, in squads. A ship
## that is taken changes sides, and can act from its new owner's next turn. An
## alien ship is destroyed instead, and the boarders return. `sent` are the real
## squads that went, with their losses already taken.
func settle_boarding(s: SpaceShip, target: SpaceShip, won: bool, left: float, sent: Array[ShipSquad] = []) -> void:
	var remain := maxi(1, roundi(left))
	var back := sent.filter(func(q): return not q.warriors.is_empty())
	var was_flag := target.flag()
	if won and not target.can_be_taken():
		if s.mustered:
			s.roster.append_array(back)
			s.ready_boarders()
		else:
			s.troops += remain
		s.kills += 1
		target.hull = 0
		event.emit("[b]%s is destroyed from within.[/b] The boarders return." % _named(target))
		boarded.emit(s, target, true, was_flag)
		_lose(target)
	elif won:
		event.emit("[b]%s is taken![/b] The boarders stay on as its crew." % _named(target))
		s.kills += 1
		target.captor = s.flag()
		target.ally = s.ally
		target.team = s.team
		target.crew = remain
		target.troops = 0
		target.roster.assign(back)
		target.shield = 0
		target.slowed = 0
		target.has_moved = true
		target.has_fired = true
		target.has_boarded = true
		for i in target.reloading.size():
			target.reloading[i] = maxi(1, target.reloading[i])
		boarded.emit(s, target, true, was_flag)
	else:
		event.emit("%s fights the boarders off." % _named(target))
		target.troops = mini(target.troops, remain)
		target.crew = remain - target.troops
		boarded.emit(s, target, false, was_flag)
	if winner() != "":
		event.emit("[b]The battle is over.[/b]")
	changed.emit()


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
