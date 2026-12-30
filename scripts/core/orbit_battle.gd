class_name OrbitBattle
extends RefCounted
## The link between the campaign and a battle in space: puts the order's ships
## over a threatened world against the fleet that holds its orbit, with the
## cohorts aboard as boarders, any Navy squadrons there beside them and the
## Levy's guns below. Nothing in the campaign
## changes until GameState.resolve_orbit().

const SIZE := Vector2i(20, 16)
## Columns ships line up in, the front one first.
const OUR_COLUMNS := [3, 1]
const FOE_COLUMNS := [16, 18]

var world: World
var battle: SpaceBattle
## SpaceShip -> the Ship of the order it stands for.
var ours: Dictionary = {}
## SpaceShip -> its entry in World.fleet.
var foes: Dictionary = {}
## Navy squadrons on the order's side, or on their own.
var squadrons: Array[Squadron] = []
## SpaceShip -> {"squadron", "entry": its entry in Squadron.ships}.
var navy: Dictionary = {}
## Every squad aboard when the battle began.
var squads: Array[ShipSquad] = []


## `map_seed` lays out the battlefield, `dice_seed` decides the luck.
static func create(over: World, ships: Array[Ship], order: Order, map_seed: int, dice_seed: int, beside: Array[Squadron] = []) -> OrbitBattle:
	var o := OrbitBattle.new()
	o.world = over
	var b := SpaceBattle.create(SIZE.x, SIZE.y)
	o.battle = b
	b.can_retreat = true
	SpacePresets.scatter(b, map_seed)
	b.rng.seed = dice_seed
	b.add_batteries(over.batteries())
	# The biggest take the middle of the line.
	var line := ships.duplicate()
	line.sort_custom(func(x, y): return Ship.HULLS[x.hull]["length"] > Ship.HULLS[y.hull]["length"])
	for ship: Ship in line:
		var s := b.add_ship(ship.hull, o._post(OUR_COLUMNS), 0, ship.name, ship.fittings, Battle.TEAM_PLAYER)
		s.hull = maxi(1, roundi(s.max_hull() * ship.condition))
		s.muster(o._squads_aboard(ship, order))
		o.ours[s] = ship
	o.squadrons = beside
	for squadron in beside:
		for entry in squadron.ships:
			var s := b.add_ship(entry["type"], o._post(OUR_COLUMNS), 0, entry["name"], [] as Array[String], Battle.TEAM_PLAYER)
			s.hull = clampi(int(entry["hull"]), 1, s.max_hull())
			o.navy[s] = {"squadron": squadron, "entry": entry}
	var big_first := over.fleet.duplicate()
	big_first.sort_custom(func(x, y): return b.data.ships[x["type"]]["hull"] > b.data.ships[y["type"]]["hull"])
	for entry in big_first:
		var s := b.add_ship(entry["type"], o._post(FOE_COLUMNS), 4, entry["name"], [] as Array[String], Battle.TEAM_ENEMY)
		s.hull = clampi(int(entry["hull"]), 1, s.max_hull())
		o.foes[s] = entry
	return o


## The Captain stays aboard unless the player sends them: they come last.
func _squads_aboard(ship: Ship, order: Order) -> Array[ShipSquad]:
	var out: Array[ShipSquad] = []
	var captains: Array[ShipSquad] = []
	for c in order.cohorts_aboard(ship):
		for mustered in CohortPlan.muster(c, order.designs):
			var q := ShipSquad.create(mustered, c)
			(captains if q.type == "captain" else out).append(q)
	out.append_array(captains)
	squads.append_array(out)
	return out


## The next free place in line: every other row from the middle out, then the
## rows between, then the same in the column behind.
func _post(columns: Array) -> Vector2i:
	for x in columns:
		for odd in 2:
			for i in SIZE.y:
				var y := SIZE.y / 2 + (i + 1) / 2 * (1 if i % 2 == 0 else -1)
				var c := Vector2i(x, y)
				if posmod(y - SIZE.y / 2, 2) == odd and battle.is_passable(c) and battle.ship_at(c) == null:
					return c
	# A huge fleet: anywhere on its side of the map.
	for x in SIZE.x:
		for y in SIZE.y:
			var c := Vector2i(x if columns == OUR_COLUMNS else SIZE.x - 1 - x, y)
			if battle.is_passable(c) and battle.ship_at(c) == null:
				return c
	return Vector2i.ZERO


func is_won() -> bool:
	return battle.winner() == Battle.TEAM_PLAYER


## Enemy ships taken and still in the player's hands. The Navy has no boarders,
## so they are all the order's.
func prizes() -> Array[SpaceShip]:
	return (battle.team_ships(Battle.TEAM_PLAYER) + battle.escaped).filter(func(s): return not ours.has(s) and not navy.has(s))
