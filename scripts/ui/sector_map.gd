class_name SectorMap
extends Control
## Draws the Reach as simple shapes: worlds are squares, cohorts are small
## squares in the order's colours. Click a world to select it.

signal world_selected(world_id: String)

const MAP_SIZE := Vector2(1000, 600)
const WORLD_SIZE := 26.0
const COHORT_SIZE := 14.0

const BACKGROUND := Color(0.07, 0.08, 0.1)
const LANE_GATE := Color(0.55, 0.65, 0.8, 0.8)
const LANE_DRIVE := Color(0.45, 0.5, 0.6, 0.45)
const CALM := Color(0.5, 0.57, 0.66)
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _to_screen(p: Vector2) -> Vector2:
	var margin := 50.0
	var avail := size - Vector2(margin * 2, margin * 2)
	var scale_f := minf(avail.x / MAP_SIZE.x, avail.y / MAP_SIZE.y)
	var offset := (size - MAP_SIZE * scale_f) / 2.0
	return offset + p * scale_f


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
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


func _world_colour(world: World) -> Color:
	if world.in_bloom:
		return THREAT_COLOURS["bloom"]
	if not world.has_threat():
		return CALM
	return CALM.lerp(THREAT_COLOURS[world.threat_kind], clampf(0.35 + world.threat / 100.0, 0.0, 1.0))


func _draw_world(world: World, font: Font) -> void:
	var p := _to_screen(world.position)
	var half := WORLD_SIZE / 2.0
	var rect := Rect2(p - Vector2(half, half), Vector2(WORLD_SIZE, WORLD_SIZE))
	draw_rect(rect, _world_colour(world))
	if world.in_bloom:
		for i in 4:
			var spot := rect.position + Vector2(5 + (i % 2) * 12, 5 + floori(i / 2.0) * 12)
			draw_rect(Rect2(spot, Vector2(5, 5)), Color(0.85, 0.95, 0.5))
	if world.id == state.order.home_world:
		draw_rect(rect.grow(5), state.order.colour, false, 2.0)
	if world.id == selected_world:
		draw_rect(rect.grow(9), Color.WHITE, false, 1.5)

	draw_string(font, p + Vector2(-60, -half - 8), world.name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, TEXT)
	var sub := world.threat_label()
	if world.recruiting and not world.in_bloom:
		sub += " · recruits"
	draw_string(font, p + Vector2(-70, -half - 26), sub, HORIZONTAL_ALIGNMENT_CENTER, 140, 11, TEXT_DIM)

	var here: Array[Cohort] = []
	for c in state.order.cohorts:
		if not c.is_travelling() and c.location == world.id and c.strength() > 0:
			here.append(c)
	# Cohorts stand in rows of five under the world.
	var per_row := 5
	var step := COHORT_SIZE + 6
	var row_width := mini(here.size(), per_row) * step
	for i in here.size():
		var cp := Vector2(p.x - row_width / 2.0 + (i % per_row) * step, p.y + half + 8 + floori(i / float(per_row)) * (COHORT_SIZE + 16))
		_draw_cohort_marker(here[i], cp, font)


func _draw_cohort_marker(c: Cohort, top_left: Vector2, font: Font) -> void:
	var s := COHORT_SIZE
	var r := Rect2(top_left, Vector2(s, s))
	var col := state.order.colour
	col.a = clampf(0.35 + float(c.strength()) / c.capacity, 0.35, 1.0)
	draw_rect(r, col)
	if c.number == 1:
		# The First Cohort carries a bright border: double strength, the order's best.
		draw_rect(r, Color(1, 0.9, 0.6), false, 1.5)
	if c.number == selected_cohort:
		draw_rect(r.grow(3), Color.WHITE, false, 1.5)
	draw_string(font, top_left + Vector2(0, s + 11), str(c.number), HORIZONTAL_ALIGNMENT_CENTER, s, 10, TEXT)


func _draw_travelling_cohort(c: Cohort, font: Font) -> void:
	var a := _to_screen(state.sector.get_world(c.location).position)
	var b := _to_screen(state.sector.get_world(c.destination).position)
	var t := 1.0 - float(c.months_to_arrive) / maxf(1.0, float(c.travel_total))
	t = clampf(t, 0.1, 0.9)
	draw_dashed_line(a, b, state.order.colour, 1.5, 4.0)
	var p := a.lerp(b, t)
	_draw_cohort_marker(c, p - Vector2(COHORT_SIZE / 2.0, COHORT_SIZE / 2.0), font)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var best := ""
		var best_d := 40.0
		for world in state.sector.all_worlds():
			var d := _to_screen(world.position).distance_to(event.position)
			if d < best_d:
				best_d = d
				best = world.id
		if best != "":
			selected_world = best
			world_selected.emit(best)
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
