class_name HqView
extends Control
## The headquarters seen from the side with its front cut away: a world's
## buildings and what is dug below them, or the hulls of a hearthship in space. Click a slot to
## select it.

signal slot_picked(at: Vector3i)  # section, column, row; x is -1 for nothing

const CELL := Vector2(118, 82)
const GAP := 7.0
const SKY := 70.0  # above the topmost row
const SIDE := 74.0  # room for a hull's bow and engines
const HULL_SPACE := 66.0
const NOWHERE := Vector3i(-1, 0, 0)

## The light in each room.
const TINTS := {
	Hq.HALL: Color("6b5a3a"), Hq.QUARTERS: Color("4a4f63"), Hq.BONDING: Color("35655a"), Hq.VAULT: Color("2f5f3f"),
	Hq.TRAINING: Color("5c5146"), Hq.FORGE: Color("6e3f28"), Hq.SHIPYARD: Color("3d5468"), Hq.INFIRMARY: Color("52686b"),
	Hq.COUNTING: Color("5d5030"),
}

var hq: Hq
var world: World
var colour := Color.WHITE
var selected := NOWHERE
var _hovered := NOWHERE


func _init(show_hq: Hq, over: World, order_colour: Color, at: Vector3i) -> void:
	hq = show_hq
	world = over
	colour = order_colour
	selected = at
	custom_minimum_size = _wanted_size()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_exited.connect(func():
		_hovered = NOWHERE
		queue_redraw())
	resized.connect(queue_redraw)


func _wanted_size() -> Vector2:
	var step := CELL + Vector2(GAP, GAP)
	if not hq.is_fleet:
		return Vector2(hq.sections[0]["cols"] * step.x + GAP, SKY + hq.sections[0]["rows"] * step.y + 30)
	var high := HULL_SPACE
	for s in hq.sections:
		high += s["rows"] * step.y + HULL_SPACE
	return Vector2(5 * step.x + SIDE * 2, high)


## Top left corner of a section's first slot.
func _corner(section: int) -> Vector2:
	var step := CELL + Vector2(GAP, GAP)
	var wide: float = hq.sections[section]["cols"] * step.x - GAP
	var x := maxf(GAP, (size.x - wide) / 2.0)
	if not hq.is_fleet:
		return Vector2(x, SKY)
	var y := HULL_SPACE
	for i in section:
		y += hq.sections[i]["rows"] * step.y + HULL_SPACE
	return Vector2(x, y)


func slot_rect(at: Vector3i) -> Rect2:
	return Rect2(_corner(at.x) + Vector2(at.y - hq.sections[at.x]["left"], at.z - hq.sections[at.x]["top"]) * (CELL + Vector2(GAP, GAP)), CELL)


## Where the first hall stands, whatever has grown around it.
func hall_centre() -> Vector2:
	return slot_rect(Vector3i(0, 2, 0)).get_center()


func _slot_at(p: Vector2) -> Vector3i:
	for i in hq.sections.size():
		for row in hq.rows(i):
			for col in hq.columns(i):
				if slot_rect(Vector3i(i, col, row)).has_point(p):
					return Vector3i(i, col, row)
	return NOWHERE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		var scroll := get_parent() as ScrollContainer
		if scroll:
			scroll.scroll_horizontal -= int(event.relative.x)
			scroll.scroll_vertical -= int(event.relative.y)
	elif event is InputEventMouseMotion:
		var at := _slot_at(event.position)
		if at != _hovered:
			_hovered = at
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var at := _slot_at(event.position)
		accept_event()
		# Deferred: the page is rebuilt, and this view with it.
		(func(): slot_picked.emit(NOWHERE if at == selected else at)).call_deferred()


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	if hq.is_fleet:
		_draw_space()
	else:
		_draw_ground()
	for i in hq.sections.size():
		for row in hq.rows(i):
			for col in hq.columns(i):
				_draw_slot(Vector3i(i, col, row), hq.slot(i, col, row))
	for at in [_hovered, selected]:
		if at != NOWHERE and at.x < hq.sections.size():
			draw_rect(slot_rect(at).grow(2), UiKit.BRASS if at == selected else Color(UiKit.BRASS, 0.55), false, 2.0)


func _dice(seed_value: Variant) -> RandomNumberGenerator:
	var d := RandomNumberGenerator.new()
	d.seed = hash(seed_value)
	return d


