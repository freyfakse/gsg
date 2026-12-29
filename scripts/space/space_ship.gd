class_name SpaceShip
extends RefCounted
## One ship in a battle in space. It fills one cell and faces one of eight
## ways, which decides what its weapons bear on and how hard it is hit.

## The way each facing points, clockwise from the right of the map.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
]

var id: int = 0
## Key into SpaceData.ships.
var type_id: String = ""
var name: String = ""
var side: String = ""
var team: String = ""
var cell := Vector2i.ZERO
## Index into DIRECTIONS.
var facing: int = 0
var hull: int = 1
var shield: int = 0
var fittings: Array[String] = []
## Its mounts, each a weapon from the data with "arc" resolved to one side.
var weapons: Array[Dictionary] = []
## For each mount, rounds until it can fire. 1 means it is spent this turn.
var reloading: Array[int] = []
var has_moved := false
var has_fired := false
## Rounds until it can jump again.
var jump_rest: int = 0
## Movement it loses in its next turn, held by a tether.
var slowed: int = 0
## Armour eaten away by acid.
var corroded: int = 0
## Ships that have hit it in the turn under way, by id.
var hit_by: Array[int] = []
## How strongly it is defended, not counting its own boarding troops.
var crew: int = 0
## Squads aboard that can board other ships.
var troops: int = 0
## Squads of real warriors aboard, in the campaign. Its troops are then as many
## of them as can cross at once.
var roster: Array[ShipSquad] = []
## Whether its troops come from the roster, however empty that is.
var mustered := false
var has_boarded := false
## Rounds until it launches another ship, if it does.
var spawn_rest: int = 0
## The colours it flies since it was taken, "" if it never was.
var captor: String = ""
## Flown by an ally: on the player's side, but not theirs to command.
var ally := false
var kills: int = 0

var _type: Dictionary = {}


static func create(data: SpaceData, type: String, ship_name := "", fitted: Array[String] = []) -> SpaceShip:
	var s := SpaceShip.new()
	s._type = data.batteries[type] if data.batteries.has(type) else data.ships[type]
	s.type_id = type
	s.name = ship_name if ship_name != "" else s.type_name()
	s.side = s._type["side"]
	s.team = SpaceData.team_of_side(s.side)
	s.hull = s.max_hull()
	s.shield = s.max_shield()
	s.crew = int(s._type["crew"])
	s.spawn_rest = s.spawn_cooldown()
	s.fittings = fitted.duplicate()
	s.troops = s.max_troops()
	for w in s._type["weapons"]:
		if w["arc"] == "sides":
			for arc in ["port", "starboard"]:
				var battery: Dictionary = w.duplicate()
				battery["arc"] = arc
				battery["name"] = "%s %s" % [arc.capitalize(), String(w["name"]).to_lower()]
				s.weapons.append(battery)
		else:
			s.weapons.append(w)
	for f in data.fittings:
		var n := fitted.count(f)
		if n > 0:
			s.weapons.append(_fitted(data, f, n))
	s.reloading.resize(s.weapons.size())
	s.reloading.fill(0)
	return s


## The side whose colours it flies. An Order's ship on the enemy's team has
## broken its oath.
func flag() -> String:
	if captor != "":
		return captor
	return "oathbreakers" if side == "order" and team == Battle.TEAM_ENEMY else side


func type_name() -> String:
	return _type["name"]


func race() -> String:
	return _type.get("race", "Human")


## Whether humans could fly it. Boarders destroy a ship they can't.
func can_be_taken() -> bool:
	return race() == "Human"


func length() -> float:
	return _type["length"]


func max_hull() -> int:
	return int(_type["hull"])


func max_shield() -> int:
	return int(_type["shield"])


func recharge() -> int:
	return int(_type["recharge"])


func regrow() -> int:
	return int(_type.get("regrow", 0))


## The kind of decks boarders find (see ShipDecks).
func interior() -> String:
	return _type["interior"]


