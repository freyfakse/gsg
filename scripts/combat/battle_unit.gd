class_name BattleUnit
extends RefCounted
## One figure on the battle grid: a warrior, a Levy trooper or tank, or an enemy.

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
var kills: int = 0

var _type: Dictionary = {}


static func create(data: CombatData, type: String, unit_name: String = "") -> BattleUnit:
	var u := BattleUnit.new()
	u.type_id = type
	u._type = data.units[type]
	u.side = u._type["side"]
	u.max_hp = int(u._type["hp"])
	u.hp = u.max_hp
	u.name = unit_name if unit_name != "" else String(u._type["name"])
	return u


func type_name() -> String:
	return _type["name"]


func letter() -> String:
	return _type["letter"]


func armour() -> int:
	return int(_type["armour"])


func move() -> int:
	return int(_type["move"])


func ranged() -> Dictionary:
	return _type["ranged"]


func melee() -> Dictionary:
	return _type["melee"]


func has_ranged() -> bool:
	return int(ranged()["range"]) > 0 and int(ranged()["damage"]) > 0


func has_melee() -> bool:
	return int(melee()["damage"]) > 0


func has_trait(t: String) -> bool:
	return t in _type["traits"]


func is_alive() -> bool:
	return hp > 0


func is_done() -> bool:
	return has_acted or (has_moved and not can_still_act())


## A unit that has moved may still attack or heal; this only says whether its
## type can do anything at all.
func can_still_act() -> bool:
	return has_ranged() or has_melee() or has_trait("heal")


func to_dict() -> Dictionary:
	return {
		"id": id, "type": type_id, "name": name, "x": cell.x, "y": cell.y,
		"hp": hp, "moved": has_moved, "acted": has_acted, "kills": kills,
	}


static func from_dict(data: CombatData, d: Dictionary) -> BattleUnit:
	var u := create(data, d["type"], d["name"])
	u.id = int(d["id"])
	u.cell = Vector2i(int(d["x"]), int(d["y"]))
	u.hp = int(d["hp"])
	u.has_moved = d.get("moved", false)
	u.has_acted = d.get("acted", false)
	u.kills = int(d.get("kills", 0))
	return u
