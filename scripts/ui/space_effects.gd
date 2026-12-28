class_name SpaceEffects
extends RefCounted
## Draws ships' fire, shield flashes and explosions. `t` runs from 0 to 1 over
## the step; `cs` is the size of a cell on screen.

const SHELL := Color(1.0, 0.86, 0.5)
const FIRE := Color(1.0, 0.55, 0.15)
const BEAM := Color(0.55, 1.0, 1.0)
const LANCE := Color(1.0, 0.8, 0.45)
const ACID := Color(0.78, 0.95, 0.25)
const SHIELD := Color(0.45, 0.75, 1.0)
## Share of the step after which the target is hit.
const IMPACT := 0.55


## `angle` is the way the shooter faces; broadsides fire from along its hull.
static func draw_fire(ci: CanvasItem, weapon: Dictionary, a: Vector2, b: Vector2, angle: float, length: float, tint: Color, t: float, cs: float) -> void:
	var along := Vector2.from_angle(angle)
	var broadside: bool = weapon["arc"] in ["port", "starboard"]
	match weapon["effect"]:
		"beam":
			var glow := BEAM if tint == Color.TRANSPARENT else tint
			for i in 3 if broadside else 1:
				var from := a + (along * (i - 1) * length * 0.25 if broadside else along * length * 0.45)
				var fade := sin(clampf(t * 1.25, 0.0, 1.0) * PI)
				ci.draw_line(from, b, Color(glow, 0.35 * fade), cs * 0.2, true)
				ci.draw_line(from, b, Color(1, 1, 1, fade), cs * 0.06, true)
				ci.draw_circle(b, cs * 0.2 * fade, Color(glow, 0.8))
		"torpedo":
			for i in 3:
				_torpedo(ci, a + along * length * 0.3, b + _spread(i) * cs * 0.2, (i - 1) * cs * 0.55, t / IMPACT - i * 0.12, cs)
		"craft":
			for i in 3:
				_craft(ci, a, b, i, t, cs, tint)
		"acid":
			for i in 4:
				var age := t / IMPACT - i * 0.12
				if age > 0.0 and age < 1.0:
					var at := a.lerp(b + _spread(i) * cs * 0.25, age)
					ci.draw_circle(at, cs * 0.13, ACID.darkened(0.5))
					ci.draw_circle(at, cs * 0.09, ACID)
		"burst":
			ci.draw_circle(a.lerp(b, 0.5), cs * 1.1 * t, Color(ACID, 0.6 * (1.0 - t)))
		_:
			var n := 7 if broadside else 3
			for i in n:
				var from := a + along * length * ((i / float(n - 1) - 0.5) * 0.7 if broadside else 0.35)
				var age := t / IMPACT - 0.06 * i
				if age < 0.0 or age > 1.0:
					continue
				var to := b + _spread(i) * cs * 0.22
				var head := from.lerp(to, age)
				if age < 0.35:
					ci.draw_circle(from, cs * 0.13 * (1.0 - age * 2.5), Color(1, 0.95, 0.75))
				var tail := head - (to - from).normalized() * minf(cs * 0.4, from.distance_to(head))
				ci.draw_line(tail, head, Color(FIRE, 0.6), cs * 0.1, true)
				ci.draw_line(tail, head, SHELL, cs * 0.045, true)


## What the target shows once it is hit, and the damage in figures.
static func draw_hit(ci: CanvasItem, hit: Dictionary, from: Vector2, at: Vector2, radius: float, font: Font, t: float, cs: float) -> void:
	var age := (t - IMPACT) / (1.0 - IMPACT)
	if age < 0.0:
		return
	var toward := (from - at).angle()
	if hit["shield"] > 0:
		ci.draw_arc(at, radius, toward - 1.0, toward + 1.0, 24, Color(SHIELD, 0.95 * (1.0 - age)), maxf(2.0, cs * 0.1), true)
		ci.draw_circle(at, radius, Color(SHIELD, 0.14 * (1.0 - age)))
	if hit["hull"] > 0:
		var side := at + Vector2.from_angle(toward) * radius * 0.25
		ci.draw_circle(side, cs * (0.12 + 0.3 * age), Color(FIRE, 0.75 * (1.0 - age)))
		ci.draw_circle(side, cs * 0.2 * (1.0 - age), Color(1, 0.95, 0.7))
	if hit["hull_left"] <= 0:
		for i in 6:
			var burst := clampf(age * 1.6 - i * 0.1, 0.0, 1.0)
			var c := at + _spread(i) * radius * 0.7
			ci.draw_circle(c, cs * (0.15 + 0.5 * burst), Color(FIRE, 0.7 * (1.0 - burst) if burst > 0.0 else 0.0))
			ci.draw_circle(c, cs * 0.35 * (1.0 - burst), Color(1, 0.95, 0.75, 1.0 if burst > 0.0 else 0.0))
	var fs := maxi(13, int(cs * 0.4))
	var x := at.x - cs
	var y := at.y - radius - age * cs * 0.4
	if hit["hull"] > 0:
		ci.draw_string_outline(font, Vector2(x, y), "−%d" % hit["hull"], HORIZONTAL_ALIGNMENT_CENTER, cs * 2.0, fs, 5, Color.BLACK)
		ci.draw_string(font, Vector2(x, y), "−%d" % hit["hull"], HORIZONTAL_ALIGNMENT_CENTER, cs * 2.0, fs, Color(1, 0.6, 0.5))
		y -= fs
	if hit["shield"] > 0:
		ci.draw_string_outline(font, Vector2(x, y), "−%d" % hit["shield"], HORIZONTAL_ALIGNMENT_CENTER, cs * 2.0, fs, 5, Color.BLACK)
		ci.draw_string(font, Vector2(x, y), "−%d" % hit["shield"], HORIZONTAL_ALIGNMENT_CENTER, cs * 2.0, fs, SHIELD.lightened(0.3))


