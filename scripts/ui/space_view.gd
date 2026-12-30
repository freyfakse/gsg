class_name SpaceView
extends Control
## Draws a SpaceBattle: the sky, what floats in it, and the ships, with the
## moves and targets of the selected one. Reports clicks, hovers and the mouse
## wheel; the screen decides what they mean.

signal cell_pressed(cell: Vector2i, button: int)
signal cell_dragged(cell: Vector2i, button: int)
signal cell_hovered(cell: Vector2i)
## The wheel was turned: 1 is clockwise.
signal wheel_turned(cell: Vector2i, by: int)

const NO_CELL := Vector2i(-1, -1)
const GRID_LINE := Color(0.55, 0.65, 0.85, 0.09)
## Marks in the middle of cells the ship can go to; fields of fire fill cells.
const MOVE_TINT := Color(0.45, 0.75, 1.0, 0.6)
const JUMP_TINT := Color(0.8, 0.55, 1.0, 0.45)
const TARGET := Color(1.0, 0.3, 0.25)
## Dashed around ships that can be boarded.
const BOARD := Color(1.0, 0.82, 0.35)
## Fields of fire by the way they point.
const ARC_TINTS := {
	"bow": Color(1.0, 0.72, 0.25, 0.17), "port": Color(1.0, 0.42, 0.3, 0.15),
	"starboard": Color(0.4, 0.9, 0.55, 0.13),
}
## The field in which an anchor ship's enemies can't jump.
const ANCHOR := Color(0.45, 0.9, 0.85)
## The edge where ships can leave the battle.
const WAY_OUT := Color(0.95, 0.85, 0.5)
const PLANET_RADIUS := 0.8
const ENGINE := Color(0.55, 0.8, 1.0)
const TEXT := Color(0.95, 0.95, 0.95)

var battle: SpaceBattle
## The world the battle is fought over, if any: it fills the lower edge.
var world: World
var selected: SpaceShip
## Where the selected ship can go: SpaceBattle.reachable().
var moves: Dictionary = {}
## Vector2i -> facings the selected ship could have there, cheapest first.
var move_cells: Dictionary = {}
## Ship -> forecast, for the enemies the selected ship can fire at.
var targets: Dictionary = {}
## Ship -> chance of taking it, for those the selected ship can board.
var boardable: Dictionary = {}
## Facing it would take on the cell pointed at.
var planned_facing: int = 0
var hover := NO_CELL
var animator := SpaceAnimator.new()

var _planet: ColorRect
var _held_button := 0
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)
	var sky := ColorRect.new()
	sky.show_behind_parent = true
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/starfield.gdshader")
	sky.material = m
	add_child(sky)
	if world:
		_planet = ColorRect.new()
		_planet.show_behind_parent = true
		_planet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_planet.material = PlanetLook.make_material(world)
		_planet.material.set_shader_parameter("bloom", PlanetLook.bloom_cover(world))
		_planet.material.set_shader_parameter("radius", PLANET_RADIUS)
		_planet.material.set_shader_parameter("ringed", false)
		# Dimmed, so that ships stand out in front of it.
		_planet.material.set_shader_parameter("brightness", 0.55)
		add_child(_planet)
		resized.connect(_place_planet)
		_place_planet()
	animator.finished.connect(queue_redraw)


## Only the top of it shows. The planet fills PLANET_RADIUS of its square.
func _place_planet() -> void:
	var across := size.x * 2.4
	_planet.size = Vector2(across, across)
	_planet.position = Vector2((size.x - across) / 2.0, size.y * 0.82 - across * (1.0 - PLANET_RADIUS) / 2.0)


func _process(delta: float) -> void:
	_time += delta
	animator.advance(delta)
	queue_redraw()  # engines flicker all the time


func set_battle(b: SpaceBattle) -> void:
	battle = b
	animator.watch(b)
	clear_selection()


func clear_selection() -> void:
	selected = null
	moves = {}
	move_cells = {}
	targets = {}
	boardable = {}


