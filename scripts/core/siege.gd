class_name Siege
extends RefCounted
## The link between the campaign and a battle: musters the cohorts at a
## besieged world into squads, lets the player deploy them, and remembers which
## warriors stand in which squad so losses can be carried back.
##
## The Levy garrison is on the field too, but holds its own positions: only
## squads listed in `squads` can be placed, moved or pulled back.

## Columns squads look for a place in when deployed automatically, best first.
const PREFERRED_COLUMNS := {
	"line": [3, 2, 1, 0], "assault": [3, 2, 1, 0], "scout": [2, 3, 1, 0],
	"captain": [2, 1, 3, 0], "heavy": [0, 1, 2, 3], "stormcraft": [0, 1, 2],
}

var world: World
var battle: Battle
## Every Order squad, deployed or in reserve.
var squads: Array[BattleUnit] = []
## Unit id -> Array[Warrior] standing in that squad.
var members: Dictionary = {}
## Unit id -> the cohort the squad belongs to.
var cohort_of: Dictionary = {}
## Ships overhead whose drop pods can land squads from the cohorts aboard them.
var pod_ships: Array[Ship] = []
## Stormcraft from the ships overhead -> the ship each belongs to.
var craft: Dictionary = {}
## Figures the Levy garrison would have at full strength.
var levy_full: int = 0
## Enemy health when the battle was set up.
var enemy_hp: int = 0


static func create(siege_world: World, cohorts: Array[Cohort], designs: Array[SquadDesign], battle_seed: int,
		ships: Array[Ship] = []) -> Siege:
	var s := Siege.new()
	s.world = siege_world
	s.battle = BattlePresets.build_siege(siege_world.threat_kind, siege_world.threat,
		siege_world.levy_garrison(), siege_world.culture, battle_seed)
	for u in s.battle.units.duplicate():
		if u.side == "levy":
			s.levy_full += u.max_models()
			u.max_hp = roundi(u.max_hp * siege_world.levy_strength)
			u.hp = u.max_hp
			if u.hp <= 0:
				s.battle.units.erase(u)
		elif u.side == "enemy":
			s.enemy_hp += u.hp
	for c in cohorts:
		s._muster(c, designs)
		for ship in ships:
			if ship.id != c.ship_id:
				continue
			if ship.drop_pods() > 0 and not s.pod_ships.has(ship):
				s.pod_ships.append(ship)
			if not s.craft.values().has(ship):
				for i in ship.stormcraft():
					var u := s.battle.make_unit("stormcraft")
					u.name = "Stormcraft (%s)" % ship.name
					s.craft[u] = ship
	return s


# --- Mustering ---------------------------------------------------------------

## Musters a cohort's fit warriors by its planned makeup (see CohortPlan).
func _muster(c: Cohort, designs: Array[SquadDesign]) -> void:
	for squad in CohortPlan.muster(c, designs):
		var u := raise(battle, squad["type"], squad["name"], squad["weapon"], squad["specialist"], squad["warriors"])
		squads.append(u)
		members[u.id] = squad["warriors"]
		cohort_of[u.id] = c


## The unit that a squad of real warriors makes in a battle, not on the field yet.
static func raise(on: Battle, type: String, squad_name: String, weapon: String, specialist: String, warriors: Array) -> BattleUnit:
	var u := on.make_unit(type)
	u.fit_out(on.data, weapon, specialist)
	u.name = "%s (%s)" % [squad_name, warriors[0].name.split(" ")[-1]]
	# Healing must not raise more figures than there are warriors.
	u.max_hp = warriors.size() * u.hp_per_model()
	u.hp = u.max_hp
	u.veterans = float(warriors.filter(func(w): return w.is_veteran()).size()) / warriors.size()
	return u


# --- Deployment --------------------------------------------------------------

func is_deployed(u: BattleUnit) -> bool:
	return battle.units.has(u) or battle.aboard().has(u)


## Only the Order's own squads answer to the player before the battle.
func can_command(u: BattleUnit) -> bool:
	return not battle.started and (squads.has(u) or craft.has(u))