## Boarding craft crossing to a ship, and the flashes of the fight aboard.
static func draw_boarders(ci: CanvasItem, a: Vector2, b: Vector2, tint: Color, t: float, cs: float) -> void:
	var f := (b - a).normalized()
	var side := f.orthogonal()
	for i in 4:
		var age := t / IMPACT - i * 0.07
		if age <= 0.0 or age >= 1.0:
			continue
		var here := a.lerp(b, age) + side * (i - 1.5) * cs * 0.22 * (1.0 - age * 0.5)
		ci.draw_line(here - f * cs * 0.35, here, Color(0.6, 0.8, 1.0, 0.5), cs * 0.05, true)
		ci.draw_colored_polygon(PackedVector2Array([here + f * cs * 0.17, here + side * cs * 0.08, here - f * cs * 0.12 + side * cs * 0.08,
			here - f * cs * 0.12 - side * cs * 0.08, here - side * cs * 0.08]), tint.lightened(0.25))
	if t > IMPACT:
		for i in 6:
			var flash := fposmod(t * 7.0 + i * 0.37, 1.0)
			ci.draw_circle(b + _spread(i) * cs * 0.45, cs * 0.09 * (1.0 - flash), Color(1.0, 0.9, 0.6, 1.0 - flash))


## A torpedo that swings out before it runs in, on a trail of exhaust.
static func _torpedo(ci: CanvasItem, a: Vector2, b: Vector2, swing: float, age: float, cs: float) -> void:
	if age < 0.0 or age > 1.0:
		return
	var out := (b - a).orthogonal().normalized() * swing
	var at := func(when: float) -> Vector2: return a.lerp(b, when * when * 0.6 + when * 0.4) + out * sin(when * PI)
	for i in range(1, 9):
		if age - i * 0.035 > 0.0:
			ci.draw_circle(at.call(age - i * 0.035), cs * (0.04 + 0.008 * i), Color(0.7, 0.82, 1.0, 0.5 - i * 0.055))
	var tail: Vector2 = at.call(age)
	var nose: Vector2 = tail + (at.call(minf(1.0, age + 0.02)) - at.call(age - 0.02)).normalized() * cs * 0.28
	ci.draw_circle(tail, cs * 0.09, Color(0.6, 0.8, 1.0))
	ci.draw_line(tail, nose, Color(0.08, 0.08, 0.1), maxf(3.0, cs * 0.14), true)
	ci.draw_line(tail, nose, Color(0.88, 0.86, 0.8), maxf(1.5, cs * 0.07), true)


## Stormcraft make a pass over the target and turn for home.
static func _craft(ci: CanvasItem, a: Vector2, b: Vector2, i: int, t: float, cs: float, tint: Color) -> void:
	var out := (b - a).orthogonal().normalized() * cs * (0.8 + 0.35 * i)
	var at := func(when: float) -> Vector2: return a + (b - a) * 0.5 * (1.0 - cos(when * TAU)) + out * sin(when * TAU)
	var age := clampf(t * 1.1 - i * 0.05, 0.0, 1.0)
	if age <= 0.0 or age >= 1.0:
		return
	var here: Vector2 = at.call(age)
	var f: Vector2 = (at.call(age + 0.01) - at.call(age - 0.01)).normalized()
	var side := f.orthogonal()
	ci.draw_colored_polygon(PackedVector2Array([here + f * cs * 0.18, here - f * cs * 0.12 + side * cs * 0.2,
		here - f * cs * 0.04, here - f * cs * 0.12 - side * cs * 0.2]), tint.lightened(0.3) if tint.a > 0.0 else Color.WHITE)
	if age > 0.3 and age < 0.55:
		ci.draw_line(here, b, Color(SHELL, 0.8), maxf(1.0, cs * 0.03), true)


static func _spread(i: int) -> Vector2:
	return Vector2.from_angle(i * 2.4) * (0.35 + 0.65 * fposmod(i * 0.618, 1.0))