func _draw_ground() -> void:
	var land := PlanetLook.ground_colours(world)
	var rock := land[0].lerp(Color(0.16, 0.14, 0.13), 0.62)
	var horizon := slot_rect(Vector3i(0, 0, 0)).end.y + 2.0
	# The sky, lightest at the horizon.
	for i in 24:
		var t := i / 23.0
		draw_rect(Rect2(0, i * horizon / 24.0, size.x, horizon / 24.0 + 1), Color(0.05, 0.07, 0.12).lerp(land[1].lerp(Color(0.5, 0.5, 0.55), 0.5), t * t * 0.6))
	var dice := _dice(world.id)
	for i in roundi(horizon * size.x / 2600.0):
		draw_circle(Vector2(dice.randf() * size.x, dice.randf() * horizon * 0.7), dice.randf_range(0.5, 1.2), Color(1, 1, 1, dice.randf_range(0.2, 0.6)))
	for layer in 3:
		var hills := PackedVector2Array([Vector2(0, horizon + 2)])
		var steps := maxi(8, roundi(size.x / 65.0))
		for i in steps + 1:
			hills.append(Vector2(size.x * i / steps, horizon - dice.randf_range(6, 92 - layer * 32)))
		hills.append(Vector2(size.x, horizon + 2))
		draw_colored_polygon(hills, land[1].darkened(0.62 - layer * 0.1))
	draw_rect(Rect2(0, horizon, size.x, size.y - horizon), rock)
	# Layers of rock, darker with depth.
	var y := horizon + 24.0
	while y < size.y:
		var line := PackedVector2Array()
		var off := dice.randf() * 10.0
		for i in 25:
			line.append(Vector2(size.x * i / 24.0, y + sin(i * 0.9 + off) * 4.0 + dice.randf_range(-2, 2)))
		draw_polyline(line, rock.lightened(0.09) if dice.randf() < 0.5 else rock.darkened(0.2), dice.randf_range(1.0, 4.0))
		y += dice.randf_range(16, 34)
	for i in 70:
		var at := Vector2(dice.randf() * size.x, dice.randf_range(horizon + 14, size.y))
		draw_circle(at, dice.randf_range(1.0, 3.5), rock.lightened(0.12) if i % 2 else rock.darkened(0.25))
	draw_rect(Rect2(0, horizon, size.x, 5), land[1].darkened(0.15))
	for col in hq.columns(0):
		_draw_building(col, horizon)


## The walls and roof around what stands on one column of the ground.
func _draw_building(col: int, horizon: float) -> void:
	var steel := Color(0.24, 0.26, 0.31)
	var up := func(c: int, row: int) -> bool:
		var s := hq.slot(0, c, row)
		return not s.is_empty() and s["state"] != Hq.SOLID
	var peak := 1  # row of the topmost storey
	for row in hq.rows(0):
		if row > 0 or not up.call(col, row):
			continue
		peak = mini(peak, row)
		var r := slot_rect(Vector3i(0, col, row)).grow_individual(4, 4, 4, 4)
		# Walls meet where the next column stands as high.
		if up.call(col + 1, row):
			r.end.x += GAP
		draw_rect(r, steel)
		draw_line(r.position, Vector2(r.position.x, r.end.y), steel.lightened(0.15) if not up.call(col - 1, row) else steel.darkened(0.2), 2.0)
	if peak > 0:
		return
	var top := slot_rect(Vector3i(0, col, peak)).grow(4)
	draw_rect(Rect2(top.position.x - 2, top.position.y - 5, top.size.x + 4, 7), steel.lightened(0.15))
	for i in 5:
		draw_rect(Rect2(top.position.x + 2 + i * (top.size.x - 16) / 4.0, top.position.y - 12, 12, 8), steel.lightened(0.08))
	draw_rect(Rect2(top.position.x - 3, horizon, top.size.x + 6, 7), steel.darkened(0.35))
	var mid := top.get_center().x
	if col == 2:
		draw_line(Vector2(mid, top.position.y - 6), Vector2(mid, top.position.y - 56), steel.lightened(0.35), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(mid, top.position.y - 56), Vector2(mid + 34, top.position.y - 49), Vector2(mid, top.position.y - 34)]), colour)
	elif col % 3 == 0:
		draw_line(Vector2(mid, top.position.y - 6), Vector2(mid, top.position.y - 26), steel.lightened(0.25), 2.0)
		draw_circle(Vector2(mid, top.position.y - 27), 2.0, Color(1.0, 0.45, 0.35))