func deployed() -> Array[BattleUnit]:
	return squads.filter(is_deployed)


## Free cells of the landing zone where this squad may stand.
func deploy_cells(u: BattleUnit) -> Dictionary:
	var out := {}
	if not can_command(u):
		return out
	var zone := BattlePresets.SIEGE_DEPLOY_ZONE
	for y in range(zone.position.y, zone.end.y):
		for x in range(zone.position.x, zone.end.x):
			var fits_in := u.cells_at(Vector2i(x, y)).all(func(c): return zone.has_point(c))
			if fits_in and battle.is_free_for(u, Vector2i(x, y)):
				out[Vector2i(x, y)] = 0
	return out


func deploy(u: BattleUnit, c: Vector2i) -> bool:
	if not deploy_cells(u).has(c) and not pod_cells(u).has(c):
		return false
	_place(u, c)
	battle.changed.emit()
	return true


## The ship whose drop pods this squad can use, or null.
func pod_ship(u: BattleUnit) -> Ship:
	for ship in pod_ships:
		if cohort_of.has(u.id) and cohort_of[u.id].ship_id == ship.id:
			return ship
	return null


## Whether a squad is set to land by pod: deployed outside the landing zone.
func in_pod(u: BattleUnit) -> bool:
	return is_deployed(u) and not BattlePresets.SIEGE_DEPLOY_ZONE.has_point(u.cell)


func pods_used(ship: Ship) -> int:
	return squads.filter(func(u): return in_pod(u) and pod_ship(u) == ship).size()


## Free cells outside the landing zone where a drop pod can put this squad.
func pod_cells(u: BattleUnit) -> Dictionary:
	var out := {}
	var ship := pod_ship(u)
	if not can_command(u) or ship == null:
		return out
	if not in_pod(u) and pods_used(ship) >= ship.drop_pods():
		return out
	for y in battle.height:
		for x in battle.width:
			var c := Vector2i(x, y)
			if not BattlePresets.SIEGE_DEPLOY_ZONE.has_point(c) and battle.is_free_for(u, c):
				out[c] = 0
	return out


func _place(u: BattleUnit, c: Vector2i) -> void:
	u.cell = c
	if not is_deployed(u):
		battle.units.append(u)


func hold_back(u: BattleUnit) -> bool:
	if not can_command(u) or not is_deployed(u):
		return false
	battle.remove_unit(u)
	return true


func hold_back_all() -> void:
	if battle.started:
		return
	for u in deployed() + craft.keys():
		battle.units.erase(u)
	battle.changed.emit()


## Places every squad in reserve, as far as there is room: heavies at the back,
## line and assault squads in front, spreading out from the middle.
func deploy_all() -> void:
	var zone := BattlePresets.SIEGE_DEPLOY_ZONE
	var rows := range(zone.position.y, zone.end.y)
	var middle := zone.position.y + zone.size.y / 2.0 - 0.5
	rows.sort_custom(func(a, b): return absf(a - middle) < absf(b - middle))
	# The Stormcraft first: they need the most room.
	for u in craft.keys() + squads:
		if is_deployed(u):
			continue
		var free := deploy_cells(u)
		if free.is_empty():
			break
		_place(u, _preferred_cell(u, free, rows))
	battle.changed.emit()


func _preferred_cell(u: BattleUnit, free: Dictionary, rows: Array) -> Vector2i:
	for x in PREFERRED_COLUMNS[u.type_id]:
		for y in rows:
			if free.has(Vector2i(x, y)):
				return Vector2i(x, y)
	return free.keys()[0]


# --- Aftermath ---------------------------------------------------------------

func levy_share_left() -> float:
	if levy_full == 0:
		return world.levy_strength
	var n := 0
	for u in battle.units + battle.fled:
		if u.side == "levy":
			n += u.models()
	return float(n) / levy_full


func enemy_share_left() -> float:
	var hp := 0
	for u in battle.units + battle.fled:
		if u.side == "enemy":
			hp += u.hp
	return float(hp) / maxi(1, enemy_hp)