## Shows where a ship can go. Facings are listed cheapest first, so the first is
## the way it would naturally arrive.
func show_moves(reachable: Dictionary) -> void:
	moves = reachable
	move_cells = {}
	var ends := reachable.keys()
	ends.sort_custom(func(a, b): return reachable[a]["cost"] < reachable[b]["cost"])
	for end: Vector3i in ends:
		var c := Vector2i(end.x, end.y)
		if not move_cells.has(c):
			move_cells[c] = []
		move_cells[c].append(end.z)
	_plan_facing()


## Turns the planned facing to the next one possible on the cell pointed at.
func turn_plan(by: int) -> void:
	var options: Array = move_cells.get(hover, [])
	for i in range(1, 8):
		var facing := posmod(planned_facing + by * i, 8)
		if options.has(facing):
			planned_facing = facing
			return


func _plan_facing() -> void:
	var options: Array = move_cells.get(hover, [])
	if options.is_empty() or selected == null:
		return
	if moves[Vector3i(hover.x, hover.y, options[0])]["jump"]:
		planned_facing = selected.facing
	else:
		planned_facing = options[0]


func cell_size() -> float:
	if not battle:
		return 32.0
	return maxf(8.0, floorf(minf((size.x - 20) / battle.width, (size.y - 20) / _rows())))


## Guns on the ground take a row of their own below the map.
func _rows() -> int:
	return battle.height + (0 if battle.batteries.is_empty() else 1)


func origin() -> Vector2:
	return ((size - Vector2(battle.width, _rows()) * cell_size()) / 2.0).floor()


func cell_at(pos: Vector2) -> Vector2i:
	if not battle:
		return NO_CELL
	var c := Vector2i(((pos - origin()) / cell_size()).floor())
	return c if battle.in_bounds(c) else NO_CELL


func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(origin() + Vector2(c) * cell_size(), Vector2.ONE * cell_size())


func _centre(cell: Vector2) -> Vector2:
	return origin() + (cell + Vector2(0.5, 0.5)) * cell_size()


