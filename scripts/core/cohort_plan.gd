class_name CohortPlan
extends RefCounted
## Turns a cohort's planned makeup into squads of real warriors.
##
## The plan is a wish: it is filled as far as the cohort's fit, trained
## warriors go, in the order of the design list. Everyone left over forms
## squads by their own role, so a cohort without a plan simply fields what its
## warriors are trained for.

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
const RETINUE_ROLES := [Warrior.Role.WARDEN, Warrior.Role.SIGNAL_ADEPT, Warrior.Role.ARTIFICER]
## Roles warriors can be retrained from. Specialists stay what they are.
const LINE_ROLES := [Warrior.Role.LINE, Warrior.Role.ASSAULT, Warrior.Role.HEAVY, Warrior.Role.SCOUT]


## Squads a cohort can plan, beside its Captain's retinue.
static func max_squads(c: Cohort) -> int:
	return floori((c.capacity - RETINUE_SIZE) / float(SQUAD_SIZE))


## The planned squads one by one, in the order they are filled.
static func planned(c: Cohort, designs: Array[SquadDesign]) -> Array[SquadDesign]:
	var out: Array[SquadDesign] = []
	for d in designs:
		for i in int(c.makeup.get(d.id, 0)):
			out.append(d)
	return out


## Role -> warriors the plan calls for, given how many there are to share out.
static func targets(c: Cohort, designs: Array[SquadDesign], warriors: int) -> Dictionary:
	var out := {}
	for role in Warrior.Role.values():
		out[role] = 0
	var budget := warriors - RETINUE_SIZE
	for d in planned(c, designs):
		var size := mini(SQUAD_SIZE, budget)
		if size <= 0:
			break
		budget -= size
		if d.specialist != "":
			out[d.specialist_role()] += 1
			size -= 1
		if d.type == "strainkeeper":
			out[Warrior.Role.STRAINKEEPER] += 1
			out[Warrior.Role.LINE] += size - 1
		else:
			out[SquadDesign.TYPE_ROLES[d.type]] += size
	return out


## Role -> warriors still missing for the plan, leaving out filled roles.
static func shortfall(c: Cohort, designs: Array[SquadDesign]) -> Dictionary:
	var out := {}
	var wanted := targets(c, designs, c.strength())
	for role in wanted:
		var have := 0
		for w in c.warriors:
			if w.role == role:
				have += 1
		if wanted[role] > have:
			out[role] = wanted[role] - have
	return out


## Retrains up to `count` warriors from roles the plan has too many of into
## roles it lacks. Strainkeepers can't be made this way. Returns how many.
static func retrain(c: Cohort, designs: Array[SquadDesign], count: int) -> int:
	var wanted := targets(c, designs, c.strength())
	var done := 0
	var missing := shortfall(c, designs)
	missing.erase(Warrior.Role.STRAINKEEPER)
	for role in missing:
		for i in missing[role]:
			if done >= count:
				return done
			var w := _spare_warrior(c, wanted)
			if w == null:
				return done
			w.role = role
			done += 1
	return done


## The most junior fit warrior of the role with the most to spare.
static func _spare_warrior(c: Cohort, wanted: Dictionary) -> Warrior:
	var best_role := -1
	var best_spare := 0
	for role in LINE_ROLES:
		var spare: int = -wanted[role]
		for w in c.warriors:
			if w.role == role:
				spare += 1
		if spare > best_spare and c.count_role(role) > 0:
			best_spare = spare
			best_role = role
	var best: Warrior = null
	for w in c.warriors:
		if w.role == best_role and w.is_fit() and (best == null or w.months_service < best.months_service):
			best = w
	return best


# --- Equipment ---------------------------------------------------------------

## Weapon id -> sets the plan needs beyond those the cohort already owns.
static func missing_weapons(c: Cohort, designs: Array[SquadDesign]) -> Dictionary:
	var out := {}
	for d in planned(c, designs):
		if d.weapon != "":
			out[d.weapon] = int(out.get(d.weapon, 0)) + 1
	for id in out.keys():
		out[id] -= int(c.equipment.get(id, 0))
		if out[id] <= 0:
			out.erase(id)
	return out


# --- Mustering ---------------------------------------------------------------

