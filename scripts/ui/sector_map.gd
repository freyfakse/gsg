class_name SectorMap
extends Control
## Draws the Reach as simple shapes: worlds are squares, cohorts are small
## squares in the order's colours.
##
## Left-click a cohort to select it, left-click a world to inspect it, and
## right-click a world to send the selected cohort there.

signal world_selected(world_id: String)
signal cohort_selected(number: int)
signal move_ordered(world_id: String)

const MAP_SIZE := Vector2(1000, 600)
## Size of a planet sprite at full map scale, in map units.
const PLANET_SIZE := 78.0
const COHORT_SIZE := 14.0

const BACKGROUND := Color(0.07, 0.08, 0.1)
const LANE_GATE := Color(0.55, 0.65, 0.8, 0.8)
const LANE_DRIVE := Color(0.45, 0.5, 0.6, 0.45)
const THREAT_COLOURS := {
	"bloom": Color(0.55, 0.8, 0.25),
	"vashari": Color(0.6, 0.45, 0.9),
	"raiders": Color(0.95, 0.55, 0.2),
}
const TEXT := Color(0.9, 0.92, 0.95)
const TEXT_DIM := Color(0.6, 0.65, 0.72)

var state: GameState
var selected_world: String = ""
var selected_cohort: int = 0
## Screen rectangles of the cohort markers drawn last frame: number -> Rect2.
var _cohort_rects: Dictionary = {}
var _hover_world: String = ""
## World id -> ColorRect drawing that world's planet shader.
var _planets: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if state:
		for world in state.sector.all_worlds():
			var planet := ColorRect.new()
			planet.mouse_filter = Control.MOUSE_FILTER_IGNORE
			planet.material = PlanetLook.make_material(world)
			add_child(planet)
			_planets[world.id] = planet


func _map_scale() -> float:
	var avail := size - Vector2(100, 100)
	return minf(avail.x / MAP_SIZE.x, avail.y / MAP_SIZE.y)


func _planet_radius(world: World) -> float:
	# The shader's sphere fills about 62% of its square.
	return PLANET_SIZE * _map_scale() * PlanetLook.size_factor(world) * 0.31


func _update_planet(world: World) -> void:
	var planet: ColorRect = _planets.get(world.id)
	if planet == null:
		return
	var px := PLANET_SIZE * _map_scale() * PlanetLook.size_factor(world)
	planet.size = Vector2(px, px)
	planet.position = _to_screen(world.position) - planet.size / 2.0
	var bloom := 0.0
	if world.in_bloom:
		bloom = 0.95
	elif world.threat_kind == World.THREAT_BLOOM:
		bloom = world.threat / 100.0 * 0.6
	(planet.material as ShaderMaterial).set_shader_parameter("bloom", bloom)


func _to_screen(p: Vector2) -> Vector2:
	var scale_f := _map_scale()
	var offset := (size - MAP_SIZE * scale_f) / 2.0
	return offset + p * scale_f


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	_cohort_rects.clear()
	if state == null:
		return
	var font := get_theme_default_font()
	var sector := state.sector

	for lane in sector.lanes:
		var a := _to_screen(sector.get_world(lane["a"]).position)
		var b := _to_screen(sector.get_world(lane["b"]).position)
		if lane["kind"] == Sector.GATE:
			draw_line(a, b, LANE_GATE, 2.0, true)
		else:
			draw_dashed_line(a, b, LANE_DRIVE, 1.5, 8.0)
		var mid := (a + b) / 2.0
		draw_string(font, mid + Vector2(4, -4), "%d mo" % sector.lane_months(lane),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT_DIM)

	for world in sector.all_worlds():
		_draw_world(world, font)

	for c in state.order.cohorts:
		if c.is_travelling():
			_draw_travelling_cohort(c, font)

	_draw_move_preview(font)


## While a cohort is selected, show where a right-click would send it.
func _draw_move_preview(font: Font) -> void:
	var c := state.order.cohort(selected_cohort)
	if c == null or _hover_world == "" or c.is_travelling() or c.strength() == 0 or _hover_world == c.location:
		return
	var months := state.sector.travel_months(c.location, _hover_world)
	if months < 0:
		return
	var a := _to_screen(state.sector.get_world(c.location).position)
	var b := _to_screen(state.sector.get_world(_hover_world).position)
	draw_dashed_line(a, b, Color(1, 1, 1, 0.7), 2.0, 6.0)
	draw_string(font, b + Vector2(18, 24), "Right-click: %d months" % months,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)