func _gui_input(event: InputEvent) -> void:
	if not battle:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			if mb.button_index == _held_button:
				_held_button = 0
			return
		var c := cell_at(mb.position)
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			wheel_turned.emit(c, 1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		elif animator.is_playing():
			# Choices are hidden meanwhile, so a click only skips ahead.
			animator.finish()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and c != NO_CELL:
			_held_button = mb.button_index
			cell_pressed.emit(c, mb.button_index)
	elif event is InputEventMouseMotion:
		var c := cell_at(event.position)
		if c != hover:
			hover = c
			_plan_facing()
			cell_hovered.emit(c)
			if _held_button != 0 and c != NO_CELL:
				cell_dragged.emit(c, _held_button)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover = NO_CELL
		_held_button = 0
		cell_hovered.emit(NO_CELL)


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	if not battle:
		return
	var cs := cell_size()
	var font := get_theme_default_font()
	for x in battle.width + 1:
		draw_line(origin() + Vector2(x * cs, 0), origin() + Vector2(x * cs, battle.height * cs), GRID_LINE)
	for y in battle.height + 1:
		draw_line(origin() + Vector2(0, y * cs), origin() + Vector2(battle.width * cs, y * cs), GRID_LINE)
	if battle.can_retreat:
		_draw_way_out(cs)
	for g in battle.batteries:
		_draw_battery(g, font, cs)
	for c in battle.terrain:
		_draw_terrain(c, cs)

	var playing := animator.is_playing()
	var planning := not playing and selected and move_cells.has(hover) and Vector3i(hover.x, hover.y, planned_facing) in moves
	if not playing:
		for c in move_cells:
			var jump: bool = moves[Vector3i(c.x, c.y, move_cells[c][0])]["jump"]
			draw_circle(cell_rect(c).get_center(), cs * 0.11, JUMP_TINT if jump else MOVE_TINT, true, -1.0, true)
		if selected:
			_draw_arcs(hover if planning else selected.cell, planned_facing if planning else selected.facing)
	if hover != NO_CELL:
		draw_rect(cell_rect(hover).grow(-1), Color(1, 1, 1, 0.35), false, 1.5)
	if planning and Vector3i(hover.x, hover.y, planned_facing) != Vector3i(selected.cell.x, selected.cell.y, selected.facing):
		_draw_hull(selected, _centre(hover), planned_facing * PI / 4.0, 0.55, cs)

	for s in battle.ships:
		if s.anchor_range() > 0:
			var at := _centre(animator.place_of(s)["cell"])
			draw_circle(at, (s.anchor_range() + 0.5) * cs, Color(ANCHOR, 0.035))
			draw_arc(at, (s.anchor_range() + 0.5) * cs, _time * 0.1, _time * 0.1 + TAU, 96, Color(ANCHOR, 0.3), 1.0, true)
	for s in back_to_front():
		_draw_ship(s, font, cs)
	if playing and animator.steps[0]["kind"] == SpaceAnimator.Kind.FIRE:
		_draw_fire(font, cs)
	elif playing and animator.steps[0]["kind"] == SpaceAnimator.Kind.BOARD:
		_draw_boarding(font, cs)
	if playing:
		return
	for s in boardable:
		for i in 12:
			var turn := i * TAU / 12.0 + _time * 0.3
			draw_arc(_centre(s.cell), cs * 0.72, turn, turn + 0.3, 6, BOARD, 2.5, true)
	for s in targets:
		var at := _centre(s.cell)
		draw_arc(at, cs * 0.62, 0, TAU, 32, TARGET, 2.0, true)
		var f: Dictionary = targets[s]
		var parts := "✕" if f["destroys"] else "−%d" % (f["hull"] if f["hull"] > 0 else f["shield"])
		var fs := maxi(12, int(cs * 0.34))
		var label := Rect2(at + Vector2(-cs * 0.45, -cs * 0.62 - fs - 5), Vector2(cs * 0.9, fs + 5))
		draw_rect(label, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(label.position.x, label.end.y - 5), parts, HORIZONTAL_ALIGNMENT_CENTER, label.size.x, fs,
			Color(1, 0.55, 0.5) if f["hull"] > 0 else SpaceEffects.SHIELD)


## Ships in the order they are drawn: the biggest first, so that they never hide
## a small one next to them.
func back_to_front() -> Array[SpaceShip]:
	var out := battle.ships + animator.ghosts
	out.sort_custom(func(a, b): return a.length() > b.length() if a.length() != b.length() else a.id < b.id)
	return out


## Marks the edge where ships can leave, with chevrons drifting outwards.
func _draw_way_out(cs: float) -> void:
	draw_rect(Rect2(origin(), Vector2(cs, battle.height * cs)), Color(WAY_OUT, 0.07))
	for y in range(1, battle.height, 3):
		for i in 2:
			var p := _centre(Vector2(0.2 - i * 0.3 - fposmod(_time * 0.25, 0.3), y))
			draw_polyline(PackedVector2Array([p + Vector2(cs * 0.12, -cs * 0.18), p, p + Vector2(cs * 0.12, cs * 0.18)]), Color(WAY_OUT, 0.45), 2.0, true)


## A gun of the Levy on the ground: a turret in a ring of earth.
func _draw_battery(g: SpaceShip, font: Font, cs: float) -> void:
	var at := _centre(g.cell)
	var colour := SpaceData.colour_of_side("levy")
	draw_circle(at, cs * 0.34, Color(0.08, 0.08, 0.09, 0.85), true, -1.0, true)
	draw_arc(at, cs * 0.34, 0, TAU, 32, colour.darkened(0.2), 2.0, true)
	for side in [-1, 1]:
		var barrel := at + Vector2(side * cs * 0.08, 0)
		draw_line(barrel, barrel - Vector2(0, cs * 0.46), colour.lightened(0.25), maxf(2.0, cs * 0.07), true)
	draw_circle(at, cs * 0.19, colour, true, -1.0, true)
	draw_string(font, at + Vector2(cs * 0.45, cs * 0.12), g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)


## Whether to darken a ship because it has nothing left to do this turn. One
## whose move or shot is still being shown isn't there yet.
func _is_spent(s: SpaceShip) -> bool:
	if not battle.started or s.team != battle.turn_team or not s.is_alive() or animator.steps.any(func(step): return step["ship"] == s):
		return false
	if battle.winner() != "":
		# The last shot is still in the air: leave the others as they were.
		return animator.is_playing() and (s.has_moved or s.has_fired or s.has_boarded)
	return battle.is_done(s)


## Whether a weapon can still fire this turn or, for a ship waiting for its
## turn, will be able to in the next.
func _is_loaded(s: SpaceShip, w: Dictionary) -> bool:
	return s.reloading[s.weapons.find(w)] <= (0 if s.team == battle.turn_team else 1)


## Tints the cells each loaded weapon with an arc of its own bears on.
## All-round weapons get a ring.
func _draw_arcs(from: Vector2i, facing: int) -> void:
	for arc in ARC_TINTS:
		var mounts := selected.weapons.filter(func(w): return w["arc"] == arc and _is_loaded(selected, w))
		if mounts.is_empty():
			continue
		for y in battle.height:
			for x in battle.width:
				var c := Vector2i(x, y)
				if mounts.any(func(w): return battle.weapon_reaches(w, from, facing, c)):
					draw_rect(cell_rect(c), ARC_TINTS[arc])
	for w in selected.weapons:
		if w["arc"] == "all" and _is_loaded(selected, w):
			draw_arc(_centre(from), (w["range"] + 0.5) * cell_size(), 0, TAU, 64, Color(1, 1, 1, 0.28), 1.2, true)


func _draw_ship(s: SpaceShip, font: Font, cs: float) -> void:
	var place := animator.place_of(s)
	var at := _centre(place["cell"])
	var hull := animator.hull_of(s)
	var shield := animator.shield_of(s)
	var alpha: float = place["alpha"]
	var done := _is_spent(s)
	if s == selected and s.is_alive():
		draw_arc(at, cs * 0.56, 0, TAU, 32, Color.WHITE, 2.0, true)
	else:
		# Red under every enemy, whatever colours it flies.
		var shown := animator.allegiance_of(s)
		var hostile: bool = shown[1] == Battle.TEAM_ENEMY
		draw_circle(at, cs * 0.46, Color(CombatData.load_default().colour_of_side("enemy") if hostile else SpaceData.ground_colour_of_side(shown[0]), (0.2 if hostile else 0.13) * alpha))
	_draw_hull(s, at, place["angle"], alpha, cs, Color(0.5, 0.5, 0.55) if done else Color.WHITE)
	if hull <= s.max_hull() * battle.data.rule("crippled_at"):
		for i in 5:
			var rise := fposmod(_time * 0.5 + i * 0.2, 1.0)
			draw_circle(at + Vector2(sin(i * 2.1) * 0.15 + rise * 0.2, -rise * 0.5) * cs, cs * (0.05 + 0.1 * rise), Color(0.35, 0.3, 0.28, 0.5 * (1.0 - rise)))
			draw_circle(at + Vector2(sin(i * 2.1) * 0.15, 0.0) * cs, cs * 0.05, Color(1.0, 0.5, 0.15, 0.5 + 0.5 * sin(_time * 9.0 + i)))
	# Hull and shields under the ship.
	var wide := cs * 0.8
	var bar := Rect2(at + Vector2(-wide / 2.0, cs * 0.4), Vector2(wide, maxf(3.0, cs * 0.08)))
	draw_rect(bar.grow(1), Color(0, 0, 0, 0.75 * alpha))
	var share := clampf(float(hull) / s.max_hull(), 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(wide * share, bar.size.y)),
		Color(0.4, 0.85, 0.4, alpha) if share > 0.5 else (Color(0.95, 0.75, 0.25, alpha) if share > 0.34 else Color(0.95, 0.3, 0.25, alpha)))
	if s.max_shield() > 0:
		draw_rect(Rect2(bar.position - Vector2(0, bar.size.y + 1), Vector2(wide * shield / s.max_shield(), bar.size.y)), Color(SpaceEffects.SHIELD, alpha))
	if s == selected or s.cell == hover:
		draw_string(font, at + Vector2(-cs * 2.0, cs * 0.5 + 18), s.name, HORIZONTAL_ALIGNMENT_CENTER, cs * 4.0, 12, TEXT)


