class_name BattleView
extends Control
## Draws a Battle: the ground (shaders/battlefield.gdshader), walls, ruins and
## rocks on it, and units as groups of figures in their side's colour (see
## Sprites). Fallen figures leave a dark mark where they stood.
## Reports clicks, drags and hovers as grid cells; the screen decides what
## they mean.

signal cell_pressed(cell: Vector2i, button: int)
signal cell_dragged(cell: Vector2i, button: int)
signal cell_hovered(cell: Vector2i)

const GRID_LINE := Color(0, 0, 0, 0.16)
const MOVE_TINT := Color(0.55, 0.8, 1.0, 0.22)
const DROP_TINT := Color(1.0, 0.7, 0.3, 0.2)
const RANGE_LINE := Color(1.0, 0.72, 0.25, 0.9)
## Laid over cells in range that the weapon has no clear shot at.
const UNSEEN_TINT := Color(0.0, 0.0, 0.0, 0.32)
## Strip under a unit that has moved but can still act: with somebody in reach,
## and with nobody.
const READY := Color(1.0, 0.74, 0.2)
const READY_IDLE := Color(0.66, 0.67, 0.7)
const STRIP := Color(0.05, 0.05, 0.07, 0.78)
const SELECT := Color(1, 1, 1)
const TARGET := Color(1.0, 0.3, 0.25)
const HEAL_TARGET := Color(0.4, 1.0, 0.5)
const TEXT := Color(0.95, 0.95, 0.95)
const NO_CELL := Vector2i(-1, -1)
const GROUND_SHADER := preload("res://shaders/battlefield.gdshader")
## Terrain id -> index the ground shader knows it by. Others are open ground.
const GROUND_KINDS := {"rough": 1, "ruins": 2, "wall": 2, "water": 3, "spores": 4}
## How high flyers hover, in cells.
const FLYER_LIFT := 0.28
## Drawings to pick from for terrain with something standing on it.
const PROPS := {"ruins": ["ruins_0", "ruins_1", "ruins_2"], "rough": ["rough_0", "rough_1"], "machinery": ["machinery_0", "machinery_1"]}

var battle: Battle
## Colours of walls, seen from above and from the side.
var wall_top := Color(0.44, 0.45, 0.48)
var wall_face := Color(0.23, 0.24, 0.27)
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
var animator := BattleAnimator.new()

var _held_button := 0
## Unit -> Battle.has_use_for_action(), until the battle changes.
var _useful: Dictionary = {}
var _ground: ColorRect
var _ground_cells: PackedByteArray


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)
	_ground = ColorRect.new()
	_ground.show_behind_parent = true
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.material = ShaderMaterial.new()
	(_ground.material as ShaderMaterial).shader = GROUND_SHADER
	add_child(_ground)
	animator.finished.connect(queue_redraw)


func _process(delta: float) -> void:
	if animator.is_playing():
		animator.advance(delta)
		queue_redraw()


## Colours the open ground, for battles on a particular world.
func set_ground_colours(ground: Color, patches: Color) -> void:
	var m := _ground.material as ShaderMaterial
	m.set_shader_parameter("col_ground", ground)
	m.set_shader_parameter("col_patch", patches)


func set_battle(b: Battle) -> void:
	if battle and battle.changed.is_connected(_on_battle_changed):
		battle.changed.disconnect(_on_battle_changed)
	battle = b
	battle.changed.connect(_on_battle_changed)
	_useful.clear()
	animator.watch(battle)
	_ground_cells.clear()
	clear_selection()