func _draw_space() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.03, 0.05))
	var dice := _dice("stars")
	for i in 260:
		draw_circle(Vector2(dice.randf() * size.x, dice.randf() * size.y), dice.randf_range(0.4, 1.3), Color(0.85, 0.9, 1.0, dice.randf_range(0.15, 0.75)))
	for i in hq.sections.size():
		var s := hq.sections[i]
		var first := slot_rect(Vector3i(i, 0, 0))
		var last := slot_rect(Vector3i(i, s["cols"] - 1, s["rows"] - 1))
		var body := first.merge(last).grow(12)
		var here: bool = s["arrives"] == 0
		var steel := Color(0.2, 0.22, 0.27) if i == 0 else Color(0.21, 0.2, 0.2)
		if not here:
			steel.a = 0.35
		if i > 0 and here:
			# The trunk that ties it to the hull above.
			var above := slot_rect(Vector3i(i - 1, 0, hq.sections[i - 1]["rows"] - 1)).end.y + 12
			for x: float in [size.x / 2.0 - 90, size.x / 2.0 + 60]:
				draw_rect(Rect2(x, above, 30, body.position.y - above), steel.darkened(0.25))
				var y := above + 5
				while y < body.position.y - 3:
					draw_line(Vector2(x, y), Vector2(x + 30, y), steel.lightened(0.1), 2.0)
					y += 8
		var mid := body.get_center().y
		var r := body.end.x
		var l := body.position.x
		# Engines behind, the bow ahead.
		for k in 3:
			var ey := lerpf(body.position.y + 26, body.end.y - 26, k / 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(l, ey - 12), Vector2(l - 26, ey - 17), Vector2(l - 26, ey + 17), Vector2(l, ey + 12)]), steel.darkened(0.3))
			if here:
				draw_circle(Vector2(l - 27, ey), 8, Color(0.45, 0.7, 1.0, 0.35))
				draw_circle(Vector2(l - 27, ey), 4, Color(0.8, 0.9, 1.0, 0.9))
		draw_colored_polygon(PackedVector2Array([Vector2(l, body.position.y + 8), Vector2(l + 8, body.position.y), Vector2(r, body.position.y),
			Vector2(r + 46, mid - 14), Vector2(r + 54, mid), Vector2(r + 46, mid + 14), Vector2(r, body.end.y), Vector2(l + 8, body.end.y), Vector2(l, body.end.y - 8)]), steel)
		draw_line(Vector2(l + 8, body.position.y + 1), Vector2(r, body.position.y + 1), steel.lightened(0.25), 2.0)
		draw_line(Vector2(r, body.position.y + 1), Vector2(r + 46, mid - 14), steel.lightened(0.25), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(r + 4, mid - 26), Vector2(r + 40, mid - 9), Vector2(r + 40, mid + 9), Vector2(r + 4, mid + 26)]), Color(colour, steel.a))
		if i == 0:
			draw_rect(Rect2(l + 60, body.position.y - 18, 150, 18), steel.darkened(0.1))
			draw_rect(Rect2(l + 84, body.position.y - 32, 70, 14), steel)
			for k in 8:
				draw_rect(Rect2(l + 70 + k * 17, body.position.y - 12, 8, 4), Color(1.0, 0.85, 0.5, 0.85))
		var title := String(s["name"])
		if not here:
			title += " · docks in %d mo" % s["arrives"]
		draw_string(UiKit.DISPLAY, Vector2(r - 230, body.position.y - 7), title, HORIZONTAL_ALIGNMENT_RIGHT, 230, 17, UiKit.BRASS)


func _draw_slot(at: Vector3i, s: Dictionary) -> void:
	var r := slot_rect(at)
	var here: bool = hq.sections[at.x]["arrives"] == 0
	if s["state"] == Hq.SOLID:
		_draw_solid(at, r, here)
	elif s["state"] == Hq.OPEN:
		_draw_empty(r, here)
	else:
		_draw_room(at, r, s)
	if s["work"] != "":
		_draw_work(r, s, hq.place(at.z))


