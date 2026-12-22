class_name Siege
extends RefCounted
## The link between the campaign and a battle: musters the cohorts at a
## besieged world into squads, lets the player deploy them, and remembers which
## warriors stand in which squad so losses can be carried back.
##
## The Levy garrison is on the field too, but holds its own positions: only
## squads listed in `squads` can be placed, moved or pulled back.

const SQUAD_SIZE := 8
const RETINUE_SIZE := 4
## A role with fewer warriors left over than this joins the line instead of
## fielding its own understrength squad.
const MIN_SPECIAL_SQUAD := 4
const ROLE_SQUADS := {
	Warrior.Role.ASSAULT: "assault",
	Warrior.Role.HEAVY: "heavy",
	Warrior.Role.SCOUT: "scout",
}
## Columns squads look for a place in when deployed automatically, best first.
const PREFERRED_COLUMNS := {
	"line": [3, 2, 1, 0], "assault": [3, 2, 1, 0], "scout": [2, 3, 1, 0],
	"captain": [2, 1, 3, 0], "strainkeeper": [1, 2, 0, 3], "heavy": [0, 1, 2, 3],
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
## Figures the Levy garrison would have at full strength.
var levy_full: int = 0
## Enemy health when the battle was set up.
var enemy_hp: int = 0


static func create(siege_world: World, cohorts: Array[Cohort], battle_seed: int, ships: Array[Ship] = []) -> Siege:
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
		s._muster(c)
		for ship in ships:
			if ship.id == c.ship_id and ship.drop_pods() > 0 and not s.pod_ships.has(ship):
				s.pod_ships.append(ship)
	return s


# --- Mustering ---------------------------------------------------------------

## Splits a cohort's fit warriors into a Captain with a retinue, Strainkeepers
## and squads of eight. Everyone fit gets a place.
func _muster(c: Cohort) -> void:
	var by_role := {}
	for role in Warrior.Role.values():
		by_role[role] = []
	var fit := c.warriors.filter(func(w): return w.is_fit())
	fit.sort_custom(func(a, b): return a.months_service > b.months_service)
	for w in fit:
		by_role[w.role].append(w)

	# The most senior warrior leads, with the cohort's specialists beside them.
	var keepers: Array = by_role[Warrior.Role.STRAINKEEPER]
	var others := fit.filter(func(w): return w.role != Warrior.Role.STRAINKEEPER)
	if others.size() > RETINUE_SIZE:
		var retinue: Array = [others[0]]
		for role in [Warrior.Role.WARDEN, Warrior.Role.SIGNAL_ADEPT, Warrior.Role.ARTIFICER]:
			for w in by_role[role]:
				if retinue.size() < RETINUE_SIZE and not retinue.has(w):
					retinue.append(w)
		for w in others:
			if retinue.size() < RETINUE_SIZE and not retinue.has(w):
				retinue.append(w)
		_add_squad("captain", retinue, c)
		for role in by_role:
			by_role[role] = by_role[role].filter(func(w): return not retinue.has(w))

	var line: Array = by_role[Warrior.Role.LINE]
	for role in [Warrior.Role.WARDEN, Warrior.Role.SIGNAL_ADEPT, Warrior.Role.ARTIFICER]:
		line.append_array(by_role[role])
	for role in ROLE_SQUADS:
		var pool: Array = by_role[role]
		while pool.size() >= MIN_SPECIAL_SQUAD:
			_add_squad(ROLE_SQUADS[role], _take(pool, SQUAD_SIZE), c)
		line.append_array(pool)
	# A cohort has only a keeper or two, so line warriors fill out their squad.
	while not keepers.is_empty():
		var squad := _take(keepers, SQUAD_SIZE)
		squad.append_array(_take(line, SQUAD_SIZE - squad.size()))
		_add_squad("strainkeeper", squad, c)
	while not line.is_empty():
		_add_squad("line", _take(line, SQUAD_SIZE), c)


static func _take(pool: Array, count: int) -> Array:
	var out := pool.slice(0, count)
	for w in out:
		pool.erase(w)
	return out


func _add_squad(type: String, warriors: Array, c: Cohort) -> void:
	var u := battle.make_unit(type)
	u.name = "%s (%s)" % [u.type_name(), warriors[0].name.split(" ")[-1]]
	# Healing must not raise more figures than there are warriors.
	u.max_hp = warriors.size() * u.hp_per_model()
	u.hp = u.max_hp
	squads.append(u)
	members[u.id] = warriors
	cohort_of[u.id] = c


# --- Deployment --------------------------------------------------------------

func is_deployed(u: BattleUnit) -> bool:
	return battle.units.has(u)


## Only the Order's own squads answer to the player before the battle.
func can_command(u: BattleUnit) -> bool:
	return not battle.started and squads.has(u)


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
			if battle.is_free_for(u, Vector2i(x, y)):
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
	for u in deployed():
		battle.units.erase(u)
	battle.changed.emit()


## Places every squad in reserve, as far as there is room: heavies at the back,
## line and assault squads in front, spreading out from the middle.
func deploy_all() -> void:
	var zone := BattlePresets.SIEGE_DEPLOY_ZONE
	var rows := range(zone.position.y, zone.end.y)
	var middle := zone.position.y + zone.size.y / 2.0 - 0.5
	rows.sort_custom(func(a, b): return absf(a - middle) < absf(b - middle))
	for u in squads:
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
	for u in battle.units:
		if u.side == "levy":
			n += u.models()
	return float(n) / levy_full


func enemy_share_left() -> float:
	var hp := 0
	for u in battle.units:
		if u.side == "enemy":
			hp += u.hp
	return float(hp) / maxi(1, enemy_hp)