func _on_battle_changed() -> void:
	_useful.clear()
	queue_redraw()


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
		if mb.pressed and animator.is_playing():
			# Choices are hidden meanwhile, so a click only skips ahead.
			animator.finish()
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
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
	_update_ground(cs)
	draw_rect(Rect2(origin(), Vector2(battle.width, battle.height) * cs).grow(2), Color(0, 0, 0, 0.8), false, 4.0)
	for y in battle.height:
		for x in battle.width:
			draw_rect(cell_rect(Vector2i(x, y)), GRID_LINE, false, 1.0)
	for y in battle.height:
		for x in battle.width:
			_draw_prop(Vector2i(x, y))
	var playing := animator.is_playing()
	if not playing:
		for c in move_cells:
			draw_rect(cell_rect(c).grow(-1), MOVE_TINT)
		for c in drop_cells:
			draw_rect(cell_rect(c).grow(-1), DROP_TINT)
		if selected and battle.units.has(selected):
			# Pointing at a cell it can go to shows its reach from there.
			var from := hover if move_cells.has(hover) or (drop_cells.has(hover) and not battle.started) else selected.cell
			_draw_range(battle.cells_in_range(selected, from), cs)
	if hover != NO_CELL:
		draw_rect(cell_rect(hover).grow(-1), Color(1, 1, 1, 0.5), false, 2.0)

	# Ghost of a large unit's footprint where it would land.
	if not playing and selected and move_cells.has(hover) and selected.size() > 1:
		draw_rect(unit_rect(selected, hover).grow(-2), Color(1, 1, 1, 0.25))

	# From the back of the field to the front, so nearer figures overlap, and
	# flyers over everyone.
	var order := battle.units + animator.ghosts
	order.sort_custom(func(a, b):
		if a.is_flyer() != b.is_flyer():
			return b.is_flyer()
		return animator.cell_of(a).y + a.size() < animator.cell_of(b).y + b.size())
	for u in order:
		_draw_unit(u, font, cs)
	if playing:
		_draw_effects(cs)

	if selected and battle.units.has(selected):
		draw_rect(shown_rect(selected).grow(-1), SELECT, false, 3.0)
	if playing:
		return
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


## Outlines the cells a weapon reaches and darkens those it has no clear shot at.
func _draw_range(cells: Dictionary, cs: float) -> void:
	for c: Vector2i in cells:
		var r := cell_rect(c)
		if not cells[c]:
			draw_rect(r, UNSEEN_TINT)
		var a := r.position
		var b := r.end
		if not cells.has(c + Vector2i.UP):
			draw_line(a, Vector2(b.x, a.y), RANGE_LINE, 2.0)
		if not cells.has(c + Vector2i.DOWN):
			draw_line(Vector2(a.x, b.y), b, RANGE_LINE, 2.0)
		if not cells.has(c + Vector2i.LEFT):
			draw_line(a, Vector2(a.x, b.y), RANGE_LINE, 2.0)
		if not cells.has(c + Vector2i.RIGHT):
			draw_line(Vector2(b.x, a.y), b, RANGE_LINE, 2.0)


func unit_rect(u: BattleUnit, anchor: Vector2i) -> Rect2:
	var cs := cell_size()
	return Rect2(origin() + Vector2(anchor) * cs, Vector2(cs, cs) * u.size())


## Where the unit is drawn, which lags behind the rules while it animates.
func shown_rect(u: BattleUnit) -> Rect2:
	var cs := cell_size()
	var r := Rect2(origin() + animator.cell_of(u) * cs, Vector2(cs, cs) * u.size())
	var step := animator.step_of(u)
	if step.is_empty() or step["kind"] == BattleAnimator.Kind.MOVE or step["kind"] == BattleAnimator.Kind.HEAL:
		return r
	var t := animator.progress()
	if step["unit"] == u and step["kind"] == BattleAnimator.Kind.MELEE:
		# Charge into the enemy and fall back.
		var to := unit_centre(step["target"]) - unit_centre(u)
		r.position += to.normalized() * cs * 0.45 * sin(t * PI)
	elif step["unit"] != u and t > 0.3 and t < 0.8:
		r.position.x += sin(t * 70.0) * cs * 0.03
	return r


## How far above its shadow a flyer hovers.
func lift(u: BattleUnit) -> float:
	return cell_size() * FLYER_LIFT if u.is_flyer() else 0.0


## Where shots at and from the unit go.
func _aim_rect(u: BattleUnit) -> Rect2:
	var r := shown_rect(u)
	r.position.y -= lift(u)
	if u.is_flyer() and u.max_models() == 1:
		# One craft fills only the middle of its ground.
		r = r.grow_individual(0, -r.size.y * 0.3, 0, -r.size.y * 0.3)
	return r


