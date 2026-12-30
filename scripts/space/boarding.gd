class_name Boarding
extends RefCounted
## A boarding fought out on the decks of the enemy ship, by the rules of ground
## battles. First the player picks the squads to send and where they go in: by
## the breach at the left, in drop pods anywhere aboard, or in a Stormcraft.
## Nothing is spent until begin(), so they can still think better of it.

## What a squad can be armed as. Only one can be the Captain's.
const TYPES: Array[String] = ["line", "assault", "heavy", "scout", "captain"]
## A force this large is led by a Captain unless the player says otherwise.
const CAPTAIN_FROM := 4
## Columns of the breach that squads line up in, best first, counted back from
## the hull.
const PREFERRED_COLUMNS := {"heavy": [3, 2, 1], "captain": [2, 1, 3]}

var fleet: SpaceBattle
var ship: SpaceShip
var target: SpaceShip
var battle: Battle
## Where squads who cross in boarding craft break in, and Stormcraft wait.
var breach: Rect2i
## Every squad the ship has to send, going or not.
var squads: Array[BattleUnit] = []
## Its Stormcraft, if they are ready to fly.
var craft: Array[BattleUnit] = []
## Whether boarding craft can cross. If not, only pods and Stormcraft can.
var has_breach := false
## The most squads that can go. In the campaign there can be more aboard.
var most: int = 0
## Squad -> the real warriors in it, in the campaign.
var members: Dictionary = {}
var _sent: Array[ShipSquad] = []


static func create(space: SpaceBattle, from: SpaceShip, to: SpaceShip) -> Boarding:
	var o := Boarding.new()
	o.fleet = space
	o.ship = from
	o.target = to
	o.has_breach = space.breach_open(from.cell, to)
	var extent := ShipDecks.size_of(to.interior(), to.length())
	o.battle = Battle.create(extent.x, extent.y)
	o.battle.roofed = true
	# A ship has the same decks however often it is boarded.
	o.battle.rng.seed = hash([space.rng.seed, to.id])
	ShipDecks.lay(o.battle, to.interior())
	var room := room_for(space.stormcraft_ready(from), from.troops, extent.y)
	ShipDecks.add_room(o.battle, room - ShipDecks.OUTSIDE)
	o.breach = Rect2i(0, 0, room, extent.y)
	for type in o.garrison():
		var u := o._place_defender(type)
		# Damage to the ship thins its crew.
		u.hp = maxi(1, roundi(u.max_hp * (0.5 + 0.5 * to.hull / to.max_hull())))
	o.most = from.troops
	for q in from.roster:
		var u := Siege.raise(o.battle, q.type, q.name, q.weapon, q.specialist, q.warriors)
		o.squads.append(u)
		o.members[u] = q
	for i in 0 if from.mustered else from.troops:
		o.squads.append(o._raise("captain" if i == 0 and from.troops >= CAPTAIN_FROM else TYPES[i % 2]))
	for i in space.stormcraft_ready(from):
		var u := o.battle.make_unit("stormcraft")
		u.name = "Stormcraft %d" % (i + 1)
		o.craft.append(u)
	o.battle.changed.connect(o._turn_back)
	o.deploy_all()
	return o


## Columns the breach needs so that everybody fits, however small the ship.
static func room_for(flying: int, on_foot: int, rows: int) -> int:
	var side := int(CombatData.load_default().units["stormcraft"]["size"])
	var columns := ShipDecks.OUTSIDE
	while flying > (columns / side) * (rows / side) or columns * rows < flying * side * side + on_foot:
		columns += 1
	return columns


## A squad named after `leader`, or after somebody new.
func _raise(type: String, weapon := "", leader := "") -> BattleUnit:
	var u := battle.make_unit(type)
	u.fit_out(battle.data, weapon, "")
	u.name = "%s (%s)" % [u.type_name(), leader if leader != "" else NameGen.warrior_name(battle.rng).split(" ")[-1]]
	return u


## The name of whoever leads a squad.
static func leader_of(u: BattleUnit) -> String:
	return u.name.get_slice("(", 1).trim_suffix(")")


## The unit types that hold the ship.
func garrison() -> Array[String]:
	var types: Array = fleet.data.garrisons[defenders()]
	var out: Array[String] = []
	for i in maxi(1, roundi((target.crew + target.troops) * _units_per_crew())):
		out.append(types[i % types.size()])
	return out