func _draw_world(world: World, font: Font) -> void:
	_update_planet(world)
	var p := _to_screen(world.position)
	var rad := _planet_radius(world)
	# Threat ring: an arc around the planet, longer as the threat grows.
	if world.has_threat() or world.in_bloom:
		var col: Color = THREAT_COLOURS[World.THREAT_BLOOM if world.in_bloom else world.threat_kind]
		var amount := 1.0 if world.in_bloom else clampf(world.threat / 100.0, 0.05, 1.0)
		draw_arc(p, rad + 7, -PI / 2, -PI / 2 + TAU * amount, 48, col, 3.0, true)
		draw_arc(p, rad + 7, 0, TAU, 48, Color(col, 0.18), 3.0, true)
	if world.id == state.order.home_world:
		draw_arc(p, rad + 13, 0, TAU, 48, state.order.colour, 2.0, true)
	if world.id == selected_world:
		draw_arc(p, rad + 18, 0, TAU, 48, Color.WHITE, 1.5, true)

	draw_string(font, p + Vector2(-60, -rad - 22), world.name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, TEXT)
	var sub := world.threat_label()
	if world.recruiting and not world.in_bloom:
		sub += " · recruits"
	draw_string(font, p + Vector2(-70, -rad - 38), sub, HORIZONTAL_ALIGNMENT_CENTER, 140, 11, TEXT_DIM)

	var here: Array[Cohort] = []
	for c in state.order.cohorts:
		if not c.is_travelling() and c.location == world.id and c.strength() > 0:
			here.append(c)
	# Cohorts stand in rows of five under the world.
	var per_row := 5
	var step := COHORT_SIZE + 6
	var row_width := mini(here.size(), per_row) * step
	for i in here.size():
		var cp := Vector2(p.x - row_width / 2.0 + (i % per_row) * step, p.y + rad + 14 + floori(i / float(per_row)) * (COHORT_SIZE + 20))
		_draw_cohort_marker(here[i], cp, font)


## Cohorts are drawn as small banners in the order's colours.
func _draw_cohort_marker(c: Cohort, top_left: Vector2, font: Font) -> void:
	var w := COHORT_SIZE
	var h := COHORT_SIZE * 1.3
	var r := Rect2(top_left, Vector2(w, h))
	_cohort_rects[c.number] = r
	var col := state.order.colour
	col.a = clampf(0.35 + float(c.strength()) / c.capacity, 0.35, 1.0)
	var banner := PackedVector2Array([
		top_left, top_left + Vector2(w, 0), top_left + Vector2(w, h),
		top_left + Vector2(w / 2.0, h * 0.75), top_left + Vector2(0, h),
	])
	draw_colored_polygon(banner, col)
	var outline := banner.duplicate()
	outline.append(top_left)
	if c.number == 1:
		# The First Cohort carries a gold edge: double strength, the order's best.
		draw_polyline(outline, Color(1, 0.85, 0.5), 1.5, true)
	if c.number == selected_cohort:
		draw_rect(r.grow(3), Color.WHITE, false, 1.5)
	draw_string(font, top_left + Vector2(0, h + 11), str(c.number), HORIZONTAL_ALIGNMENT_CENTER, w, 10, TEXT)


func _draw_travelling_cohort(c: Cohort, font: Font) -> void:
	var a := _to_screen(state.sector.get_world(c.location).position)
	var b := _to_screen(state.sector.get_world(c.destination).position)
	var t := 1.0 - float(c.months_to_arrive) / maxf(1.0, float(c.travel_total))
	t = clampf(t, 0.1, 0.9)
	draw_dashed_line(a, b, state.order.colour, 1.5, 4.0)
	var p := a.lerp(b, t)
	_draw_cohort_marker(c, p - Vector2(COHORT_SIZE / 2.0, COHORT_SIZE * 0.65), font)


func _gui_input(event: InputEvent) -> void:
	if state == null:
		return
	if event is InputEventMouseMotion:
		var hover := _world_at(event.position)
		if hover != _hover_world:
			_hover_world = hover
			queue_redraw()
		return
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		var n := _cohort_at(event.position)
		if n > 0:
			selected_cohort = n
			cohort_selected.emit(n)
			queue_redraw()
			return
		var w := _world_at(event.position)
		if w != "":
			selected_world = w
			world_selected.emit(w)
			queue_redraw()
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		var w := _world_at(event.position)
		if w != "" and selected_cohort > 0:
			move_ordered.emit(w)
			queue_redraw()


func _cohort_at(pos: Vector2) -> int:
	for n in _cohort_rects:
		if _cohort_rects[n].grow(3).has_point(pos):
			return n
	return 0


func _world_at(pos: Vector2) -> String:
	var best := ""
	var best_d := 36.0
	for world in state.sector.all_worlds():
		var d := _to_screen(world.position).distance_to(pos)
		if d < best_d:
			best_d = d
			best = world.id
	return best


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