func _draw_solid(at: Vector3i, r: Rect2, here: bool) -> void:
	var dice := _dice([at, world.id])
	if hq.is_fleet:
		# A wrecked compartment, dark and torn.
		draw_rect(r, Color(0.07, 0.07, 0.08, 1.0 if here else 0.5))
		for i in 5:
			var a := r.position + Vector2(dice.randf(), dice.randf()) * r.size
			var b := (a + Vector2(dice.randf_range(-46, 46), dice.randf_range(-34, 34))).clamp(r.position, r.end)
			draw_line(a, b, Color(0.22, 0.2, 0.19, 0.9), dice.randf_range(2.0, 5.0))
		for i in 4:
			draw_circle(r.position + Vector2(dice.randf(), dice.randf()) * r.size, dice.randf_range(1.0, 2.0), Color(0.9, 0.5, 0.2, 0.5))
		draw_rect(r, Color(0.3, 0.28, 0.27, 0.5), false, 1.0)
	if here and hq.within_reach(at.x, at.y, at.z):
		# It can be opened up from here.
		var dash := Color(1, 1, 1, 0.28)
		for edge in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end],
				[r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]:
			draw_dashed_line(edge[0], edge[1], dash, 1.5, 7.0)
		if at == _hovered:
			_caption(r, {Hq.WRECK: "Clear the wreckage", Hq.ROCK: "Dig out", Hq.LAND: "Build outwards", Hq.AIR: "Build upwards"}[hq.place(at.z)])


func _draw_empty(r: Rect2, here: bool) -> void:
	draw_rect(r, Color(0.085, 0.095, 0.12, 1.0 if here else 0.5))
	draw_rect(Rect2(r.position.x, r.end.y - 9, r.size.x, 9), Color(0.15, 0.16, 0.19))
	draw_rect(r, Color(0.32, 0.35, 0.42, 0.7), false, 1.0)
	var c := r.get_center() - Vector2(0, 5)
	var plus := Color(UiKit.BRASS, 0.5)
	draw_line(c - Vector2(9, 0), c + Vector2(9, 0), plus, 2.0)
	draw_line(c - Vector2(0, 9), c + Vector2(0, 9), plus, 2.0)


func _draw_room(at: Vector3i, r: Rect2, s: Dictionary) -> void:
	var tint: Color = TINTS[s["room"]]
	for i in 10:
		var band := Rect2(r.position.x, r.position.y + i * r.size.y / 10.0, r.size.x, r.size.y / 10.0 + 0.5)
		draw_rect(band, tint.lerp(tint.darkened(0.6), i / 10.0))
	# Pillars, a lamp and the floor.
	for x: float in [0.0, r.size.x - 5.0]:
		draw_rect(Rect2(r.position.x + x, r.position.y, 5, r.size.y), tint.darkened(0.55))
	for x: float in [0.25, 0.75]:
		draw_rect(Rect2(r.position.x + r.size.x * x - 9, r.position.y + 2, 18, 3), Color(1.0, 0.95, 0.8, 0.85))
	draw_rect(Rect2(r.position.x, r.end.y - 9, r.size.x, 9), tint.darkened(0.7))
	draw_set_transform(Vector2(r.position.x, r.end.y - 9))
	_furnish(s["room"], s["level"], tint)
	draw_set_transform(Vector2.ZERO)
	draw_rect(r, tint.lightened(0.25), false, 1.0)
	for i in s["level"]:
		draw_circle(Vector2(r.end.x - 11 - i * 8, r.end.y - 4.5), 2.6, UiKit.BRASS)
	_caption(r, Hq.ROOMS[s["room"]]["name"])
	# A lit seam where a neighbour helps.
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n := hq.slot(at.x, at.y + d.x, at.z + d.y)
		if not n.is_empty() and n["state"] == Hq.ROOM and Hq.ROOMS[s["room"]]["beside"].has(n["room"]):
			var edge := r.get_center() + Vector2(d) * (r.size + Vector2(GAP, GAP)) / 2.0
			draw_circle(edge, 5.0, Color(UiKit.GOOD, 0.35))
			draw_circle(edge, 3.0, UiKit.GOOD)