func unit_centre(u: BattleUnit) -> Vector2:
	return origin() + (animator.cell_of(u) + Vector2.ONE * u.size() * 0.5) * cell_size()


func _draw_effects(cs: float) -> void:
	var step: Dictionary = animator.steps[0]
	var u: BattleUnit = step["unit"]
	var t := animator.progress()
	match step["kind"]:
		BattleAnimator.Kind.SHOT:
			BattleEffects.draw_shot(self, u, u.models_at(animator.hp_of(u)), _aim_rect(u), _aim_rect(step["target"]), t, cs)
		BattleAnimator.Kind.MELEE:
			BattleEffects.draw_blows(self, shown_rect(step["target"]), t, cs)
		BattleAnimator.Kind.HEAL:
			BattleEffects.draw_healing(self, shown_rect(step["target"]), t, cs)


func _draw_unit(u: BattleUnit, font: Font, cs: float) -> void:
	var r := shown_rect(u)
	var col := battle.data.colour_of_side(u.side)
	var done := battle.started and battle.team_of(u) == battle.turn_team and u.is_done() and not animator.has_steps_left(u)
	var shade := Color(0.5, 0.5, 0.52) if done else Color.WHITE

	# The unit's ground, so sides can be told apart at a glance.
	var plate := r.grow(-2)
	var ground := battle.data.ground_colour_of_side(u.side)
	draw_rect(plate, Color(ground * shade, 0.24))
	draw_rect(plate, Color(ground * shade, 0.75), false, 1.0)

	var badge_font := maxi(8, int(cs * 0.23))
	var badge_height := badge_font + 2.0
	var area := Rect2(plate.position, plate.size - Vector2(0, badge_height * 0.7)).grow_individual(-cs * 0.03, 0, -cs * 0.03, 0)
	# A pair of flyers goes one behind the other.
	var cols := 1 if u.is_flyer() and u.max_models() == 2 else ceili(sqrt(float(u.max_models())))
	var ranks := ceili(float(u.max_models()) / cols)
	var room := area.size.x / cols
	# Figures stand taller than the gap between ranks, and neighbours may
	# overlap a little without hiding each other. Vehicles need clear space.
	var height := area.size.y / (1.0 + (ranks - 1) * (0.42 if u.size() == 1 else 0.85))
	var most := room * (1.7 if u.size() == 1 and not u.is_flyer() else 1.0)
	if u.is_flyer() and u.max_models() == 1:
		most *= 1.2  # a lone craft's wing may reach past its ground
	var drawn := Sprites.unit(u.type_id, roundi(height), col)
	if drawn and drawn.get_width() > most:
		height *= most / drawn.get_width()
	var rank_step := (area.size.y - height) / maxi(1, ranks - 1)
	var facing_left := animator.facing_left(u)
	var step := animator.step_of(u)
	var t := animator.progress()
	var hp := animator.hp_of(u)
	var alive := u.models_at(hp)
	var standing := alive  # those who will still be standing after this step
	if step.get("target") == u:
		standing = mini(alive, u.models_at(step["hp_to"]))
		if t > 0.7:
			hp = step["hp_to"]
	var walking: bool = step.get("kind") == BattleAnimator.Kind.MOVE and not u.has_trait("vehicle")
	for i in u.max_models():
		var rank := i / cols
		# A last rank that isn't full stands in the middle.
		var in_rank := mini(cols, u.max_models() - rank * cols)
		var x := (i % cols) + 0.5 + (cols - in_rank) * 0.5
		# Every other rank stands in the gaps of the one before.
		if ranks > 2 and in_rank == cols:
			x += 0.2 if rank % 2 == 0 else -0.2
		# A lone rank that is lower than its ground stands in the middle of it.
		var feet := area.position + Vector2(x * room, height + (rank if ranks > 1 else 0.5) * rank_step)
		var fall := 0.0
		if i >= standing and i < alive:
			# Figures fall one after another once hits start landing.
			var order := float(i - standing) / (alive - standing)
			fall = clampf((t - BattleEffects.IMPACT - order * 0.3) / 0.22, 0.0, 1.0)
		if i < alive and fall < 1.0:
			if walking:
				feet.y -= absf(sin(animator.time * 14.0 + i * 1.7)) * height * 0.12
			_draw_figure(u, i, feet, height, col, facing_left, Color(shade, 1.0 - fall * 0.5), fall)
		else:
			draw_set_transform(feet - Vector2(0, height * 0.1), 0.0, Vector2(1.0, 0.4))
			draw_circle(Vector2.ZERO, minf(room, height) * 0.34, Color(0.1, 0.03, 0.02, 0.5))
			draw_set_transform(Vector2.ZERO)

	if u.fleeing:
		_draw_white_flag(plate, cs)
	_draw_badge(u, hp, plate, font, badge_font, badge_height, ground * shade, strip_colour(u))