func armour() -> int:
	return maxi(0, int(_type["armour"]) - corroded)


func evasion() -> int:
	return int(_type["evasion"])


func base_move() -> int:
	return int(_type["move"])


## Movement it takes to turn by 45 degrees.
func turn_cost() -> int:
	return int(_type["turn"])


func jump_range() -> int:
	return int(_type.get("jump", 0))


func jump_cooldown() -> int:
	return int(_type.get("jump_rest", 0))


## How far the field reaches in which its enemies can't jump, 0 for none.
func anchor_range() -> int:
	return int(_type.get("anchor", 0))


## Percent more damage for each ship of the same kind of line near it.
func line_bonus() -> int:
	return int(_type.get("line", 0))


## Percent it takes off torpedoes, craft and boarders sent at ships near it.
func screen() -> int:
	return int(_type.get("screen", 0))


## Percent more damage to a target that others have hit this turn.
func pack_bonus() -> int:
	return int(_type.get("pack", 0))


## Whether it is at home among asteroids.
func lurks() -> bool:
	return _type.get("lurks", false)


## The type of ship it launches, "" for none.
func spawns() -> String:
	return _type.get("spawns", "")


func spawn_cooldown() -> int:
	return int(_type.get("spawn_rest", 0))


## Drop pod bays bring the squads to fill them.
func max_troops() -> int:
	var usual := int(_type.get("troops", 0))
	return maxi(usual, pods()) if usual > 0 else 0


## Musters real squads instead of its usual troops.
func muster(squads: Array[ShipSquad]) -> void:
	mustered = true
	roster = squads
	ready_boarders()


## Fills the places of boarders who are gone from the rest of the roster.
func ready_boarders() -> void:
	if mustered:
		troops = mini(max_troops(), roster.size())


## Squads it can land by drop pod in each boarding.
func pods() -> int:
	return Ship.PODS_PER_BAY * fittings.count(Ship.DROP_PODS)


## The mount its Stormcraft fly from, or -1.
func craft_mount() -> int:
	for i in weapons.size():
		if weapons[i]["effect"] == "craft":
			return i
	return -1


## Loses a Stormcraft, and its bay with it.
func lose_stormcraft(data: SpaceData) -> void:
	var mount := craft_mount()
	if mount < 0:
		return
	fittings.erase(Ship.STORMCRAFT_BAY)
	var n := fittings.count(Ship.STORMCRAFT_BAY)
	if n == 0:
		weapons.remove_at(mount)
		reloading.remove_at(mount)
	else:
		weapons[mount] = _fitted(data, Ship.STORMCRAFT_BAY, n)


## The weapon that so many of a fitting make.
static func _fitted(data: SpaceData, fitting: String, n: int) -> Dictionary:
	var w: Dictionary = data.fittings[fitting].duplicate()
	w["power"] *= n
	if n > 1:
		w["name"] += " ×%d" % n
	return w


## Whether boarders have anyone to fight.
func can_be_boarded() -> bool:
	return int(_type["crew"]) > 0


func is_alive() -> bool:
	return hull > 0


func ready_to_fire(mount: int) -> bool:
	return reloading[mount] == 0


## Whether a weapon would bear on a cell from here, facing this way.
static func bears(arc: String, from: Vector2i, toward: int, target: Vector2i) -> bool:
	if arc == "all":
		return true
	var a := bearing(from, toward, target)
	match arc:
		"bow":
			return absf(a) <= 45.1
		"starboard":
			return a >= 44.9 and a <= 135.1
		"port":
			return a <= -44.9 and a >= -135.1
	return false


## Degrees from the way a ship faces to a target: positive to starboard.
static func bearing(from: Vector2i, toward: int, target: Vector2i) -> float:
	return rad_to_deg(angle_difference(toward * PI / 4.0, Vector2(target - from).angle()))


func to_dict() -> Dictionary:
	return {
		"type": type_id, "name": name, "x": cell.x, "y": cell.y, "facing": facing, "fittings": fittings, "team": team,
	}