func _draw_hull(s: SpaceShip, at: Vector2, angle: float, alpha: float, cs: float, shade := Color.WHITE) -> void:
	var length := s.length() * cs
	var f := Vector2.from_angle(angle)
	if s.race() != "Bloom":
		draw_circle(at - f * length * 0.48, cs * (0.09 + 0.02 * sin(_time * 15.0 + s.id * 2.0)), Color(ENGINE, 0.8 * alpha))
	# Drawn at twice the size, since turning it blurs it.
	var tex := Sprites.ship(s.type_id, roundi(length), SpaceData.colour_of_side(animator.allegiance_of(s)[0]))
	draw_set_transform(at, angle, Vector2(0.5, 0.5))
	draw_texture(tex, -tex.get_size() / 2.0, Color(shade, alpha))
	draw_set_transform(Vector2.ZERO)


func _draw_fire(font: Font, cs: float) -> void:
	var step: Dictionary = animator.steps[0]
	var s: SpaceShip = step["ship"]
	var target: SpaceShip = step["target"]
	var from := animator.place_of(s)
	var a := _centre(from["cell"])
	var b := _centre(animator.place_of(target)["cell"])
	var tint := Color.TRANSPARENT
	if s.flag() in ["order", "oathbreakers"]:
		tint = SpaceEffects.LANCE if step["weapon"]["effect"] == "beam" else SpaceData.colour_of_side(s.flag())
	SpaceEffects.draw_fire(self, step["weapon"], a, b, from["angle"], s.length() * cs, tint, animator.progress(), cs)
	SpaceEffects.draw_hit(self, step["hit"], a, b, target.length() * cs * 0.55, font, animator.progress(), cs)


