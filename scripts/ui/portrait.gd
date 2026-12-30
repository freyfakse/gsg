class_name Portrait
extends Control
## Draws a character's face. Everything about it follows from who they are, so
## the same person always looks the same; they grey as they age, and their
## expression shows what they think of the order.

const SKIN := ["f0d0b4", "e2b48e", "c98f66", "a56b45", "7a4a2f", "573422"]
const HAIR := ["2a211d", "4a3222", "75492b", "a8743c", "c9a566", "8a3f24"]
const GREY := Color("b9bcc2")
const VASHARI_SKIN := ["a9b8d6", "b9a9d0", "9cc4c4"]
const VASHARI_HAIR := ["e8e6f2", "3b3557", "c7d9e8"]
const CLOTH := {
	Factions.ASSEMBLY: Color("8c6f3a"), Factions.LEVY: Color("5f6b45"), Factions.NAVY: Color("34507e"),
	Factions.GATEWRIGHTS: Color("2f7276"), Factions.TECHGUILDS: Color("93502f"), Factions.SISTERS: Color("6c7480"),
	Factions.VASHARI: Color("5e4588"),
}

var person: Character


static func create(who: Character, height: int) -> Portrait:
	var p := Portrait.new()
	p.person = who
	p.custom_minimum_size = Vector2(height * 0.86, height)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.clip_contents = true
	return p


## Drawn on a board 100 high and 86 wide, with the face in the middle.
func _draw() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(person.name)
	var alien := person.faction == Factions.VASHARI
	var bonded := person.faction == Factions.SISTERS
	var cloth: Color = CLOTH[person.faction]
	var skin := Color(_pick(dice, VASHARI_SKIN if alien else SKIN))
	var hair := Color(_pick(dice, VASHARI_HAIR if alien else HAIR))
	var style := dice.randi_range(0, 4)
	var wide := dice.randf_range(16.5, 20.0) * (0.8 if alien else (1.12 if bonded else 1.0))
	var tall := dice.randf_range(22.0, 25.0) * (1.12 if alien else 1.0)
	var eye := Color.from_hsv(dice.randf(), 0.45, 0.55) if not alien else Color("ffd97a")
	if not alien:
		var greying := clampf((person.age_years() - (120.0 if bonded else 45.0)) / (80.0 if bonded else 25.0), 0.0, 1.0)
		hair = hair.lerp(GREY, greying)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * size.y / 100.0)
	draw_rect(Rect2(0, 0, 86, 100), cloth.darkened(0.72))
	draw_circle(Vector2(43, 40), 38.0, cloth.darkened(0.6), true, -1.0, true)
	var c := Vector2(43, 43)

	# Long hair falls behind the neck and shoulders.
	if style in [1, 4]:
		_shape(_oval(c + Vector2(0, 7), wide + 5.0, tall + (13.0 if style == 4 else 7.0)), hair.darkened(0.25))
	# Neck, shoulders and collar.
	var shoulder := 40.0 if bonded else (27.0 if alien else 34.0)
	_shape([Vector2(43 - shoulder, 101), Vector2(43 - shoulder + 3, 84), Vector2(34, 74), Vector2(52, 74),
		Vector2(43 + shoulder - 3, 84), Vector2(43 + shoulder, 101)], cloth)
	_shape([Vector2(35, 58), Vector2(51, 58), Vector2(52, 77), Vector2(43, 85), Vector2(34, 77)], skin.darkened(0.22))
	_dress(cloth)

	# Ears, then the head.
	for side: float in [-1.0, 1.0]:
		if alien:
			_shape([c + Vector2(side * (wide - 2), -1), c + Vector2(side * (wide + 9), -13), c + Vector2(side * (wide - 1), 7)], skin.darkened(0.1))
		else:
			_shape(_oval(c + Vector2(side * wide, 1), 3.4, 5.0), skin.darkened(0.12))
	_shape(_head(c, wide, tall), skin)
	if person.beard:
		var jaw: Array = []
		for p: Vector2 in _head(c, wide + 0.6, tall + 1.2):
			jaw.append(Vector2(p.x, maxf(p.y, c.y + 8.0)))
		_shape(jaw, hair.darkened(0.08))

	# The face. Brows and mouth turn with their opinion.
	var mood := clampf((person.opinion - 50.0) / 40.0, -1.0, 1.0)
	for side: float in [-1.0, 1.0]:
		var e := c + Vector2(side * wide * 0.45, -1)
		_shape(_oval(e, 3.9, 2.1 if alien else 2.4), Color("f3f1ea"))
		draw_circle(e + Vector2(0, 0.1), 1.8, eye, true, -1.0, true)
		draw_circle(e + Vector2(0, 0.1), 0.8, Color.BLACK, true, -1.0, true)
		draw_line(e + Vector2(-4, -1.9), e + Vector2(4, -1.9), skin.darkened(0.45), 0.9, true)
		draw_line(e + Vector2(-side * 4.0, -5.6 - mood * 1.6), e + Vector2(side * 4.5, -6.0 + mood * 0.8), hair.darkened(0.2), 1.7, true)
	draw_polyline([c + Vector2(-0.5, 0), c + Vector2(2.4, 8), c + Vector2(-1.4, 8.8)], skin.darkened(0.28), 1.1, true)
	var m := c + Vector2(0, tall * 0.58)
	var mouth: PackedVector2Array = []
	for i in 9:
		var t := i / 4.0 - 1.0
		mouth.append(m + Vector2(t * 5.5, -t * t * mood * 2.4))
	draw_polyline(mouth, skin.darkened(0.55).lerp(Color("7a2f2f"), 0.4), 1.5, true)

	var old := person.age_years() > (300 if alien else (130 if bonded else 55))
	if old:
		for side: float in [-1.0, 1.0]:
			draw_line(c + Vector2(side * 5, 8.5), c + Vector2(side * 8, 13), skin.darkened(0.2), 0.8, true)
			draw_line(c + Vector2(side * wide * 0.45 - 3, 3.6), c + Vector2(side * wide * 0.45 + 3, 3.8), skin.darkened(0.18), 0.7, true)
	if bonded and dice.randf() < 0.7:
		var s := -1.0 if dice.randf() < 0.5 else 1.0
		draw_line(c + Vector2(s * 11, -9), c + Vector2(s * 7, 11), skin.lightened(0.3), 1.1, true)

	_hair_on_top(style, c, wide, tall, hair)
	draw_set_transform(Vector2.ZERO)
	var frame := UiKit.BRASS if person.leader else UiKit.LINE
	draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0), frame, false, 2.0)


