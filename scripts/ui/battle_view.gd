class_name BattleView
extends Control
## Draws a Battle: terrain cells, and units in their side's colour and their
## race's shape. A squad is a cluster of small figures, with fallen figures
## shown faintly; a vehicle is one large shape with a health bar.
## Reports clicks, drags and hovers as grid cells; the screen decides what
## they mean.

signal cell_pressed(cell: Vector2i, button: int)
signal cell_dragged(cell: Vector2i, button: int)
signal cell_hovered(cell: Vector2i)

const GRID_LINE := Color(0, 0, 0, 0.25)
const MOVE_TINT := Color(0.55, 0.8, 1.0, 0.22)
const DROP_TINT := Color(1.0, 0.7, 0.3, 0.2)
const SELECT := Color(1, 1, 1)
const TARGET := Color(1.0, 0.3, 0.25)
const HEAL_TARGET := Color(0.4, 1.0, 0.5)
const TEXT := Color(0.95, 0.95, 0.95)
const NO_CELL := Vector2i(-1, -1)

var battle: Battle
var selected: BattleUnit
## Cells the selected unit can move to.
var move_cells: Dictionary = {}
## Cells the selected squad can reach by drop pod, before a siege battle.
var drop_cells: Dictionary = {}
## Unit -> attack forecast, for enemies the selected unit can attack.
var targets: Dictionary = {}
## Units the selected unit can heal.
var heal_targets: Array = []
var hover := NO_CELL

var _held_button := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)


func set_battle(b: Battle) -> void:
	if battle and battle.changed.is_connected(queue_redraw):
		battle.changed.disconnect(queue_redraw)
	battle = b
	battle.changed.connect(queue_redraw)
	clear_selection()


func clear_selection() -> void:
	selected = null
	move_cells = {}
	drop_cells = {}
	targets = {}
	heal_targets = []
	queue_redraw()


func cell_size() -> float:
	if not battle:
		return 32.0
	return maxf(8.0, floorf(minf((size.x - 20) / battle.width, (size.y - 20) / battle.height)))


func origin() -> Vector2:
	var cs := cell_size()
	return ((size - Vector2(battle.width, battle.height) * cs) / 2.0).floor()


func cell_at(pos: Vector2) -> Vector2i:
	if not battle:
		return NO_CELL
	var p := (pos - origin()) / cell_size()
	var c := Vector2i(floori(p.x), floori(p.y))
	return c if battle.in_bounds(c) else NO_CELL


func cell_rect(c: Vector2i) -> Rect2:
	var cs := cell_size()
	return Rect2(origin() + Vector2(c) * cs, Vector2(cs, cs))


func _gui_input(event: InputEvent) -> void:
	if not battle:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			_held_button = mb.button_index
			var c := cell_at(mb.position)
			if c != NO_CELL:
				cell_pressed.emit(c, mb.button_index)
		elif not mb.pressed and mb.button_index == _held_button:
			_held_button = 0
	elif event is InputEventMouseMotion:
		var c := cell_at(event.position)
		if c != hover:
			hover = c
			cell_hovered.emit(c)
			queue_redraw()
			if _held_button != 0 and c != NO_CELL:
				cell_dragged.emit(c, _held_button)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover = NO_CELL
		_held_button = 0
		cell_hovered.emit(NO_CELL)
		queue_redraw()


func _draw() -> void:
	if not battle:
		return
	var cs := cell_size()
	var font := get_theme_default_font()
	draw_rect(Rect2(origin() - Vector2(3, 3), Vector2(battle.width, battle.height) * cs + Vector2(6, 6)), Color(0, 0, 0, 0.5))
	for y in battle.height:
		for x in battle.width:
			var c := Vector2i(x, y)
			var r := cell_rect(c)
			var id := battle.terrain_at(c)
			draw_rect(r, battle.data.terrain_colour(id))
			_draw_terrain_mark(id, r)
			draw_rect(r, GRID_LINE, false, 1.0)
	for c in move_cells:
		draw_rect(cell_rect(c).grow(-1), MOVE_TINT)
	for c in drop_cells:
		draw_rect(cell_rect(c).grow(-1), DROP_TINT)
	if hover != NO_CELL:
		draw_rect(cell_rect(hover).grow(-1), Color(1, 1, 1, 0.5), false, 2.0)

	# Ghost of a large unit's footprint where it would land.
	if selected and move_cells.has(hover) and selected.size() > 1:
		draw_rect(unit_rect(selected, hover).grow(-2), Color(1, 1, 1, 0.25))

	for u in battle.units:
		_draw_unit(u, font, cs)

	if selected and battle.units.has(selected):
		draw_rect(unit_rect(selected, selected.cell).grow(-1), SELECT, false, 3.0)
	for u in heal_targets:
		draw_rect(unit_rect(u, u.cell).grow(-1), HEAL_TARGET, false, 2.0)
	for u in targets:
		var r := unit_rect(u, u.cell)
		draw_rect(r.grow(-1), TARGET, false, 2.0)
		var f: Dictionary = targets[u]
		var text := "−%d" % (f["kills"] if u.is_squad() else f["damage"])
		if f["destroys"]:
			text = "✕"
		var fs := maxi(12, int(cs * 0.32))
		var label := Rect2(r.position + Vector2(r.size.x * 0.5 - cs * 0.4, -fs - 2), Vector2(cs * 0.8, fs + 4))
		draw_rect(label, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(label.position.x, label.end.y - 4), text, HORIZONTAL_ALIGNMENT_CENTER, label.size.x, fs, Color(1, 0.55, 0.5))


