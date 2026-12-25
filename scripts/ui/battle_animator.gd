class_name BattleAnimator
extends RefCounted
## Plays a battle's moves and attacks one after another for BattleView. The
## rules resolve at once, so until its turn to play comes, each unit is shown
## as it was: where it stood, with the health it had, even if it is now dead.

signal finished

enum Kind { MOVE, SHOT, MELEE, HEAL }

const SECONDS_PER_CELL := 0.12
const SECONDS := {Kind.SHOT: 0.75, Kind.MELEE: 0.6, Kind.HEAL: 0.6}

## Off: everything shows its result at once. Kept from battle to battle.
static var enabled := true

## Steps still to play, the current one first. Every step has "kind", "unit"
## (who acts) and "seconds"; moves have "path" and, for a unit running off the
## field, "leaves"; the others have "target",
## "hp_from" and "hp_to".
var steps: Array[Dictionary] = []
## Seconds into the current step.
var time: float = 0.0
## Wiped-out or fled units whose last moments haven't played yet.
var ghosts: Array[BattleUnit] = []

var _cells: Dictionary = {}  # unit -> Vector2, where it is shown
var _hp: Dictionary = {}  # unit -> health it is shown with
var _facing_left: Dictionary = {}  # unit -> bool, kept between steps
var _battle: Battle


func watch(battle: Battle) -> void:
	if _battle:
		_battle.moved.disconnect(_on_moved)
		_battle.struck.disconnect(_on_struck)
		_battle.left_field.disconnect(_on_left_field)
		_battle.healed.disconnect(_on_healed)
	finish()
	_facing_left.clear()
	_battle = battle
	_battle.moved.connect(_on_moved)
	_battle.struck.connect(_on_struck)
	_battle.left_field.connect(_on_left_field)
	_battle.healed.connect(_on_healed)


func is_playing() -> bool:
	return not steps.is_empty()


func advance(delta: float) -> void:
	if not is_playing():
		return
	time += delta
	while is_playing() and time >= steps[0]["seconds"]:
		var step: Dictionary = steps.pop_front()
		time -= step["seconds"]
		if step["kind"] == Kind.MOVE:
			_cells[step["unit"]] = Vector2(step["path"][-1])
			if step.get("leaves", false):
				ghosts.erase(step["unit"])
		else:
			_hp[step["target"]] = step["hp_to"]
			if step["hp_to"] <= 0:
				ghosts.erase(step["target"])
		if is_playing():
			_begin(steps[0])
	if not is_playing():
		finish()


## Skips to how things really stand.
func finish() -> void:
	var was_playing := is_playing() or not _cells.is_empty() or not _hp.is_empty()
	var skipped := steps
	steps = []
	for step in skipped:
		_begin(step)
		if step["kind"] == Kind.MOVE:
			_cells[step["unit"]] = Vector2(step["path"][-1])
	ghosts.clear()
	_cells.clear()
	_hp.clear()
	time = 0.0
	if was_playing:
		finished.emit()


# --- What to show ------------------------------------------------------------

## The step now playing in which this unit acts or is acted on, or {}.
func step_of(u: BattleUnit) -> Dictionary:
	if is_playing() and (steps[0]["unit"] == u or steps[0].get("target") == u):
		return steps[0]
	return {}


## How far along the current step is, from 0 to 1.
func progress() -> float:
	return clampf(time / steps[0]["seconds"], 0.0, 1.0) if is_playing() else 0.0


## Where the unit is shown, in cells.
func cell_of(u: BattleUnit) -> Vector2:
	var step := step_of(u)
	if not step.is_empty() and step["kind"] == Kind.MOVE:
		var path: Array[Vector2i] = step["path"]
		var along := progress() * (path.size() - 1)
		var i := mini(int(along), path.size() - 2)
		return Vector2(path[i]).lerp(Vector2(path[i + 1]), along - i)
	return _cells.get(u, Vector2(u.cell))


func hp_of(u: BattleUnit) -> int:
	return _hp.get(u, u.hp)


func facing_left(u: BattleUnit) -> bool:
	return _facing_left.get(u, _battle.team_of(u) != Battle.TEAM_PLAYER)


## Whether the unit has yet to be shown doing something.
func has_steps_left(u: BattleUnit) -> bool:
	return steps.any(func(s): return s["unit"] == u)


# --- Queueing ----------------------------------------------------------------

func _on_moved(u: BattleUnit, path: Array[Vector2i]) -> void:
	if enabled and not _cells.has(u):
		_cells[u] = Vector2(path[0])
	_add({"kind": Kind.MOVE, "unit": u, "path": path, "seconds": SECONDS_PER_CELL * (path.size() - 1)})


func _on_left_field(u: BattleUnit, exit: Vector2i) -> void:
	if enabled:
		ghosts.append(u)
	var path: Array[Vector2i] = [u.cell, exit]
	_add({"kind": Kind.MOVE, "unit": u, "path": path, "leaves": true, "seconds": SECONDS_PER_CELL * 3})


func _on_struck(attacker: BattleUnit, target: BattleUnit, mode: String, hp_before: int) -> void:
	_add_effect(Kind.MELEE if mode == "melee" else Kind.SHOT, attacker, target, hp_before)


func _on_healed(healer: BattleUnit, target: BattleUnit, hp_before: int) -> void:
	_add_effect(Kind.HEAL, healer, target, hp_before)


func _add_effect(kind: Kind, u: BattleUnit, target: BattleUnit, hp_before: int) -> void:
	if enabled and not _hp.has(target):
		_hp[target] = hp_before
	if enabled and target.hp <= 0:
		ghosts.append(target)
	_add({"kind": kind, "unit": u, "target": target, "hp_from": hp_before, "hp_to": target.hp, "seconds": SECONDS[kind]})


func _add(step: Dictionary) -> void:
	if not enabled:
		_begin(step)
		return
	steps.append(step)
	if steps.size() == 1:
		time = 0.0
		_begin(step)


## Turns the acting unit towards where it is going or whom it faces.
func _begin(step: Dictionary) -> void:
	var u: BattleUnit = step["unit"]
	var dx: float
	if step["kind"] == Kind.MOVE:
		dx = step["path"][-1].x - step["path"][0].x
	else:
		dx = cell_of(step["target"]).x - cell_of(u).x
	if dx != 0:
		_facing_left[u] = dx < 0
