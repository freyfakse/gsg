class_name AutoBattle
extends RefCounted
## Plays an orbit battle or a siege with the AI on both sides. start() does it in
## the background, since a big siege takes seconds: nothing else may touch the
## battle until `finished`.

## A battle that has gone on this long is broken off, and the enemy stays.
const MAX_ROUNDS := 40

## The OrbitBattle or Siege being fought.
var orbit: OrbitBattle
var siege: Siege
var finished := false
var _queue: Array = []
var _task: int = -1
var _cancelled := false


static func for_orbit(o: OrbitBattle) -> AutoBattle:
	var a := AutoBattle.new()
	a.orbit = o
	o.battle.start()
	a._queue = o.battle.team_ships(o.battle.turn_team)
	return a


## Every squad takes the field.
static func for_siege(s: Siege) -> AutoBattle:
	var a := AutoBattle.new()
	a.siege = s
	s.deploy_all()
	s.battle.start()
	a._queue = s.battle.team_units(s.battle.turn_team)
	return a


func is_over() -> bool:
	return _winner() != "" or _round() > MAX_ROUNDS


func is_won() -> bool:
	return _winner() == Battle.TEAM_PLAYER


func _winner() -> String:
	return orbit.battle.winner() if orbit else siege.battle.winner()


func _round() -> int:
	return orbit.battle.round_number if orbit else siege.battle.round_number


## Lets the next one act.
func step() -> void:
	if is_over():
		return
	if orbit:
		var b := orbit.battle
		if _queue.is_empty():
			b.end_turn()
			_queue = b.team_ships(b.turn_team)
		else:
			SpaceAI.act(b, _queue.pop_front())
		return
	var b := siege.battle
	if _queue.is_empty():
		b.end_turn()
		_queue = b.team_units(b.turn_team)
		return
	var u: BattleUnit = _queue.pop_front()
	if u.is_alive() and b.units.has(u):
		BattleAI.act(b, u)


## Plays it to the end.
func run() -> void:
	while not is_over() and not _cancelled:
		step()
	finished = true


func start() -> void:
	_task = WorkerThreadPool.add_task(run, true, "Autoresolve")


## Waits for the end of what start() began.
func wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func cancel() -> void:
	_cancelled = true
	wait()