func unit_rect(u: BattleUnit, anchor: Vector2i) -> Rect2:
	var cs := cell_size()
	return Rect2(origin() + Vector2(anchor) * cs, Vector2(cs, cs) * u.size())


func _draw_unit(u: BattleUnit, font: Font, cs: float) -> void:
	var r := unit_rect(u, u.cell)
	var col := battle.data.colour_of_side(u.side)
	if battle.started and battle.team_of(u) == battle.turn_team and u.is_done():
		col = col.darkened(0.45)
	var shape := battle.data.unit_shape(u.type_id)
	if not u.is_squad():
		var body := r.grow(-cs * 0.14)
		draw_shape(self, shape, body, col)
		var fs := maxi(8, int(cs * 0.42 * u.size()))
		draw_string(font, body.position + Vector2(0, body.size.y * 0.5 + fs * 0.35), u.letter(), HORIZONTAL_ALIGNMENT_CENTER, body.size.x, fs, TEXT)
		var bar := Rect2(body.position.x, body.end.y + 2, body.size.x, maxf(3.0, cs * 0.08))
		draw_rect(bar, Color(0, 0, 0, 0.7))
		var frac := float(u.hp) / u.max_hp
		bar.size.x *= frac
		draw_rect(bar, Color(0.4, 0.85, 0.4) if frac > 0.5 else (Color(0.95, 0.75, 0.25) if frac > 0.25 else Color(0.95, 0.3, 0.25)))
		return
	# A squad: a tinted plate, then one small figure per member.
	var plate := r.grow(-2)
	draw_rect(plate, Color(col, 0.22))
	draw_rect(plate, Color(col, 0.7), false, 1.0)
	var n := u.max_models()
	var cols := ceili(sqrt(float(n)))
	var rows := ceili(float(n) / cols)
	var inner := plate.grow(-cs * 0.08)
	inner.position.y += cs * 0.1
	inner.size.y -= cs * 0.1
	var step := minf(inner.size.x / cols, inner.size.y / rows)
	var pip := step * 0.72
	var start := inner.get_center() - Vector2(cols * step, rows * step) * 0.5
	var alive := u.models()
	for i in n:
		var gx := i % cols
		var gy := i / cols
		var centre := start + Vector2(gx + 0.5, gy + 0.5) * step
		var pr := Rect2(centre - Vector2(pip, pip) * 0.5, Vector2(pip, pip))
		if i < alive:
			draw_shape(self, shape, pr, col)
		else:
			draw_shape(self, shape, pr, Color(0, 0, 0, 0.25))
	var fs := maxi(8, int(cs * 0.24))
	draw_string(font, plate.position + Vector2(2, fs), u.letter(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT)
	draw_string(font, plate.position + Vector2(0, fs), str(alive), HORIZONTAL_ALIGNMENT_RIGHT, plate.size.x - 2, fs, TEXT)


## Draws a filled, outlined unit shape filling the rectangle.
static func draw_shape(ci: CanvasItem, shape: String, r: Rect2, col: Color) -> void:
	var outline := Color(0, 0, 0, 0.6)
	if shape == "square":
		ci.draw_rect(r, col)
		ci.draw_rect(r, outline, false, 1.5)
		return
	if shape == "circle":
		var c := r.get_center()
		var rad := r.size.x * 0.55
		ci.draw_circle(c, rad, col)
		ci.draw_arc(c, rad, 0, TAU, 32, outline, 1.5, true)
		return
	var pts := shape_points(shape, r)
	ci.draw_colored_polygon(pts, col)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, outline, 1.5, true)


static func shape_points(shape: String, r: Rect2) -> PackedVector2Array:
	var c := r.get_center()
	var h := r.size.x * 0.5
	match shape:
		"diamond":
			h *= 1.3
			return PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)])
		"triangle":
			h *= 1.25
			return PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, h * 0.8), c + Vector2(-h, h * 0.8)])
		"hexagon":
			h *= 1.15
			var pts := PackedVector2Array()
			for i in 6:
				pts.append(c + Vector2.from_angle(TAU * i / 6.0) * h)
			return pts
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _draw_terrain_mark(id: String, r: Rect2) -> void:
	match id:
		"rough":
			for p in [Vector2(0.25, 0.3), Vector2(0.7, 0.55), Vector2(0.35, 0.75)]:
				draw_circle(r.position + r.size * p, r.size.x * 0.06, Color(0, 0, 0, 0.25))
		"ruins":
			draw_rect(Rect2(r.position + r.size * 0.15, r.size * Vector2(0.35, 0.25)), Color(0, 0, 0, 0.3))
			draw_rect(Rect2(r.position + r.size * Vector2(0.55, 0.5), r.size * Vector2(0.3, 0.35)), Color(0, 0, 0, 0.3))
		"wall":
			draw_line(r.position, r.end, Color(1, 1, 1, 0.08), 1.0)
			draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), Color(1, 1, 1, 0.08), 1.0)
		"water":
			draw_line(r.position + r.size * Vector2(0.2, 0.45), r.position + r.size * Vector2(0.8, 0.45), Color(1, 1, 1, 0.15), 1.0)
		"spores":
			for p in [Vector2(0.2, 0.2), Vector2(0.65, 0.3), Vector2(0.4, 0.6), Vector2(0.8, 0.8), Vector2(0.15, 0.85)]:
				draw_circle(r.position + r.size * p, r.size.x * 0.05, Color(0.8, 1.0, 0.4, 0.45))
