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
var kills: int = 0

var _type: Dictionary = {}


static func create(data: SpaceData, type: String, ship_name := "", fitted: Array[String] = []) -> SpaceShip:
	var s := SpaceShip.new()
	s._type = data.ships[type]
	s.type_id = type
	s.name = ship_name if ship_name != "" else s.type_name()
	s.side = s._type["side"]
	s.team = SpaceData.team_of_side(s.side)
	s.hull = s.max_hull()
	s.shield = s.max_shield()
	s.fittings = fitted.duplicate()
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
			var w: Dictionary = data.fittings[f].duplicate()
			w["power"] *= n
			if n > 1:
				w["name"] += " ×%d" % n
			s.weapons.append(w)
	s.reloading.resize(s.weapons.size())
	s.reloading.fill(0)
	return s


## The side whose colours it flies. An Order's ship on the enemy's team has
## broken its oath.
func flag() -> String:
	return "oathbreakers" if side == "order" and team == Battle.TEAM_ENEMY else side


func type_name() -> String:
	return _type["name"]


func race() -> String:
	return _type.get("race", "Human")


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


func armour() -> int:
	return int(_type["armour"])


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