func _caption(r: Rect2, text: String) -> void:
	draw_string_outline(UiKit.BOLD, Vector2(r.position.x + 3, r.position.y + 21), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 6, 13, 5, Color(0, 0, 0, 0.75))
	draw_string(UiKit.BOLD, Vector2(r.position.x + 3, r.position.y + 21), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 6, 13, UiKit.TEXT)


func _draw_work(r: Rect2, s: Dictionary, place: String) -> void:
	if s["level"] == 0:
		# Scaffolding.
		var c := Color(0.75, 0.6, 0.3, 0.55)
		for i in 4:
			var x := r.position.x + 12 + i * (r.size.x - 24) / 3.0
			draw_line(Vector2(x, r.position.y + 28), Vector2(x, r.end.y - 9), c, 2.0)
		for y: float in [30.0, 50.0]:
			draw_line(r.position + Vector2(12, y), Vector2(r.end.x - 12, r.position.y + y), c, 2.0)
		_caption(r, {Hq.WRECK: "Clearing", Hq.ROCK: "Digging", Hq.LAND: "Building", Hq.AIR: "Building"}[place] if s["work"] == Hq.SOLID else String(Hq.ROOMS[s["work"]]["name"]))
	var bar := Rect2(r.position.x + 8, r.end.y - 21, r.size.x - 16, 15)
	draw_rect(bar, Color(0.03, 0.04, 0.06, 0.9))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 - s["months"] / float(maxi(1, s["whole"]))), bar.size.y)), Color(UiKit.BRASS, 0.7))
	draw_string(UiKit.BODY, bar.position + Vector2(0, 12), "%d mo left" % s["months"], HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 12, UiKit.TEXT)


## A warrior standing at x, feet on the floor.
func _figure(x: float, c: Color, tall := 21.0) -> void:
	draw_rect(Rect2(x - 3, -tall * 0.45, 2.5, tall * 0.45), c.darkened(0.35))
	draw_rect(Rect2(x + 0.5, -tall * 0.45, 2.5, tall * 0.45), c.darkened(0.35))
	draw_rect(Rect2(x - 4.5, -tall * 0.84, 9, tall * 0.42), c)
	draw_circle(Vector2(x, -tall * 0.92), 2.9, c.lightened(0.25))


