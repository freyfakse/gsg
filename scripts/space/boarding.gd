class_name Boarding
extends RefCounted
## A boarding fought out on the decks of the enemy ship, by the rules of ground
## battles: the Order's squads break in at the left, and must clear the ship.

const HEIGHT := 9
## Decks between the bulkheads, by the length of the ship.
const DECK := 5
const SQUADS := ["line", "assault"]
## A force this large is led by a Captain, in place of a squad.
const CAPTAIN_FROM := 4

var fleet: SpaceBattle
var ship: SpaceShip
var target: SpaceShip
var battle: Battle


## `force` is what SpaceBattle.launch_boarders() gave.
static func create(space: SpaceBattle, from: SpaceShip, to: SpaceShip, force: Dictionary) -> Boarding:
	var o := Boarding.new()
	o.fleet = space
	o.ship = from
	o.target = to
	var decks := clampi(roundi(to.length() * 1.6) + 1, 2, 5)
	o.battle = Battle.create(decks * DECK + 3, HEIGHT)
	o.battle.rng.seed = space.rng.randi()
	o._lay_decks()
	for i in force["squads"]:
		var u := o._place("captain" if i == 0 and force["squads"] >= CAPTAIN_FROM else SQUADS[i % 2], Rect2i(0, 1, 3, HEIGHT - 2))
		u.hp = maxi(1, roundi(u.max_hp * force["arriving"]))
	for type in o.garrison():
		var u := o._place(type, Rect2i(DECK + 1, 1, o.battle.width - DECK - 1, HEIGHT - 2))
		# Damage to the ship thins its crew.
		u.hp = maxi(1, roundi(u.max_hp * (0.5 + 0.5 * to.hull / to.max_hull())))
	return o


## The unit types that hold the ship.
func garrison() -> Array[String]:
	var types: Array = fleet.data.garrisons[_defenders()]
	var out: Array[String] = []
	for i in maxi(1, roundi((target.crew + target.troops) * _units_per_crew())):
		out.append(types[i % types.size()])
	return out


## Bulkheads with two doorways each, machinery between them, and a hull that
## narrows towards the bow.
func _lay_decks() -> void:
	var b := battle
	for x in b.width:
		for y in b.height:
			var narrow := 1 if x >= b.width - DECK else 0
			if x > 2 and (y == 0 or y == b.height - 1 or (narrow and (y == 1 or y == b.height - 2))):
				b.set_terrain(Vector2i(x, y), "wall")
	for x in range(DECK + 2, b.width - 2, DECK):
		var doors := [b.rng.randi_range(2, 3), b.rng.randi_range(5, 6)]
		for y in range(1, b.height - 1):
			if y not in doors:
				b.set_terrain(Vector2i(x, y), "wall")
	for x in range(3, b.width - 1):
		# Never beside a bulkhead, where it would stand in a doorway.
		if posmod(x - DECK - 2, DECK) in [2, 3]:
			for y in range(1, b.height - 1):
				if b.terrain_at(Vector2i(x, y)) == "open" and b.rng.randf() < 0.28:
					b.set_terrain(Vector2i(x, y), "machinery")


func _place(type: String, area: Rect2i) -> BattleUnit:
	var free: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := Vector2i(x, y)
			if battle.is_passable(c) and battle.unit_at(c) == null:
				free.append(c)
	return battle.add_unit(type, free[battle.rng.randi_range(0, free.size() - 1)])


## Carries the outcome back to the fleets. Boarders who give up are lost.
func settle() -> void:
	var won := battle.winner() == Battle.TEAM_PLAYER
	var team := Battle.TEAM_PLAYER if won else Battle.TEAM_ENEMY
	var left := 0.0
	for u in battle.team_units(team):
		left += u.strength() if won else u.strength() / _units_per_crew()
	fleet.settle_boarding(ship, target, won, left)


## Key into the garrisons of the data.
func _defenders() -> String:
	return target.flag() if fleet.data.garrisons.has(target.flag()) else target.race()


func _units_per_crew() -> float:
	return float(fleet.data.garrison_size[_defenders()])