func _hair_on_top(style: int, c: Vector2, wide: float, tall: float, hair: Color) -> void:
	if style == 0:
		return  # shaved
	var low := -8.0 if style == 2 else -11.0
	var cap: Array = []
	for p: Vector2 in _oval(c, wide + 1.6, tall + 2.4):
		if p.y < c.y + low + 6.0:
			cap.append(p)
	# The hairline: straight back, a parting to one side, or a fringe.
	var line: Array = [Vector2(wide * 0.8, -11), Vector2(0, -16), Vector2(-wide * 0.8, -11)]
	match style:
		2: line = [Vector2(wide * 0.85, -8), Vector2(wide * 0.3, -11), Vector2(-wide * 0.3, -17), Vector2(-wide * 0.85, -8)]
		3: line = [Vector2(wide * 0.8, -12), Vector2(wide * 0.2, -19), Vector2(-wide * 0.2, -14), Vector2(-wide * 0.8, -12)]
	for p: Vector2 in line:
		cap.append(c + p)
	_shape(cap, hair)
	if style == 3:
		draw_circle(c + Vector2(0, -tall - 3.5), 6.0, hair.darkened(0.1), true, -1.0, true)


## What marks out each faction: braid, a chain of office, a high collar.
func _dress(cloth: Color) -> void:
	var trim := cloth.lightened(0.35)
	match person.faction:
		Factions.ASSEMBLY:
			draw_polyline([Vector2(24, 80), Vector2(34, 92), Vector2(43, 96), Vector2(52, 92), Vector2(62, 80)], UiKit.BRASS, 2.2, true)
			draw_circle(Vector2(43, 96), 3.4, UiKit.BRASS.lightened(0.2), true, -1.0, true)
		Factions.LEVY:
			_shape([Vector2(33, 73), Vector2(43, 85), Vector2(37, 91), Vector2(28, 78)], cloth.darkened(0.25))
			_shape([Vector2(53, 73), Vector2(43, 85), Vector2(49, 91), Vector2(58, 78)], cloth.darkened(0.25))
		Factions.NAVY:
			for side: float in [-1.0, 1.0]:
				_shape([Vector2(43 + side * 18, 79), Vector2(43 + side * 33, 85), Vector2(43 + side * 32, 90), Vector2(43 + side * 17, 84)], UiKit.BRASS)
			draw_line(Vector2(43, 85), Vector2(43, 100), trim, 1.6, true)
		Factions.GATEWRIGHTS:
			draw_arc(Vector2(43, 78), 14.0, 0.25, PI - 0.25, 20, Color("7fe0dc"), 2.4, true)
		Factions.TECHGUILDS:
			_shape([Vector2(29, 80), Vector2(57, 80), Vector2(60, 101), Vector2(26, 101)], cloth.darkened(0.45))
			for x: float in [33.0, 53.0]:
				draw_circle(Vector2(x, 85), 1.8, UiKit.BRASS, true, -1.0, true)
		Factions.SISTERS:
			_shape([Vector2(28, 70), Vector2(35, 66), Vector2(38, 80), Vector2(43, 86), Vector2(48, 80), Vector2(51, 66), Vector2(58, 70), Vector2(56, 88), Vector2(30, 88)], cloth.lightened(0.18))
		Factions.VASHARI:
			_shape([Vector2(29, 62), Vector2(35, 76), Vector2(43, 90), Vector2(31, 86)], trim)
			_shape([Vector2(57, 62), Vector2(51, 76), Vector2(43, 90), Vector2(55, 86)], trim)


func _head(c: Vector2, wide: float, tall: float) -> Array:
	var out: Array = []
	for i in 32:
		var a := TAU * i / 32.0
		var p := Vector2(cos(a) * wide, sin(a) * tall)
		if p.y > 0.0:
			p.x *= 1.0 - 0.2 * p.y / tall  # narrower at the chin
		out.append(c + p)
	return out


func _oval(c: Vector2, wide: float, tall: float) -> Array:
	var out: Array = []
	for i in 32:
		out.append(c + Vector2(cos(TAU * i / 32.0) * wide, sin(TAU * i / 32.0) * tall))
	return out


func _shape(points: Array, colour: Color) -> void:
	var packed := PackedVector2Array(points)
	draw_colored_polygon(packed, colour)
	packed.append(packed[0])
	draw_polyline(packed, colour, 0.6, true)


func _pick(dice: RandomNumberGenerator, from: Array) -> String:
	return from[dice.randi_range(0, from.size() - 1)]