func _draw_boarding(font: Font, cs: float) -> void:
	var step: Dictionary = animator.steps[0]
	var a := _centre(animator.place_of(step["ship"])["cell"])
	var b := _centre(animator.place_of(step["target"])["cell"])
	SpaceEffects.draw_boarders(self, a, b, SpaceData.colour_of_side(step["ship"].flag()), animator.progress(), cs)
	if animator.progress() > SpaceEffects.IMPACT:
		var fs := maxi(14, int(cs * 0.42))
		var at := b + Vector2(-cs * 2.0, -cs * 0.7)
		var text: String = "Taken!" if step["won"] else "Fought off"
		if step["won"] and not step["target"].can_be_taken():
			text = "Destroyed!"
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, cs * 4.0, fs, 6, Color.BLACK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, cs * 4.0, fs, BOARD if step["won"] else Color(0.8, 0.82, 0.86))


func _draw_terrain(c: Vector2i, cs: float) -> void:
	var at := _centre(c)
	var salt := absi(hash(c))
	match battle.terrain[c]:
		"asteroids":
			for i in 6:
				var r := RandomNumberGenerator.new()
				r.seed = salt + i * 977
				var p := at + Vector2(r.randf_range(-0.42, 0.42), r.randf_range(-0.42, 0.42)) * cs
				_draw_rock(p, cs * r.randf_range(0.06, 0.17), salt + i, Color(0.36, 0.33, 0.31))
		"nebula":
			for i in 3:
				var p := at + Vector2.from_angle(salt % 100 + i * 2.1) * cs * 0.25
				for ring in 4:
					draw_circle(p, cs * (0.75 - ring * 0.15), Color(0.55, 0.3, 0.65, 0.045))
		"planetoid":
			_draw_rock(at, cs * 0.5, salt, Color(0.44, 0.41, 0.4))
			for i in 4:
				var p := at + Vector2.from_angle(salt % 7 + i * 1.9) * cs * 0.24
				draw_circle(p, cs * (0.05 + 0.02 * i), Color(0.24, 0.22, 0.22))


## A lumpy rock lit from the upper left.
func _draw_rock(at: Vector2, radius: float, salt: int, colour: Color) -> void:
	var points := PackedVector2Array()
	var lit := PackedVector2Array()
	for i in 11:
		var bump := 0.82 + 0.18 * fposmod(sin((salt % 1000 + i) * 12.99) * 437.58, 1.0)
		var p := Vector2.from_angle(TAU * i / 11.0) * radius * bump
		points.append(at + p)
		lit.append(at + p * 0.74 - Vector2(radius, radius) * 0.14)
	draw_colored_polygon(points, colour.darkened(0.45))
	draw_colored_polygon(lit, colour)
