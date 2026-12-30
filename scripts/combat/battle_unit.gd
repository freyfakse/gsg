class_name BattleUnit
extends RefCounted
## One squad on the battle grid (or a single vehicle, a squad of one).
##
## A squad has a number of figures ("models") sharing a pool of health. As it
## takes damage it loses figures, and its weapons hit as hard as the share of
## figures it has left. Large units cover size × size cells; `cell` is their
## top-left corner.

var id: int = 0
## Key into CombatData.units.
var type_id: String = ""
var name: String = ""
var side: String = ""
var cell := Vector2i.ZERO
var hp: int = 1
var max_hp: int = 1
var has_moved := false
var has_acted := false
## Movement used up this turn, which matters to units that can move in parts.
var move_spent: int = 0
## Enemy figures this squad has killed.
var kills: int = 0
## Its nerve has broken and it is running for the edge of the field, for good.
var fleeing := false
## The squad aboard, if this is a carrier. It is not in Battle.units meanwhile.
var passenger: BattleUnit = null
## Special weapons and attached specialist, "" for none. See fit_out().
var weapon_id: String = ""
var specialist_id: String = ""
## Share of the squad who are veterans, 0 to 1. They hit harder.
var veterans: float = 0.0

var _type: Dictionary = {}
# What the AI asks for all the time, kept out of the dictionary. See _note().
var _size: int = 1
var _flyer := false
var _trailing := false
var _has_ranged := false
var _has_melee := false
var _indirect := false
var _reach := Vector2.ZERO


static func create(data: CombatData, type: String, unit_name: String = "") -> BattleUnit:
	var u := BattleUnit.new()
	u.type_id = type
	u._type = data.units[type]
	u.side = u._type["side"]
	u._note()
	u.max_hp = u.max_models() * u.hp_per_model()
	u.hp = u.max_hp
	u.name = unit_name if unit_name != "" else String(u._type["name"])
	return u


## Arms the squad with special weapons and attaches a specialist, on top of
## its type's standard numbers. Call once, on a new unit.
func fit_out(data: CombatData, weapon: String, specialist: String) -> void:
	var gear: Dictionary = data.weapons_for(type_id).get(weapon, {})
	var expert: Dictionary = data.specialists.get(specialist, {})
	if gear.is_empty() and expert.is_empty():
		return
	weapon_id = weapon if not gear.is_empty() else ""
	specialist_id = specialist if not expert.is_empty() else ""
	_type = _type.duplicate(true)
	for mode in ["ranged", "melee"]:
		if gear.has(mode):
			_type[mode] = gear[mode].duplicate(true)
	for mod in [gear, expert]:
		_type["move"] += mod.get("move_change", 0)
		_type["armour"] += mod.get("armour_change", 0)
	if int(ranged().get("range", 0)) > 0 and int(ranged().get("power", 0)) > 0:
		_type["ranged"]["range"] += expert.get("range_change", 0)
	_type["melee"]["power"] = roundi(_type["melee"]["power"] * (1.0 + expert.get("melee_percent", 0) / 100.0))
	for t in expert.get("traits", []):
		if not has_trait(t):
			_type["traits"].append(t)
			if expert.has("heal"):
				_type["heal"] = expert["heal"]
	_note()


func _note() -> void:
	_size = int(_type.get("size", 1))
	_flyer = has_trait("flyer")
	_trailing = has_trait("trailing")
	_has_ranged = int(ranged().get("range", 0)) > 0 and int(ranged().get("power", 0)) > 0
	_has_melee = int(melee().get("power", 0)) > 0
	_indirect = _has_ranged and bool(ranged().get("indirect", false))
	_reach = Vector2(min_range(), ranged().get("range", 0))


func traits() -> Array:
	return _type["traits"]


## Health the squad restores when it heals.
func heal_amount(data: CombatData) -> int:
	return int(_type.get("heal", data.rule("heal_amount")))


func type_name() -> String:
	return _type["name"]


func letter() -> String:
	return _type["letter"]


func armour() -> int:
	return int(_type["armour"])


func move() -> int:
	return int(_type["move"])


