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
## Figures the Levy garrison would have at full strength.
var levy_full: int = 0
## Enemy health when the battle was set up.
var enemy_hp: int = 0


static func create(siege_world: World, cohorts: Array[Cohort], designs: Array[SquadDesign], battle_seed: int) -> Siege:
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
	return s


# --- Mustering ---------------------------------------------------------------

## Musters a cohort's fit warriors by its planned makeup (see CohortPlan).
func _muster(c: Cohort, designs: Array[SquadDesign]) -> void:
	for squad in CohortPlan.muster(c, designs):
		var warriors: Array = squad["warriors"]
		var u := battle.make_unit(squad["type"])
		u.fit_out(battle.data, squad["weapon"], squad["specialist"])
		u.name = "%s (%s)" % [squad["name"], warriors[0].name.split(" ")[-1]]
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
	if not deploy_cells(u).has(c):
		return false
	_place(u, c)
	battle.changed.emit()
	return true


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