## Key into the garrisons of the data.
func defenders() -> String:
	return target.flag() if fleet.data.garrisons.has(target.flag()) else target.race()


func _units_per_crew() -> float:
	return float(fleet.data.garrison_size[defenders()])


func _place_defender(type: String) -> BattleUnit:
	var free: Array[Vector2i] = []
	for y in battle.height:
		for x in range(breach.end.x + 3, battle.width):
			var c := Vector2i(x, y)
			if battle.is_passable(c) and battle.unit_at(c) == null:
				free.append(c)
	return battle.add_unit(type, free[battle.rng.randi_range(0, free.size() - 1)])


# --- Deployment --------------------------------------------------------------

func can_command(u: BattleUnit) -> bool:
	return not battle.started and (squads.has(u) or craft.has(u))


func is_deployed(u: BattleUnit) -> bool:
	return battle.units.has(u) or battle.aboard().has(u)


func deployed() -> Array[BattleUnit]:
	return squads.filter(is_deployed)


## Whether as many squads are going as can, without this one.
func is_full(u: BattleUnit) -> bool:
	return squads.has(u) and not is_deployed(u) and deployed().size() >= most


## Arms a squad as another type, where it stands, with special weapons of that
## type or "" for standard arms. The Captain only leads one: whoever had them
## becomes a line squad.
func rearm(u: BattleUnit, type: String, weapon := "") -> BattleUnit:
	if not can_command(u) or not squads.has(u) or members.has(u) or (u.type_id == type and u.weapon_id == weapon):
		return u
	if type == "captain" and u.type_id != "captain":
		for other in squads.duplicate():
			if other.type_id == "captain":
				_swap(other, "line")
	var armed := _swap(u, type, weapon)
	battle.changed.emit()
	return armed


func _swap(u: BattleUnit, type: String, weapon := "") -> BattleUnit:
	var armed := _raise(type, weapon, leader_of(u))
	armed.cell = u.cell
	squads[squads.find(u)] = armed
	var at := battle.units.find(u)
	if at >= 0:
		battle.units[at] = armed
	for c in craft:
		if c.passenger == u:
			c.passenger = armed
	return armed


func in_pod(u: BattleUnit) -> bool:
	return squads.has(u) and battle.units.has(u) and not breach.has_point(u.cell)


func pods_used() -> int:
	return squads.filter(in_pod).size()


## Free cells by the breach, for squads if there is one and for Stormcraft.
func deploy_cells(u: BattleUnit) -> Dictionary:
	var out := {}
	if not can_command(u) or not (has_breach or craft.has(u)) or is_full(u):
		return out
	for y in range(breach.position.y, breach.end.y):
		for x in range(breach.position.x, breach.end.x):
			var c := Vector2i(x, y)
			if u.cells_at(c).all(func(part): return breach.has_point(part)) and battle.is_free_for(u, c):
				out[c] = 0
	return out


## Free cells aboard where a drop pod can put a squad.
func pod_cells(u: BattleUnit) -> Dictionary:
	var out := {}
	if not can_command(u) or not squads.has(u) or is_full(u) or (not in_pod(u) and pods_used() >= ship.pods()):
		return out
	for y in battle.height:
		for x in range(breach.end.x, battle.width):
			if battle.is_free_for(u, Vector2i(x, y)):
				out[Vector2i(x, y)] = 0
	return out


func deploy(u: BattleUnit, c: Vector2i) -> bool:
	if not deploy_cells(u).has(c) and not pod_cells(u).has(c):
		return false
	_put(u, c)
	battle.changed.emit()
	return true


func _put(u: BattleUnit, c: Vector2i) -> void:
	_step_off(u)
	u.cell = c
	if not battle.units.has(u):
		battle.units.append(u)


func _step_off(u: BattleUnit) -> void:
	for c in craft:
		if c.passenger == u:
			c.passenger = null


## Puts a squad in a Stormcraft, which must be deployed itself.
func embark(u: BattleUnit, into: BattleUnit) -> bool:
	if not can_command(u) or not squads.has(u) or not craft.has(into) or not battle.units.has(into) or into.passenger or is_full(u):
		return false
	_step_off(u)
	battle.units.erase(u)
	into.passenger = u
	battle.changed.emit()
	return true


