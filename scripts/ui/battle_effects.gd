class_name BattleEffects
extends RefCounted
## Draws shots, blows and healing over the battlefield. `t` runs from 0 to 1
## over the step; `cs` is the size of a cell on screen.
##
## A ranged weapon's "effect" in the data files picks its look: bullets,
## bolt, shell, rocket, arc, beam, flame, flak, spit or sporeball. Without one, indirect
## weapons lob shells in an arc, Vael-bonded warriors fire heavy bolts and
## everyone else thin bullets.

const BULLET := Color(1.0, 0.88, 0.5)
const BOLT := Color(1.0, 0.93, 0.72)
const BEAM := Color(0.55, 1.0, 1.0)
const FIRE := Color(1.0, 0.55, 0.15)
## Artillery and Heavies share a cannon and its shells; tank shells are smaller.
const ARTILLERY_STEEL := Color(0.5, 0.53, 0.56)
const ARTILLERY_BAND := Color(0.85, 0.5, 0.22)
const TANK_BRASS := Color(0.72, 0.56, 0.24)
const TANK_BAND := Color(0.62, 0.16, 0.12)
const ACID := Color(0.78, 0.95, 0.25)
const SPORE_SKIN := Color(0.24, 0.17, 0.27)
const SPORE_DUST := Color(0.66, 0.8, 0.3)
const HEAL := Color(0.45, 1.0, 0.6)
## Share of a shot step after which hits have landed and figures fall.
const IMPACT := 0.45


static func draw_shot(ci: CanvasItem, shooter: BattleUnit, figures: int, from: Rect2, to: Rect2, t: float, cs: float) -> void:
	var by_default := "arc" if shooter.is_indirect() else ("bolt" if shooter.has_trait("vael") else "bullets")
	var effect: String = shooter.ranged().get("effect", by_default)
	# One shot for every figure still standing, but it takes two warriors to
	# serve a shoulder-borne cannon.
	var rounds := figures * int(shooter.ranged().get("volley", 1))
	if effect == "arc" and not shooter.has_trait("vehicle"):
		rounds = ceili(figures * 0.5)
	for i in rounds:
		var a := _spot(from, i, 0.0)
		var b := _spot(to, i, 5.0)
		var start := (i / float(rounds)) * (0.3 if effect != "bullets" else 0.55)
		match effect:
			"arc":
				_shell(ci, a, b, start, t, cs, a.distance_to(b) * 0.3 + cs)
			"shell":
				_shell(ci, a, b, start, t, cs, 0.0)
			"rocket":
				_rocket(ci, a, b, start, t, cs)
				_rocket(ci, a + Vector2(0, cs * 0.12), _spot(to, i, 9.0), start + 0.12, t, cs)
			"flak":
				for salvo in 3:
					_flak(ci, a, _spot(to, i * 3 + salvo, 7.0), start + salvo * 0.13, t, cs)
			"spit":
				_spit(ci, a, b, start * 1.2, t, cs)
			"sporeball":
				_spore_ball(ci, a, b, start, t, cs)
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
	var flight := (IMPACT + 0.1) if height > 0.0 else 0.22
	var age := (t - start) / flight
	if age < 0.0:
		return
	if age < 0.25:
		ci.draw_circle(a, cs * 0.24 * (1.0 - age * 3.0), Color(1, 0.9, 0.6))
	if age < 1.0:
		var at := func(when: float) -> Vector2: return a.lerp(b, when) - Vector2(0, sin(when * PI) * height)
		# A thinning trail of smoke behind it.
		for i in range(1, 6):
			var back := age - i * 0.035
			if back > 0.0:
				ci.draw_circle(at.call(back), cs * (0.05 + 0.012 * i), Color(0.75, 0.72, 0.68, 0.4 - i * 0.065))
		var heading: Vector2 = at.call(age + 0.01) - at.call(age - 0.01)
		if height > 0.0:
			_draw_shell(ci, at.call(age), heading.angle(), cs, ARTILLERY_STEEL, ARTILLERY_BAND)
		else:
			_draw_shell(ci, at.call(age), heading.angle(), cs * 0.78, TANK_BRASS, TANK_BAND)
		return
	var blast := (t - start - flight) / 0.25
	if blast < 1.0:
		ci.draw_circle(b, cs * (0.16 + 0.36 * blast), Color(FIRE, 0.8 * (1.0 - blast)))
		ci.draw_circle(b, cs * 0.24 * (1.0 - blast), Color(1, 0.95, 0.7, 1.0 - blast))