## Movement left this turn. Hit-and-run units may split theirs around an
## attack; anyone else moves once.
func move_left() -> int:
	return move() - (move_spent if has_trait("hit_and_run") else 0)


func ready_for_turn() -> void:
	has_moved = false
	has_acted = false
	move_spent = 0


func size() -> int:
	return _size


func max_models() -> int:
	return int(_type.get("models", 1))


func hp_per_model() -> int:
	return int(_type.get("hp_per_model", 10))


## Figures still standing: a figure counts while any of its health is left.
func models() -> int:
	return models_at(hp)


## Figures standing if the unit had this much health.
func models_at(health: int) -> int:
	return ceili(float(maxi(health, 0)) / hp_per_model())


## Share of the squad still fighting, which scales its damage.
func strength() -> float:
	return float(models()) / max_models()


## Percent more damage the squad does for the veterans in it.
func veteran_bonus(data: CombatData) -> float:
	return veterans * data.rule("veteran_bonus")


## Whether losses have broken the squad's nerve. Mindless and fanatical units
## have no breaking point.
func is_shaken() -> bool:
	return strength() <= float(_type.get("breaks_at", 0.0))


## Whether the unit ever loses its nerve.
func can_break() -> bool:
	return _type.has("breaks_at")


func is_squad() -> bool:
	return max_models() > 1


func ranged() -> Dictionary:
	return _type["ranged"]


func melee() -> Dictionary:
	return _type["melee"]


func has_ranged() -> bool:
	return _has_ranged


func has_melee() -> bool:
	return _has_melee


func is_indirect() -> bool:
	return _indirect


func min_range() -> int:
	return int(ranged().get("min_range", 0))


## Whether a target this many cells away is within the ranged weapon's reach.
func reaches(dist: float) -> bool:
	return dist <= _reach.y + 0.5 and dist >= _reach.x - 0.5


func has_trait(t: String) -> bool:
	return t in _type["traits"]


func is_flyer() -> bool:
	return _flyer


## Whether the two could fight hand to hand: both on the ground, both in the
## air, or one of them a flyer that trails along the ground.
func on_level_with(other: BattleUnit) -> bool:
	return _flyer == other._flyer or _trailing or other._trailing


## Whether the unit has any weapon that could ever harm the other one.
func can_harm(other: BattleUnit) -> bool:
	return (has_ranged() and not (is_indirect() and other.is_flyer())) or (has_melee() and on_level_with(other))


func is_alive() -> bool:
	return hp > 0


## Every cell the unit covers.
func cells() -> Array[Vector2i]:
	return cells_at(cell)


func cells_at(anchor: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in _size:
		for dx in _size:
			out.append(anchor + Vector2i(dx, dy))
	return out


func covers(c: Vector2i) -> bool:
	return c.x >= cell.x and c.y >= cell.y and c.x < cell.x + size() and c.y < cell.y + size()


func is_done() -> bool:
	if has_trait("hit_and_run"):
		return has_acted and move_left() <= 0
	return has_acted or (has_moved and not can_act_after_moving())


func can_act_after_moving() -> bool:
	return (has_ranged() and not is_indirect()) or has_melee() or has_trait("heal")


func to_dict() -> Dictionary:
	return {
		"id": id, "type": type_id, "name": name, "x": cell.x, "y": cell.y,
		"hp": hp, "moved": has_moved, "acted": has_acted, "move_spent": move_spent, "kills": kills,
		"weapon": weapon_id, "specialist": specialist_id, "veterans": veterans,
	}


static func from_dict(data: CombatData, d: Dictionary) -> BattleUnit:
	var u := create(data, d["type"], d["name"])
	u.fit_out(data, d.get("weapon", ""), d.get("specialist", ""))
	u.id = int(d["id"])
	u.cell = Vector2i(int(d["x"]), int(d["y"]))
	u.hp = mini(int(d["hp"]), u.max_hp)
	u.has_moved = d.get("moved", false)
	u.has_acted = d.get("acted", false)
	u.move_spent = int(d.get("move_spent", 0))
	u.kills = int(d.get("kills", 0))
	u.veterans = float(d.get("veterans", 0.0))
	return u