## Puts a squad in a Stormcraft in place of whoever is in it, or nobody if null.
## The one who gets out takes the other's place, or else lines up at the breach
## if they can, and stays behind if they can't.
func assign(into: BattleUnit, u: BattleUnit) -> bool:
	var out := into.passenger
	if not can_command(into) or not craft.has(into) or not battle.units.has(into) or u == out:
		return false
	var from := _craft_with(u) if u else null
	var stood := u.cell if u and battle.units.has(u) else Battle.NOWHERE
	into.passenger = null
	if u and not embark(u, into):
		into.passenger = out
		return false
	if out:
		var free := deploy_cells(out)
		if from:
			from.passenger = out
		elif stood != Battle.NOWHERE:
			_put(out, stood)
		elif not free.is_empty():
			_put(out, _preferred_cell(out, free))
	battle.changed.emit()
	return true


func _craft_with(u: BattleUnit) -> BattleUnit:
	for c in craft:
		if c.passenger == u:
			return c
	return null


## A squad or Stormcraft stays behind, and so does a squad aboard it.
func hold_back(u: BattleUnit) -> bool:
	if not can_command(u) or not is_deployed(u):
		return false
	_step_off(u)
	u.passenger = null
	battle.units.erase(u)
	battle.changed.emit()
	return true


func hold_back_all() -> void:
	for u in squads + craft:
		hold_back(u)


## Finds a way in for every squad in reserve: by the breach if there is one,
## or else in the Stormcraft first and then in pods, near the stern.
func deploy_all() -> void:
	if battle.started:
		return
	for u in craft + squads:
		if is_deployed(u) or is_full(u):
			continue
		var free := deploy_cells(u)
		if not free.is_empty():
			_put(u, _preferred_cell(u, free))
			continue
		if craft.has(u):
			continue
		var empty := craft.filter(func(c): return battle.units.has(c) and c.passenger == null)
		if not empty.is_empty():
			empty[0].passenger = u
			continue
		var landing := pod_cells(u).keys()
		if not landing.is_empty():
			landing.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and absi(a.y - battle.height / 2) < absi(b.y - battle.height / 2)))
			_put(u, landing[0])
	battle.changed.emit()


func _preferred_cell(u: BattleUnit, free: Dictionary) -> Vector2i:
	# Stormcraft keep out of the way, along the edge.
	if craft.has(u):
		var cells := free.keys()
		cells.sort()
		return cells[0]
	for back in PREFERRED_COLUMNS.get(u.type_id, [1, 2, 3]):
		for i in battle.height:
			var c := Vector2i(breach.end.x - back, battle.height / 2 + (i + 1) / 2 * (1 if i % 2 == 0 else -1))
			if free.has(c):
				return c
	return free.keys()[0]


## Sends off whoever is deployed, and starts the fight.
func begin() -> bool:
	var flying := craft.filter(is_deployed)
	if battle.started or deployed().is_empty():
		return false
	_sent.assign(deployed().filter(func(u): return members.has(u)).map(func(u): return members[u]))
	var force := fleet.launch_boarders(ship, target, deployed().size(), flying.size(), _sent)
	if force.is_empty():
		return false
	for u in deployed() + flying:
		u.hp = maxi(1, roundi(u.max_hp * force["arriving"]))
	battle.rng.seed = fleet.rng.randi()
	battle.start()
	return true


# --- Aftermath ---------------------------------------------------------------

## Stormcraft can't take a ship alone: once every squad has fallen, they leave.
func _turn_back() -> void:
	if battle.started and deployed().is_empty():
		for u in craft:
			battle.units.erase(u)


## Carries the outcome back to the fleets. Boarders who give up are lost.
func settle() -> void:
	var won := battle.winner() == Battle.TEAM_PLAYER
	var left := 0.0
	if won:
		for u in deployed():
			left += u.strength()
	else:
		for u in battle.team_units(Battle.TEAM_ENEMY):
			left += u.strength() / _units_per_crew()
	for u in craft:
		if not u.is_alive():
			ship.lose_stormcraft(fleet.data)
	for u in members:
		if _sent.has(members[u]):
			members[u].kills += u.kills
			members[u].lose(members[u].warriors.size() - (u.models() if won and is_deployed(u) else 0), battle.rng)
	fleet.settle_boarding(ship, target, won, left, _sent)
