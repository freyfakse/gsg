class_name BattleEffects
extends RefCounted
## Draws shots, blows and healing over the battlefield. `t` runs from 0 to 1
## over the step; `cs` is the size of a cell on screen.
##
## A ranged weapon's "effect" in the data files picks its look: bullets,
## bolt, shell, beam or flame. Without one, Vael-bonded warriors fire bolts, few
## and heavy, and everyone else a hail of bullets. Indirect weapons always lob shells.

const BULLET := Color(1.0, 0.88, 0.5)
const BOLT := Color(1.0, 0.93, 0.72)
const BEAM := Color(0.55, 1.0, 1.0)
const FIRE := Color(1.0, 0.55, 0.15)
const HEAL := Color(0.45, 1.0, 0.6)
## Share of a shot step after which hits have landed and figures fall.
const IMPACT := 0.45


static func draw_shot(ci: CanvasItem, shooter: BattleUnit, figures: int, from: Rect2, to: Rect2, t: float, cs: float) -> void:
	var effect: String = "arc" if shooter.is_indirect() else shooter.ranged().get("effect", "bolt" if shooter.has_trait("vael") else "bullets")
	# Big guns fire one round per vehicle; squads a burst between them.
	var rounds := figures if shooter.has_trait("vehicle") else clampi(figures, 2, 8)
	if effect == "bullets":
		rounds *= 2
	elif effect == "bolt":
		rounds = clampi(ceili(figures * 0.5), 1, 4)
	for i in rounds:
		var a := _spot(from, i, 0.0)
		var b := _spot(to, i, 5.0)
		var start := (i / float(rounds)) * (0.3 if effect != "bullets" else 0.55)
		match effect:
			"arc":
				_shell(ci, a, b, start, t, cs, a.distance_to(b) * 0.3 + cs)
			"shell":
				_shell(ci, a, b, start, t, cs, 0.0)
			"bolt":
				_bolt(ci, a, b, start * 1.2, t, cs)
			"beam":
				_beam(ci, a, b, start, t, cs)
			"flame":
				_flame(ci, a, b, start, t, cs)
			_:
				_bullet(ci, a, b, start, t, cs)


static func draw_blows(ci: CanvasItem, to: Rect2, t: float, cs: float) -> void:
	for i in 4:
		var age := (t - 0.3 - i * 0.09) / 0.25
		if age < 0.0 or age > 1.0:
			continue
		var c := _spot(to, i, 2.0)
		var angle := _rand(i, 3.0) * TAU
		ci.draw_arc(c, cs * 0.28, angle, angle + PI * 0.7 * minf(1.0, age * 2.0), 10, Color(1, 1, 1, 1.0 - age), maxf(1.5, cs * 0.06), true)


static func draw_healing(ci: CanvasItem, to: Rect2, t: float, cs: float) -> void:
	for i in 6:
		var age := (t - i * 0.08) / 0.6
		if age < 0.0 or age > 1.0:
			continue
		var c := _spot(to, i, 4.0) - Vector2(0, cs * 0.45 * age)
		var arm := cs * 0.08
		var col := Color(HEAL, 1.0 - age)
		ci.draw_line(c - Vector2(arm, 0), c + Vector2(arm, 0), col, maxf(2.0, cs * 0.05))
		ci.draw_line(c - Vector2(0, arm), c + Vector2(0, arm), col, maxf(2.0, cs * 0.05))


static func _bullet(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	var age := (t - start) / 0.16
	if age < 0.0 or age > 1.6:
		return
	if age < 0.4:
		ci.draw_circle(a, cs * 0.07, Color(1, 0.95, 0.7))
	if age < 1.0:
		var head := a.lerp(b, age)
		var tail := a.lerp(b, maxf(0.0, age - 0.25))
		ci.draw_line(tail, head, BULLET, maxf(1.5, cs * 0.04), true)
	else:
		ci.draw_circle(b, cs * 0.06, Color(BULLET, 1.6 - age))


static func _bolt(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	var age := (t - start) / 0.24
	if age < 0.0 or age > 2.0:
		return
	if age < 0.45:
		ci.draw_circle(a, cs * 0.2 * (1.0 - age * 1.5), Color(1, 0.85, 0.5, 0.9))
	if age < 1.0:
		var head := a.lerp(b, age)
		var tail := head - (b - a).normalized() * minf(cs * 0.6, a.distance_to(head))
		ci.draw_line(tail, head, Color(FIRE, 0.55), cs * 0.2, true)
		ci.draw_line(tail, head, BOLT, cs * 0.1, true)
		ci.draw_circle(head, cs * 0.085, Color.WHITE)
	else:
		var blast := age - 1.0
		ci.draw_circle(b, cs * (0.1 + 0.18 * blast), Color(FIRE, 0.75 * (1.0 - blast)))
		ci.draw_circle(b, cs * 0.13 * (1.0 - blast), Color(1, 0.97, 0.85, 1.0 - blast))


static func _shell(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float, height: float) -> void:
	var flight := (IMPACT + 0.1) if height > 0.0 else 0.2
	var age := (t - start) / flight
	if age < 0.0:
		return
	if age < 0.2:
		ci.draw_circle(a, cs * 0.16 * (1.0 - age * 3.0), Color(1, 0.9, 0.6))
	if age < 1.0:
		ci.draw_circle(a.lerp(b, age) - Vector2(0, sin(age * PI) * height), maxf(2.0, cs * 0.07), Color(0.12, 0.1, 0.1))
		ci.draw_circle(a.lerp(b, age) - Vector2(0, sin(age * PI) * height), maxf(1.0, cs * 0.04), FIRE)
		return
	var blast := (t - start - flight) / 0.25
	if blast < 1.0:
		ci.draw_circle(b, cs * (0.12 + 0.3 * blast), Color(FIRE, 0.8 * (1.0 - blast)))
		ci.draw_circle(b, cs * 0.18 * (1.0 - blast), Color(1, 0.95, 0.7, 1.0 - blast))


static func _beam(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	var age := (t - start) / 0.4
	if age < 0.0 or age > 1.0:
		return
	ci.draw_line(a, b, Color(BEAM, 0.35 * (1.0 - age)), cs * 0.16, true)
	ci.draw_line(a, b, Color(1, 1, 1, 1.0 - age), maxf(1.5, cs * 0.05), true)
	ci.draw_circle(b, cs * 0.14 * (1.0 - age), BEAM)


static func _flame(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	for puff in 5:
		var age := (t - start - puff * 0.05) / 0.4
		if age < 0.0 or age > 1.0:
			continue
		var col := Color(1, 0.9, 0.4).lerp(Color(0.8, 0.2, 0.08), age)
		ci.draw_circle(a.lerp(b, age), cs * (0.05 + 0.2 * age), Color(col, 0.6 * (1.0 - age * 0.7)))


## A spot among the unit's figures, the same every frame.
static func _spot(r: Rect2, i: int, salt: float) -> Vector2:
	return r.position + r.size * Vector2(0.2 + 0.6 * _rand(i, salt), 0.2 + 0.45 * _rand(i, salt + 1.0))


static func _rand(i: int, salt: float) -> float:
	return fposmod(sin(i * 12.99 + salt * 78.23) * 437.58, 1.0)