## Sorts a cohort's fit warriors into squads, Captain first. Each is
## {"type", "name", "warriors", "weapon", "specialist"}; the first warrior
## leads, and an attached specialist stands last. Everyone fit gets a place.
static func muster(c: Cohort, designs: Array[SquadDesign]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pools := {}
	for role in Warrior.Role.values():
		pools[role] = []
	var fit := c.warriors.filter(func(w): return w.is_fit())
	fit.sort_custom(func(a, b): return a.months_service > b.months_service)
	for w in fit:
		pools[w.role].append(w)

	var wanted := targets(c, designs, fit.size())
	if fit.size() - pools[Warrior.Role.STRAINKEEPER].size() > RETINUE_SIZE:
		out.append(_squad("captain", "", _take_retinue(fit, pools, wanted)))
	out.append_array(_fill_plan(c, designs, pools))
	_fill_rest(pools, out)
	return out


static func _squad(type: String, squad_name: String, warriors: Array) -> Dictionary:
	if squad_name == "":
		squad_name = CombatData.load_default().units[type]["name"]
	return {"type": type, "name": squad_name, "warriors": warriors, "weapon": "", "specialist": ""}


static func _take(pool: Array, count: int) -> Array:
	var out := pool.slice(0, maxi(0, count))
	for w in out:
		pool.erase(w)
	return out


## The most senior warrior leads, with the cohort's specialists beside them.
## Warriors the plan needs elsewhere are only taken when nobody else is left.
static func _take_retinue(fit: Array, pools: Dictionary, wanted: Dictionary) -> Array:
	var retinue: Array = []
	var add := func(candidates: Array, limit: int, spare_only: bool) -> void:
		for w in candidates:
			if retinue.size() >= limit:
				return
			if w.role == Warrior.Role.STRAINKEEPER or retinue.has(w):
				continue
			if spare_only and pools[w.role].size() <= wanted[w.role]:
				continue
			retinue.append(w)
			pools[w.role].erase(w)
	add.call(fit, 1, true)
	add.call(fit, 1, false)
	for role in RETINUE_ROLES:
		add.call(pools[role].duplicate(), RETINUE_SIZE, true)
	add.call(fit, RETINUE_SIZE, true)
	add.call(fit, RETINUE_SIZE, false)
	return retinue


static func _fill_plan(c: Cohort, designs: Array[SquadDesign], pools: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var line: Array = pools[Warrior.Role.LINE]
	var attached := {}  # index in `out` -> specialist Warrior
	for d in planned(c, designs):
		var squad := _squad(d.type, d.name, [])
		var expert: Array = _take(pools[d.specialist_role()], 1) if d.specialist != "" else []
		var room := SQUAD_SIZE - expert.size()
		if d.type == "strainkeeper":
			squad["warriors"] = _take(pools[Warrior.Role.STRAINKEEPER], 1)
			if squad["warriors"].is_empty():
				if not expert.is_empty():
					pools[d.specialist_role()].append_array(expert)
				continue
			squad["warriors"].append_array(_take(line, room - 1))
		else:
			var pool: Array = pools[SquadDesign.TYPE_ROLES[d.type]]
			if d.type != "line" and mini(pool.size(), room) + expert.size() < MIN_SPECIAL_SQUAD:
				if not expert.is_empty():
					pools[d.specialist_role()].append_array(expert)
				continue
			squad["warriors"] = _take(pool, room)
		if not expert.is_empty():
			attached[out.size()] = expert[0]
			squad["specialist"] = d.specialist
		squad["weapon"] = d.weapon
		out.append(squad)

	# Anyone can stand in the line: other roles' leftovers fill its gaps.
	for i in out.size():
		if out[i]["type"] == "line":
			for role in LINE_ROLES + RETINUE_ROLES:
				_top_up(out[i], pools[role], attached.has(i))
	# A last handful joins whichever planned squad is short, rather than
	# taking the field on its own.
	var left := 0
	for role in pools:
		left += pools[role].size()
	if left < MIN_SPECIAL_SQUAD:
		for i in out.size():
			for role in pools:
				_top_up(out[i], pools[role], attached.has(i))
	for i in attached:
		out[i]["warriors"].append(attached[i])

	var owned := c.equipment.duplicate()
	for squad in out:
		if squad["weapon"] == "":
			continue
		if int(owned.get(squad["weapon"], 0)) > 0:
			owned[squad["weapon"]] -= 1
		else:
			squad["weapon"] = ""  # not issued yet: standard arms
	return out.filter(func(s): return not s["warriors"].is_empty())


static func _top_up(squad: Dictionary, pool: Array, has_expert: bool) -> void:
	var room: int = SQUAD_SIZE - squad["warriors"].size() - (1 if has_expert else 0)
	squad["warriors"].append_array(_take(pool, room))


## Squads for everyone the plan has no use for, by their own role.
static func _fill_rest(pools: Dictionary, out: Array[Dictionary]) -> void:
	var line: Array = pools[Warrior.Role.LINE]
	for role in RETINUE_ROLES:
		line.append_array(pools[role])
	for role in ROLE_SQUADS:
		var pool: Array = pools[role]
		while pool.size() >= MIN_SPECIAL_SQUAD:
			out.append(_squad(ROLE_SQUADS[role], "", _take(pool, SQUAD_SIZE)))
		line.append_array(pool)
	# A cohort has only a keeper or two, so line warriors fill out their squad.
	var keepers: Array = pools[Warrior.Role.STRAINKEEPER]
	while not keepers.is_empty():
		var squad := _take(keepers, SQUAD_SIZE)
		squad.append_array(_take(line, SQUAD_SIZE - squad.size()))
		out.append(_squad("strainkeeper", "", squad))
	while not line.is_empty():
		out.append(_squad("line", "", _take(line, SQUAD_SIZE)))