## A tracer that bursts into a puff of dark smoke.
static func _flak(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	var age := (t - start) / 0.14
	if age < 0.0:
		return
	if age < 1.0:
		ci.draw_circle(a, cs * 0.1 * (1.0 - age), Color(1, 0.95, 0.7))
		ci.draw_line(a.lerp(b, maxf(0.0, age - 0.3)), a.lerp(b, age), BULLET, maxf(2.0, cs * 0.06), true)
		return
	var puff := (age - 1.0) / 2.6
	if puff < 1.0:
		for i in 4:
			var away := Vector2.from_angle(TAU * i / 4.0 + b.x) * cs * 0.1 * (0.5 + puff)
			ci.draw_circle(b + away, cs * (0.08 + 0.07 * puff), Color(0.16, 0.15, 0.15, 0.7 * (1.0 - puff)))
		if puff < 0.3:
			ci.draw_circle(b, cs * 0.13 * (1.0 - puff * 3.0), FIRE)


## A small rocket that speeds up on a trail of smoke.
static func _rocket(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	var age := (t - start) / 0.28
	if age < 0.0:
		return
	if age < 1.0:
		var at := func(when: float) -> Vector2: return a.lerp(b, when * when)
		for i in range(1, 7):
			if age - i * 0.05 > 0.0:
				ci.draw_circle(at.call(age - i * 0.05), cs * (0.03 + 0.012 * i), Color(0.8, 0.78, 0.74, 0.5 - i * 0.07))
		var along := (b - a).normalized()
		var tail: Vector2 = at.call(age)
		ci.draw_circle(tail, cs * 0.08, FIRE)
		ci.draw_line(tail, tail + along * cs * 0.24, Color(0.1, 0.09, 0.08), maxf(3.0, cs * 0.12))
		ci.draw_line(tail, tail + along * cs * 0.22, Color(0.86, 0.84, 0.78), maxf(1.5, cs * 0.06))
		return
	var blast := (age - 1.0) / 0.7
	if blast < 1.0:
		ci.draw_circle(b, cs * (0.12 + 0.24 * blast), Color(FIRE, 0.8 * (1.0 - blast)))
		ci.draw_circle(b, cs * 0.16 * (1.0 - blast), Color(1, 0.95, 0.7, 1.0 - blast))


## A glob of acid that wobbles on its way, sheds drops and splashes.
static func _spit(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	var age := (t - start) / 0.3
	if age < 0.0 or age > 1.8:
		return
	if age < 1.0:
		var at := func(when: float) -> Vector2: return a.lerp(b, when) - Vector2(0, sin(when * PI) * cs * 0.35)
		for i in range(1, 4):
			if age - i * 0.07 > 0.0:
				ci.draw_circle(at.call(age - i * 0.07), cs * (0.085 - 0.018 * i), Color(ACID, 0.75 - i * 0.15))
		var wobble := 1.0 + 0.2 * sin(age * 25.0)
		ci.draw_circle(at.call(age), cs * 0.12 * wobble, ACID.darkened(0.55))
		ci.draw_circle(at.call(age), cs * 0.09 * wobble, ACID)
		return
	var splash := (age - 1.0) / 0.8
	for i in 5:
		var away := Vector2.from_angle(TAU * i / 5.0 + a.x) * cs * 0.32 * splash
		ci.draw_circle(b + away, cs * 0.075 * (1.0 - splash), Color(ACID, 1.0 - splash))
	ci.draw_circle(b, cs * 0.16 * (1.0 - splash), Color(ACID, 0.8))


## A dark, warty ball flung high, which bursts into a cloud of spores.
static func _spore_ball(ci: CanvasItem, a: Vector2, b: Vector2, start: float, t: float, cs: float) -> void:
	var age := (t - start) / (IMPACT + 0.1)
	if age < 0.0:
		return
	if age < 0.25:
		ci.draw_circle(a, cs * (0.12 + age), Color(SPORE_DUST, 0.6 - age * 2.4))
	if age < 1.0:
		var height := a.distance_to(b) * 0.3 + cs
		var at := func(when: float) -> Vector2: return a.lerp(b, when) - Vector2(0, sin(when * PI) * height)
		for i in range(1, 6):
			if age - i * 0.04 > 0.0:
				ci.draw_circle(at.call(age - i * 0.04), cs * (0.05 + 0.014 * i), Color(SPORE_DUST, 0.42 - i * 0.07))
		var c: Vector2 = at.call(age)
		ci.draw_circle(c, cs * 0.19, Color(0.08, 0.07, 0.06))
		ci.draw_circle(c, cs * 0.165, SPORE_SKIN)
		for i in 3:
			ci.draw_circle(c + Vector2.from_angle(age * 9.0 + TAU * i / 3.0) * cs * 0.09, cs * 0.04, SPORE_DUST)
		return
	var blast := (t - start - IMPACT - 0.1) / 0.35
	if blast < 1.0:
		for i in 7:
			var away := Vector2.from_angle(TAU * i / 7.0) * cs * (0.1 + 0.4 * blast)
			ci.draw_circle(b + away, cs * (0.12 + 0.12 * blast), Color(SPORE_DUST, 0.55 * (1.0 - blast)))
		ci.draw_circle(b, cs * 0.2 * (1.0 - blast), Color(0.95, 1.0, 0.7, 1.0 - blast))


## A shell with a pointed nose and a coloured band.
static func _draw_shell(ci: CanvasItem, centre: Vector2, angle: float, cs: float, metal: Color, band: Color) -> void:
	var l := maxf(5.0, cs * 0.24)  # half its length
	var w := maxf(2.5, cs * 0.09)  # half its width
	ci.draw_set_transform(centre, angle)
	var body := PackedVector2Array([Vector2(-l, -w), Vector2(l * 0.15, -w), Vector2(l * 0.65, -w * 0.62),
		Vector2(l, 0), Vector2(l * 0.65, w * 0.62), Vector2(l * 0.15, w), Vector2(-l, w)])
	ci.draw_colored_polygon(body, metal)
	ci.draw_rect(Rect2(-l * 0.9, -w * 0.7, l * 1.1, w * 0.55), metal.lightened(0.45))
	ci.draw_rect(Rect2(-l * 0.72, -w, l * 0.3, w * 2.0), band)
	body.append(body[0])
	ci.draw_polyline(body, Color(0.08, 0.07, 0.06), 1.2, true)
	ci.draw_set_transform(Vector2.ZERO)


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