func _draw_figure(u: BattleUnit, index: int, feet: Vector2, height: float, col: Color, facing_left: bool, shade: Color, fall := 0.0) -> void:
	# The Captain leads a retinue of ordinary warriors.
	var type := "line" if u.type_id == "captain" and index > 0 else u.type_id
	var tex := Sprites.unit(type, roundi(height), col, facing_left)
	if index == 0 and u.specialist_id != "":
		# An attached specialist stands out, if somebody has drawn one.
		var expert := Sprites.unit(u.specialist_id, roundi(height), col, facing_left)
		tex = expert if expert else tex
	if tex == null:
		var side := height * 0.6
		draw_shape(self, battle.data.unit_shape(u.type_id), Rect2(feet - Vector2(side * 0.5, side), Vector2(side, side)), col * shade)
		return
	draw_set_transform(feet, 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, tex.get_width() * 0.36, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO)
	if u.is_flyer():
		# Shot down, it drops to the ground.
		feet.y -= (lift(u) + sin(animator.time * 5.0 + index * 1.9) * height * 0.05) * (1.0 - fall)
	var offset := Vector2(tex.get_width() * 0.5, tex.get_height() - 1)
	if fall > 0.0:
		# Topple over backwards.
		draw_set_transform(feet, fall * PI * (0.5 if facing_left else -0.5))
		draw_texture(tex, -offset, shade)
		draw_set_transform(Vector2.ZERO)
	else:
		draw_texture(tex, (feet - offset).round(), shade)


## Marks a squad whose nerve has broken.
func _draw_white_flag(plate: Rect2, cs: float) -> void:
	var foot := plate.position + Vector2(plate.size.x - cs * 0.3, cs * 0.34)
	var top := foot - Vector2(0, cs * 0.5)
	var cloth := PackedVector2Array([top, top + Vector2(cs * 0.3, cs * 0.05), top + Vector2(cs * 0.24, cs * 0.13), top + Vector2(cs * 0.3, cs * 0.24), top + Vector2(0, cs * 0.2)])
	draw_line(foot, top, Color(0.1, 0.08, 0.06), maxf(2.0, cs * 0.06))
	draw_colored_polygon(cloth, Color(0.96, 0.95, 0.9))
	cloth.append(top)
	draw_polyline(cloth, Color(0.1, 0.08, 0.06), 1.0, true)


## Colour of the strip under a unit: whether it still has something to do after
## moving. It changes once the unit has been shown arriving.
func strip_colour(u: BattleUnit) -> Color:
	if not u.has_moved or u.is_done() or not battle.can_act(u) or animator.has_steps_left(u):
		return STRIP
	if not _useful.has(u):
		_useful[u] = battle.has_use_for_action(u)
	return READY if _useful[u] else READY_IDLE