## What stands in a room, drawn from the middle of its floor line at y = 0.
func _furnish(room: String, level: int, tint: Color) -> void:
	var w := CELL.x
	var dark := tint.darkened(0.5)
	var light := tint.lightened(0.3)
	match room:
		Hq.HALL:
			for x: float in [20.0, w - 32.0]:
				draw_colored_polygon(PackedVector2Array([Vector2(x, -48), Vector2(x + 12, -48), Vector2(x + 12, -20), Vector2(x + 6, -14), Vector2(x, -20)]), colour)
			draw_rect(Rect2(w / 2 - 22, -5, 44, 5), dark)
			draw_rect(Rect2(w / 2 - 8, -34, 16, 30), Color(UiKit.BRASS, 0.8))
			_figure(w / 2, colour.lightened(0.1), 24)
			_figure(42, colour)
			_figure(w - 42, colour)
		Hq.QUARTERS:
			for i in 4:
				var x := 12.0 + i * 25.0
				for k in 2:
					draw_rect(Rect2(x, -13 - k * 17, 20, 4), light)
					draw_rect(Rect2(x, -16 - k * 17, 20, 3), colour if (i + k) % 2 else Color(0.75, 0.75, 0.72))
				draw_line(Vector2(x, 0), Vector2(x, -36), dark, 2.0)
				draw_line(Vector2(x + 20, 0), Vector2(x + 20, -36), dark, 2.0)
		Hq.BONDING:
			for i in 3:
				var x := 24.0 + i * 35.0
				draw_circle(Vector2(x, -36), 10, Color(0.4, 0.95, 0.7, 0.12))
				draw_rect(Rect2(x - 9, -40, 18, 36), Color(0.25, 0.75, 0.55, 0.45))
				_figure(x, Color(0.75, 0.85, 0.78), 26)
				draw_rect(Rect2(x - 11, -43, 22, 4), light)
				draw_rect(Rect2(x - 11, -5, 22, 5), dark)
		Hq.VAULT:
			for i in 6:
				var x := 12.0 + i * 16.5
				for k in 2:
					draw_rect(Rect2(x, -18 - k * 21, 10, 15), Color(0.35, 0.9, 0.45, 0.35 + 0.12 * ((i + k) % 3)))
					draw_circle(Vector2(x + 5, -10 - k * 21), 3, Color(0.75, 1.0, 0.6, 0.9))
			for k in 2:
				draw_rect(Rect2(8, -3 - k * 21, w - 16, 3), light)
		Hq.TRAINING:
			draw_circle(Vector2(18, -26), 9, Color(0.8, 0.78, 0.7))
			draw_circle(Vector2(18, -26), 5, Color(0.7, 0.25, 0.2))
			draw_line(Vector2(18, -17), Vector2(18, 0), dark, 3.0)
			for i in 3:
				_figure(44 + i * 24, Color(0.62, 0.6, 0.55), 18)
				draw_line(Vector2(47 + i * 24, -11), Vector2(55 + i * 24, -17), Color(0.8, 0.82, 0.85), 1.5)
			_figure(w - 10, colour, 22)
		Hq.FORGE:
			draw_rect(Rect2(12, -38, 34, 38), dark)
			draw_circle(Vector2(29, -14), 16, Color(1.0, 0.5, 0.15, 0.2))
			draw_rect(Rect2(20, -22, 18, 18), Color(1.0, 0.55, 0.15))
			draw_rect(Rect2(24, -14, 10, 10), Color(1.0, 0.85, 0.4))
			draw_colored_polygon(PackedVector2Array([Vector2(60, -14), Vector2(86, -14), Vector2(80, -8), Vector2(78, 0), Vector2(66, 0), Vector2(65, -8)]), Color(0.3, 0.32, 0.36))
			draw_rect(Rect2(66, -17, 14, 3), Color(1.0, 0.7, 0.3))
			_figure(96, Color(0.55, 0.42, 0.32))
		Hq.SHIPYARD:
			draw_colored_polygon(PackedVector2Array([Vector2(18, -18), Vector2(26, -28), Vector2(80, -28), Vector2(102, -18), Vector2(80, -10), Vector2(24, -10)]), Color(0.42, 0.46, 0.53))
			draw_rect(Rect2(38, -34, 22, 6), Color(0.34, 0.38, 0.45))
			draw_rect(Rect2(66, -25, 12, 6), colour)
			for x: float in [30.0, 74.0]:
				draw_line(Vector2(x, 0), Vector2(x, -10), dark, 4.0)
			draw_line(Vector2(52, -46), Vector2(98, -46), light, 3.0)
			draw_line(Vector2(88, -46), Vector2(88, -28), Color(1.0, 0.85, 0.5), 1.5)
			draw_circle(Vector2(88, -25), 3, Color(1.0, 0.95, 0.7))
		Hq.INFIRMARY:
			for i in 3:
				var x := 12.0 + i * 33.0
				draw_rect(Rect2(x, -11, 26, 5), Color(0.85, 0.88, 0.88))
				draw_circle(Vector2(x + 4, -13), 3, Color(0.8, 0.65, 0.55))
				draw_line(Vector2(x + 2, 0), Vector2(x + 2, -8), dark, 2.0)
				draw_line(Vector2(x + 24, 0), Vector2(x + 24, -8), dark, 2.0)
				draw_rect(Rect2(x + 9, -38, 9, 12), Color(0.4, 0.8, 0.6, 0.6))
			_figure(w - 12, Color(0.85, 0.9, 0.88))
		Hq.COUNTING:
			for i in 7:
				draw_rect(Rect2(10 + i * 14, -44, 11, 14), Color(0.5, 0.35, 0.2).lightened(0.06 * (i % 3)))
			for i in 2:
				var x := 20.0 + i * 48.0
				draw_rect(Rect2(x, -13, 32, 4), Color(0.45, 0.32, 0.18))
				draw_line(Vector2(x + 3, 0), Vector2(x + 3, -10), dark, 2.0)
				draw_line(Vector2(x + 29, 0), Vector2(x + 29, -10), dark, 2.0)
				_figure(x + 22, Color(0.5, 0.48, 0.55), 23)
				for k in 3:
					draw_rect(Rect2(x + 4, -16 - k * 2.5, 7, 2), UiKit.BRASS)
	if level >= 3:
		# The best rooms are trimmed in the order's colours.
		draw_rect(Rect2(5, -CELL.y + 9, w - 10, 2), colour)
