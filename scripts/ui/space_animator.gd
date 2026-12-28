class_name SpaceAnimator
extends RefCounted
## Plays the moves and shots of a SpaceBattle one after another for SpaceView.
## The rules resolve at once, so until its turn to play comes, each ship is
## shown as it was, even if it is now destroyed.

signal finished

enum Kind { MOVE, JUMP, FIRE }

const SECONDS_PER_STEP := 0.13
const FIRE_SECONDS := {"shells": 0.75, "beam": 0.6, "torpedo": 1.0, "craft": 1.1, "acid": 0.8, "burst": 0.7}
const JUMP_SECONDS := 0.6

## Steps still to play, the current one first.
var steps: Array[Dictionary] = []
## Seconds into the current step.
var time: float = 0.0
## Destroyed ships whose end hasn't been shown yet.
var ghosts: Array[SpaceShip] = []

var _at: Dictionary = {}  # ship -> Vector3i, where it is shown
var _hull: Dictionary = {}
var _shield: Dictionary = {}
var _battle: SpaceBattle


func watch(battle: SpaceBattle) -> void:
	if _battle:
		_battle.moved.disconnect(_on_moved)
		_battle.fired.disconnect(_on_fired)
	finish()
	_battle = battle
	_battle.moved.connect(_on_moved)
	_battle.fired.connect(_on_fired)


func is_playing() -> bool:
	return not steps.is_empty()


func advance(delta: float) -> void:
	if not is_playing():
		return
	time += delta
	while is_playing() and time >= steps[0]["seconds"]:
		var step: Dictionary = steps.pop_front()
		time -= step["seconds"]
		if step["kind"] != Kind.FIRE:
			_at[step["ship"]] = step["path"][-1]
			continue
		_hull[step["target"]] = step["hit"]["hull_left"]
		_shield[step["target"]] = step["hit"]["shield_left"]
		if step["hit"]["hull_left"] <= 0:
			ghosts.erase(step["target"])
		if step["weapon"].get("spends", false):
			ghosts.erase(step["ship"])
	if not is_playing():
		finish()


## Skips to how things really stand.
func finish() -> void:
	var was_playing := not _at.is_empty() or not _hull.is_empty()
	steps.clear()
	ghosts.clear()
	_at.clear()
	_hull.clear()
	_shield.clear()
	time = 0.0
	if was_playing:
		finished.emit()


func progress() -> float:
	return clampf(time / steps[0]["seconds"], 0.0, 1.0) if is_playing() else 0.0


func hull_of(s: SpaceShip) -> int:
	return _hull.get(s, s.hull)


func shield_of(s: SpaceShip) -> int:
	return _shield.get(s, s.shield)


## Where the ship is shown: {"cell": Vector2, "angle", "alpha"}.
func place_of(s: SpaceShip) -> Dictionary:
	if is_playing() and steps[0]["kind"] != Kind.FIRE and steps[0]["ship"] == s:
		var path: Array[Vector3i] = steps[0]["path"]
		if steps[0]["kind"] == Kind.JUMP:
			# It fades out in one place and in at the other.
			var t := progress()
			var end: Vector3i = path[0] if t < 0.5 else path[-1]
			return {"cell": Vector2(end.x, end.y), "angle": end.z * PI / 4.0, "alpha": absf(t * 2.0 - 1.0)}
		var along := progress() * (path.size() - 1)
		var i := mini(int(along), path.size() - 2)
		var a := path[i]
		var b := path[i + 1]
		return {"cell": Vector2(a.x, a.y).lerp(Vector2(b.x, b.y), along - i),
			"angle": lerp_angle(a.z * PI / 4.0, b.z * PI / 4.0, along - i), "alpha": 1.0}
	var at: Vector3i = _at.get(s, Vector3i(s.cell.x, s.cell.y, s.facing))
	return {"cell": Vector2(at.x, at.y), "angle": at.z * PI / 4.0, "alpha": 1.0}


func _on_moved(s: SpaceShip, path: Array[Vector3i], jumped: bool) -> void:
	if not BattleAnimator.enabled:
		return
	if not _at.has(s):
		_at[s] = path[0]
	steps.append({"kind": Kind.JUMP if jumped else Kind.MOVE, "ship": s, "path": path,
		"seconds": JUMP_SECONDS if jumped else SECONDS_PER_STEP * (path.size() - 1)})


func _on_fired(s: SpaceShip, weapon: Dictionary, target: SpaceShip, hit: Dictionary) -> void:
	if not BattleAnimator.enabled:
		return
	if not _hull.has(target):
		_hull[target] = hit["hull_left"] + hit["hull"]
		_shield[target] = hit["shield_left"] + hit["shield"]
	if hit["hull_left"] <= 0:
		ghosts.append(target)
	if weapon.get("spends", false):
		ghosts.append(s)
		_hull[s] = _hull.get(s, s.hull)
	steps.append({"kind": Kind.FIRE, "ship": s, "weapon": weapon, "target": target, "hit": hit,
		"seconds": FIRE_SECONDS.get(weapon["effect"], 0.75)})