## The unit's letter and either its figures left or, for a lone unit, its health.
func _draw_badge(u: BattleUnit, hp: int, plate: Rect2, font: Font, fs: int, height: float, col: Color, background: Color) -> void:
	var strip := Rect2(plate.position.x, plate.end.y - height, plate.size.x, height)
	draw_rect(strip, background)
	var on_dark := background == STRIP
	var ink := Color(0.08, 0.06, 0.04)
	var baseline := strip.end.y - height * 0.18
	draw_string(font, Vector2(strip.position.x + 2, baseline), u.letter() + (" + " + u.passenger.letter() if u.passenger else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.45) if on_dark else ink)
	if u.is_squad():
		draw_string(font, Vector2(strip.position.x, baseline), str(u.models_at(hp)), HORIZONTAL_ALIGNMENT_RIGHT, strip.size.x - 2, fs, TEXT if on_dark else ink)
		return
	var frac := float(hp) / u.max_hp
	var left := fs * (2.6 if u.passenger else 1.0) + 2
	var bar := Rect2(strip.position + Vector2(left, height * 0.35), Vector2(strip.size.x - left - 3, height * 0.3))
	bar.size.x *= frac
	draw_rect(bar, Color(0.4, 0.85, 0.4) if frac > 0.5 else (Color(0.95, 0.75, 0.25) if frac > 0.25 else Color(0.95, 0.3, 0.25)))


## Draws a filled, outlined shape filling the rectangle, for unit types that
## have no drawing in assets/units.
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


## Fits the ground under the grid and tells its shader what lies where. While
## an animation plays the ground stays as it was, so that spores don't show
## before the shot that brings them has landed.
func _update_ground(cs: float) -> void:
	_ground.position = origin()
	_ground.size = Vector2(battle.width, battle.height) * cs
	var kinds := PackedByteArray()
	for id in battle.terrain:
		kinds.append(GROUND_KINDS.get(id, 0))
	var m := _ground.material as ShaderMaterial
	var grid := Vector2(battle.width, battle.height)
	if m.get_shader_parameter("grid") == grid and (kinds == _ground_cells or (animator.is_playing() and not _ground_cells.is_empty())):
		return
	_ground_cells = kinds
	m.set_shader_parameter("grid", grid)
	m.set_shader_parameter("cells", ImageTexture.create_from_image(
		Image.create_from_data(battle.width, battle.height, false, Image.FORMAT_R8, kinds)))


func _draw_prop(c: Vector2i) -> void:
	var id := battle.terrain_at(c)
	var r := cell_rect(c)
	if id == "wall":
		_draw_wall(c, r)
	elif PROPS.has(id):
		var choices: Array = PROPS[id]
		var tex := Sprites.terrain(choices[(hash(str(c)) >> 9) % choices.size()], int(r.size.y))
		if tex:
			draw_texture(tex, r.position)


## Walls join up with their neighbours; the side facing the viewer shows.
func _draw_wall(c: Vector2i, r: Rect2) -> void:
	var wall_at := func(d: Vector2i) -> bool: return battle.in_bounds(c + d) and battle.terrain_at(c + d) == "wall"
	var top := r
	if not wall_at.call(Vector2i.DOWN):
		top.size.y *= 0.62
		var face := Rect2(r.position.x, top.end.y, r.size.x, r.size.y - top.size.y)
		draw_rect(Rect2(face.position + Vector2(0, face.size.y), Vector2(r.size.x, r.size.y * 0.14)), Color(0, 0, 0, 0.3))
		draw_rect(face, wall_face)
		for i in 3:
			var x := face.position.x + face.size.x * (i + 0.5) / 3.0
			draw_line(Vector2(x, face.position.y), Vector2(x, face.end.y), Color(0, 0, 0, 0.3), 1.0)
	draw_rect(top, wall_top)
	# Slabs along the walkway.
	for i in 2:
		var y := r.position.y + r.size.y * (0.25 + i * 0.5)
		if y < top.end.y:
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), wall_top.darkened(0.25), 1.0)
	draw_line(Vector2(r.get_center().x, top.position.y), Vector2(r.get_center().x, top.end.y), wall_top.darkened(0.25), 1.0)
	var edge := Color(0.08, 0.08, 0.1)
	var light := wall_top.lightened(0.3)
	if not wall_at.call(Vector2i.UP):
		draw_line(top.position, Vector2(top.end.x, top.position.y), light, 2.0)
	if not wall_at.call(Vector2i.LEFT):
		draw_line(r.position, Vector2(r.position.x, r.end.y), edge, 1.5)
	if not wall_at.call(Vector2i.RIGHT):
		draw_line(Vector2(r.end.x, r.position.y), r.end, edge, 1.5)
