class_name SectorMap
extends Control
## Draws the Reach: worlds, the lanes between them, ships and cohorts, in the
## order's colours. The sky behind it is a separate node, see make_sky().
##
## Gate lanes glow, with traffic running between a gate at either end; drive
## lanes are bare dots. Ships orbit their worlds; cohorts on the ground stand
## under their world as banners. Left-click a ship or cohort to select it,
## left-click a world to inspect it, and right-click a world to send the
## selected ship (or the ship carrying the selected cohort) there.

signal world_selected(world_id: String)
signal cohort_selected(number: int)
signal ship_selected(ship_id: int)
signal move_ordered(world_id: String)

const MAP_SIZE := Vector2(1200, 760)
## Size of a planet sprite at full map scale, in map units.
const PLANET_SIZE := 74.0
const COHORT_SIZE := 14.0

const SHIP_LENGTH := 46.0
const LANE_GATE := Color(0.45, 0.72, 1.0)
const LANE_DRIVE := Color(0.72, 0.76, 0.85, 0.6)
## From a world's edge to its gates, clear of the rings around it.
const GATE_DISTANCE := 22.0
const GATE_METAL := Color(0.72, 0.76, 0.82)
## From a sub-sector's outermost worlds to its border, in map units.
const REGION_MARGIN := 62.0
const REGION := Color(0.62, 0.72, 0.9)
const DEAD_METAL := Color(0.42, 0.42, 0.46)
const DEAD_GLOW := Color(0.9, 0.35, 0.25)
const ENGINE := Color(1.0, 0.72, 0.35)
## Pixels a second that traffic moves along the gate lanes.
const TRAFFIC_SPEED := 26.0
const THREAT_COLOURS := {
	"bloom": Color(0.55, 0.8, 0.25),
	"vashari": Color(0.6, 0.45, 0.9),
	"raiders": Color(0.95, 0.55, 0.2),
}
## The Navy's routes and labels.
const NAVY := Color(0.62, 0.74, 1.0)
const TEXT := Color(0.9, 0.92, 0.95)
const TEXT_DIM := Color(0.6, 0.65, 0.72)

var state: GameState
var selected_world: String = ""
var selected_cohort: int = 0
var selected_ship: int = 0
## Screen rectangles of the markers drawn last frame: number/id -> Rect2.
var _cohort_rects: Dictionary = {}
var _ship_rects: Dictionary = {}
var _hover_world: String = ""
## World id -> ColorRect drawing that world's planet shader.
var _planets: Dictionary = {}
## Seconds since the map opened, for whatever moves on it.
var _time: float = 0.0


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


## The stars and nebulae to put behind the map and whatever is next to it.
static func make_sky() -> ColorRect:
	var sky := ColorRect.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/starfield.gdshader")
	sky.material = m
	return sky


func _process(delta: float) -> void:
	_time += delta
	if is_visible_in_tree():
		queue_redraw()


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
	(planet.material as ShaderMaterial).set_shader_parameter("bloom", PlanetLook.bloom_cover(world))


func _to_screen(p: Vector2) -> Vector2:
	var scale_f := _map_scale()
	var offset := (size - MAP_SIZE * scale_f) / 2.0
	return offset + p * scale_f


func _draw() -> void:
	_cohort_rects.clear()
	_ship_rects.clear()
	if state == null:
		return
	var font := get_theme_default_font()
	var sector := state.sector

	for sub in sector.subsectors:
		_draw_region(sub, font)
	if not sector.dead_gate.is_empty():
		_draw_dead_gate(font)
	for lane in sector.lanes:
		_draw_lane(lane, font)

	for s in state.navy.squadrons:
		_draw_squadron_route(s)

	for world in sector.all_worlds():
		_draw_world(world, font)

	for ship in state.order.ships:
		if ship.is_travelling():
			_draw_travelling_ship(ship, font)

	for s in state.navy.squadrons:
		if s.is_travelling() and not s.ships.is_empty():
			_draw_travelling_squadron(s, font)

	_draw_move_preview(font)


## A sub-sector: a faint area around its worlds, with its name at the edge.
func _draw_region(sub: Dictionary, font: Font) -> void:
	var points := PackedVector2Array()
	for world in state.sector.all_worlds():
		if world.subsector == sub["id"]:
			points.append(_to_screen(world.position))
	if points.size() < 3:
		return
	var hull := Geometry2D.convex_hull(points)
	var border := Geometry2D.offset_polygon(hull, REGION_MARGIN * _map_scale(), Geometry2D.JOIN_ROUND)[0]
	draw_colored_polygon(border, Color(REGION, 0.045))
	border.append(border[0])
	draw_polyline(border, Color(REGION, 0.22), 1.0, true)
	_label(font, _to_screen(sub["position"]), " ".join(sub["name"].to_upper().split("")), 12, Color(REGION, 0.75))


## The great gate out of the Reach: broken, dark, and with nothing beyond it.
func _draw_dead_gate(font: Font) -> void:
	var gate := state.sector.dead_gate
	var at := _to_screen(gate["position"])
	var root := state.sector.get_world(gate["world"])
	var home := _to_screen(root.position)
	var along := (at - home).normalized()
	var near := home + along * (_planet_radius(root) + 10)
	# What is left of the lane: loose dashes this side, fading out on the other.
	draw_dashed_line(near, at - along * 14.0, Color(DEAD_METAL, 0.7), 1.5, 5.0)
	for i in 6:
		draw_circle(at + along * (18.0 + i * 9.0), 1.2, Color(DEAD_METAL, 0.6 * (1.0 - i / 6.0)))
	draw_set_transform(at, along.angle(), Vector2(0.5, 1.0))
	var radius := 27.0
	# The ring is in pieces, one of them drifted off.
	for piece in [[0.25, 1.75], [2.0, 3.6], [3.85, 5.1]]:
		draw_arc(Vector2.ZERO, radius, piece[0], piece[1], 20, Color(0.05, 0.06, 0.1), 9.0, true)
		draw_arc(Vector2.ZERO, radius, piece[0], piece[1], 20, DEAD_METAL, 5.0, true)
	draw_arc(Vector2(7, -5), radius, 5.35, 5.95, 8, DEAD_METAL.darkened(0.2), 5.0, true)
	draw_set_transform(Vector2.ZERO)
	# A warning light that still blinks at the breaks.
	var blink := pow(maxf(0.0, sin(_time * 1.6)), 6.0)
	for angle in [1.87, 3.72]:
		var spark := at + (Vector2.from_angle(angle) * radius * Vector2(0.5, 1.0)).rotated(along.angle())
		draw_circle(spark, 5.0, Color(DEAD_GLOW, 0.25 * blink))
		draw_circle(spark, 1.8, Color(DEAD_GLOW, 0.35 + 0.65 * blink))
	_label(font, at + Vector2(0, radius + 22), gate["name"], 13, TEXT_DIM)
	_label(font, at + Vector2(0, radius + 37), gate["note"], 11, DEAD_GLOW.lightened(0.2))


## A world's name goes over it, unless a lane comes in from straight above.
func _label_below(world: World) -> bool:
	for lane in state.sector.lanes:
		if world.id in [lane["a"], lane["b"]]:
			var other := state.sector.get_world(lane["b"] if lane["a"] == world.id else lane["a"])
			if absf((other.position - world.position).angle_to(Vector2.UP)) < deg_to_rad(28):
				return true
	return false


func _draw_lane(lane: Dictionary, font: Font) -> void:
	var from := state.sector.get_world(lane["a"])
	var to := state.sector.get_world(lane["b"])
	var a := _to_screen(from.position)
	var b := _to_screen(to.position)
	var along := (b - a).normalized()
	a += along * (_planet_radius(from) + GATE_DISTANCE)
	b -= along * (_planet_radius(to) + GATE_DISTANCE)
	var length := a.distance_to(b)
	if lane["kind"] == Sector.GATE:
		draw_line(a, b, Color(LANE_GATE, 0.10), 9.0, true)
		draw_line(a, b, Color(LANE_GATE, 0.20), 4.0, true)
		draw_line(a, b, Color(LANE_GATE, 0.65), 1.2, true)
		# Traffic keeps to its side of the lane, one way and the other.
		var side := along.orthogonal() * 2.2
		var gap := 74.0
		for i in int(length / gap) + 1:
			var at := fposmod(i * gap + _time * TRAFFIC_SPEED, length)
			var fade := clampf(minf(at, length - at) / 14.0, 0.0, 1.0)
			_draw_mote(a + along * at + side, along, fade)
			_draw_mote(b - along * at - side, -along, fade)
		_draw_gate(a, along)
		_draw_gate(b, along)
	else:
		var at := 4.0
		while at < length:
			draw_circle(a + along * at, 1.3, LANE_DRIVE)
			at += 9.0
	# The travel time, on a dark plate so the lane doesn't run through it.
	# If a ship is selected, that is how long it would take.
	var ship := active_ship()
	var text := "%d mo" % state.sector.lane_months(lane, ship.speed() if ship else 1.0)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var mid := (a + b) / 2.0
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.05, 0.06, 0.1, 0.85)
	plate.set_corner_radius_all(7)
	draw_style_box(plate, Rect2(mid - Vector2(width / 2.0 + 6, 8), Vector2(width + 12, 16)))
	draw_string(font, mid + Vector2(-width / 2.0, 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		LANE_GATE.lightened(0.45) if lane["kind"] == Sector.GATE else TEXT_DIM)


## A ship too small to make out, somewhere on a gate lane.
func _draw_mote(at: Vector2, along: Vector2, fade: float) -> void:
	draw_line(at - along * 7.0, at, Color(LANE_GATE, 0.5 * fade), 1.5, true)
	draw_circle(at, 1.5, Color(0.92, 0.97, 1.0, fade))


## A gate: a ring standing across its lane.
func _draw_gate(at: Vector2, along: Vector2) -> void:
	var pulse := 0.75 + 0.25 * sin(_time * 2.0 + at.x)
	draw_set_transform(at, along.angle(), Vector2(0.42, 1.0))
	draw_circle(Vector2.ZERO, 8.0, Color(LANE_GATE, 0.30 * pulse))
	draw_arc(Vector2.ZERO, 8.0, 0, TAU, 24, Color(0.05, 0.06, 0.1), 4.5, true)
	draw_arc(Vector2.ZERO, 8.0, 0, TAU, 24, GATE_METAL, 2.2, true)
	draw_set_transform(Vector2.ZERO)


## Text with a dark edge, so it reads on any sky.
func _label(font: Font, centre: Vector2, text: String, font_size: int, colour: Color) -> void:
	var at := centre - Vector2(120, 0)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 240, font_size, 5, Color(0.03, 0.04, 0.07, 0.85))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 240, font_size, colour)


## The ship that a right-click would move: the selected one, or the one
## carrying the selected cohort.
func active_ship() -> Ship:
	if selected_ship > 0:
		return state.order.ship(selected_ship)
	var c := state.order.cohort(selected_cohort)
	if c and c.is_aboard():
		return state.order.ship(c.ship_id)
	return null


## While a ship is selected, show where a right-click would send it.
func _draw_move_preview(font: Font) -> void:
	var ship := active_ship()
	if ship == null or _hover_world == "" or _hover_world == (ship.destination if ship.is_travelling() else ship.location):
		return
	var plan := state.plan_journey(ship, _hover_world)
	if plan.is_empty():
		return
	var line := _route_points(plan["route"], plan["travelled"], ship.speed())
	for i in line.size() - 1:
		draw_dashed_line(line[i], line[i + 1], Color(1, 1, 1, 0.7), 2.0, 6.0)
	var months: int = plan["months"]
	var text := "Right-click: %d month%s" % [months, "" if months == 1 else "s"] if months > 0 else "Right-click: hold here"
	var world := state.sector.get_world(_hover_world)
	_label(font, _to_screen(world.position) + Vector2(0, _planet_radius(world) + 66), text, 13, Color.WHITE)


## What is left of a route after so many months, as points on the screen.
func _route_points(route: Array[String], months: float, speed: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var sector := state.sector
	if route.size() == 1:
		return points
	var at := sector.place_on_route(route, months, speed)
	var from := _to_screen(sector.get_world(at["from"]).position)
	var to := _to_screen(sector.get_world(at["to"]).position)
	points.append(from.lerp(to, at["done"] / at["months"]))
	for i in range(route.find(at["to"]), route.size()):
		points.append(_to_screen(sector.get_world(route[i]).position))
	return points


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

	var below := _label_below(world)
	_label(font, p + Vector2(0, rad + 34 if below else -rad - 22), world.name, 15, TEXT)
	var sub := world.threat_label()
	if world.recruiting and not world.in_bloom:
		sub += " · recruits"
	var navy := _navy_note(world)
	var sub_colour := TEXT_DIM
	if world.in_bloom or world.has_threat():
		sub_colour = THREAT_COLOURS[World.THREAT_BLOOM if world.in_bloom else world.threat_kind].lightened(0.25)
	_label(font, p + Vector2(0, rad + 49 if below else -rad - 39), sub, 11, sub_colour)
	if navy != "":
		_label(font, p + Vector2(0, rad + 63 if below else -rad - 53), navy, 11, NAVY)

	# Ships in orbit, spread evenly about the right side of the planet.
	var orbit := state.ships_at(world.id)
	for i in orbit.size():
		var reach := rad + 38
		var angle := (i - (orbit.size() - 1) / 2.0) * minf(1.1 * SHIP_LENGTH / reach, TAU / orbit.size())
		_draw_ship(orbit[i], p + Vector2.from_angle(angle) * reach, Vector2.from_angle(angle + PI / 2.0), false)

	# An enemy fleet hangs on the left side, smaller and facing the planet's.
	if world.is_contested():
		for i in world.fleet.size():
			var reach := rad + 32
			var angle := PI + (i - (world.fleet.size() - 1) / 2.0) * minf(0.6 * SHIP_LENGTH / reach, 1.7 / world.fleet.size())
			var tex := Sprites.ship(world.fleet[i]["type"], roundi(SHIP_LENGTH * 0.55 * SpaceData.load_default().ships[world.fleet[i]["type"]]["length"]), SpaceData.colour_of_side("enemy"))
			draw_set_transform(p + Vector2.from_angle(angle) * reach, angle - PI / 2.0, Vector2(0.5, 0.5))
			draw_texture(tex, -tex.get_size() / 2.0)
			draw_set_transform(Vector2.ZERO)

	# Navy squadrons keep further out on the same side.
	var squadrons := state.navy.squadrons_at(world.id)
	for i in squadrons.size():
		var angle: float = [158, 205, 182, 228][i % 4]
		if world.id == state.sector.dead_gate.get("world", ""):
			angle = [105, 60, 82, 250][i % 4]  # clear of the dead gate
		_draw_squadron(squadrons[i], p + Vector2.from_angle(deg_to_rad(angle)) * (rad + 66), Vector2.RIGHT)

	var here: Array[Cohort] = []
	for c in state.cohorts_on_ground(world.id):
		if c.strength() > 0:
			here.append(c)
	# Cohorts stand in rows of five under the world.
	var per_row := 5
	var step := COHORT_SIZE + 6
	var row_width := mini(here.size(), per_row) * step
	for i in here.size():
		var cp := Vector2(p.x - row_width / 2.0 + (i % per_row) * step, p.y + rad + (56 if below else 14) + floori(i / float(per_row)) * (COHORT_SIZE + 20))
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


## A ship in the order's colours, with a small banner over it for each cohort
## aboard.
func _draw_ship(ship: Ship, centre: Vector2, facing: Vector2, under_way: bool) -> void:
	var length: float = SHIP_LENGTH * Ship.HULLS[ship.hull]["length"]
	var half := length / 2.0
	if ship.id == selected_ship or (selected_ship == 0 and active_ship() == ship):
		draw_circle(centre, half + 5, Color(1, 1, 1, 0.10))
		draw_arc(centre, half + 5, 0, TAU, 32, Color.WHITE, 1.5, true)
	var f := facing.normalized()
	var flicker := 0.85 + 0.15 * sin(_time * 17.0 + ship.id * 2.0)
	if under_way:
		for i in 14:
			draw_circle(centre - f * (half + i * 5.0), 3.4 - i * 0.2, Color(ENGINE, 0.42 * (1.0 - i / 14.0) * flicker))
	draw_circle(centre - f * half * 0.95, 4.0 if under_way else 2.4, Color(ENGINE, 0.8 * flicker))
	# Drawn at twice the size, since turning it blurs it.
	var tex := Sprites.ship(ship.hull, roundi(length), state.order.colour)
	draw_set_transform(centre, facing.angle(), Vector2(0.5, 0.5))
	draw_texture(tex, -tex.get_size() / 2.0)
	draw_set_transform(Vector2.ZERO)
	_ship_rects[ship.id] = Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)
	var aboard := state.order.cohorts_aboard(ship)
	for i in aboard.size():
		var at := centre + Vector2((i - (aboard.size() - 1) / 2.0) * 9.0 - 3.0, -half - 8.0)
		var flag := PackedVector2Array([at, at + Vector2(6, 0), at + Vector2(6, 9), at + Vector2(3, 6.5), at + Vector2(0, 9)])
		draw_colored_polygon(flag, Color(1, 0.85, 0.5) if aboard[i].number == 1 else Color.WHITE)


func _draw_travelling_ship(ship: Ship, font: Font) -> void:
	# A ship passing a world is drawn a little way out on its next lane, clear of
	# the world it can still turn off at.
	var travelled := float(ship.months_travelled())
	var lane := state.sector.place_on_route(ship.route, travelled, ship.speed())
	if lane["done"] == 0.0:
		travelled += 0.42 * lane["months"]
	var ahead := _route_points(ship.route, travelled, ship.speed())
	var at := ahead[0]
	draw_line(_to_screen(state.sector.get_world(lane["from"]).position), at, Color(state.order.colour, 0.35), 2.0, true)
	for i in ahead.size() - 1:
		draw_dashed_line(ahead[i], ahead[i + 1], Color(state.order.colour.lightened(0.3), 0.8), 1.5, 6.0)
	_draw_ship(ship, at, ahead[1] - at, true)
	_label(font, at + Vector2(0, -SHIP_LENGTH * Ship.HULLS[ship.hull]["length"] / 2.0 - 14), "%s · %d mo" % [ship.name, ship.months_to_arrive], 11, TEXT)


## When the Navy comes to a threatened world, or what it does there, or "".
func _navy_note(world: World) -> String:
	if not world.is_besieged():
		return ""
	var here := state.navy.holding(world.id)
	if not here.is_empty():
		if not world.is_contested():
			return "Navy holds the orbit"
		return "Navy attacks this month" if state.navy.dares(here, world) else "Navy waits for support"
	var soonest := -1
	for s in state.navy.bound_for(world.id):
		var months := state.navy.months_to(state, s, world.id)
		if soonest < 0 or months < soonest:
			soonest = months
	return "Navy in %d mo" % soonest if soonest >= 0 else ""


## The side of a line that faces up the screen, away from the cohorts' banners.
func _upper_side(along: Vector2) -> Vector2:
	var side := along.normalized().orthogonal()
	return side if side.y <= 0.0 else -side


## Where on the screen a squadron under way is, beside its lane.
func _squadron_place(s: Squadron) -> Vector2:
	var from := _to_screen(state.sector.get_world(s.location).position)
	var to := _to_screen(state.sector.get_world(s.next_stop).position)
	# Never right on a world, nor on top of the lane's travel time.
	var done := lerpf(0.4, 0.78, float(s.lane_months - s.months_left) / s.lane_months)
	return from.lerp(to, done) + _upper_side(to - from) * 13.0


## The way a squadron is going, with an arrow at the world it means to reach.
## Fainter if that is only its base.
func _draw_squadron_route(s: Squadron) -> void:
	if not s.is_travelling() or s.goal == "" or s.ships.is_empty():
		return
	var goal := state.sector.get_world(s.goal)
	var colour := Color(NAVY, 0.9 if goal.is_besieged() and not s.refitting else 0.4)
	var points := PackedVector2Array([_squadron_place(s)])
	for id in state.sector.route(s.next_stop, s.goal):
		points.append(_to_screen(state.sector.get_world(id).position))
	# Keep off the lanes' own lines, and stop short of the world.
	for i in range(1, points.size()):
		points[i] += _upper_side(points[i] - points[i - 1]) * 7.0
	var last := points.size() - 1
	var along := (points[last] - points[last - 1]).normalized()
	points[last] -= along * minf(_planet_radius(goal) + 26, points[last].distance_to(points[last - 1]) - 1.0)
	for i in last:
		draw_dashed_line(points[i], points[i + 1], colour, 2.0, 7.0)
	var tip := points[last] + along * 8.0
	draw_colored_polygon(PackedVector2Array([tip, tip - along * 11.0 + along.orthogonal() * 5.5, tip - along * 11.0 - along.orthogonal() * 5.5]), colour)


## A Navy squadron in formation: its biggest ship ahead, the others behind it to
## either side.
func _draw_squadron(s: Squadron, centre: Vector2, facing: Vector2) -> void:
	var f := facing.normalized()
	for i in s.ships.size():
		var type: String = s.ships[i]["type"]
		var length: float = SHIP_LENGTH * 0.5 * SpaceData.load_default().ships[type]["length"]
		var at := centre
		if i > 0:
			at += -f * 9.0 * ((i + 1) / 2) + f.orthogonal() * 10.0 * (1 if i % 2 == 1 else -1)
		if s.is_travelling():
			draw_circle(at - f * length / 2.0, 2.5, Color(LANE_GATE, 0.7))
		var tex := Sprites.ship(type, roundi(length), SpaceData.colour_of_side("navy"))
		draw_set_transform(at, f.angle(), Vector2(0.5, 0.5))
		draw_texture(tex, -tex.get_size() / 2.0)
		draw_set_transform(Vector2.ZERO)


func _draw_travelling_squadron(s: Squadron, font: Font) -> void:
	var at := _squadron_place(s)
	_draw_squadron(s, at, _to_screen(state.sector.get_world(s.next_stop).position) - _to_screen(state.sector.get_world(s.location).position))
	_label(font, at + Vector2(0, -16), s.name, 10, NAVY)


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
		var ship_id := _ship_at(event.position)
		if ship_id > 0:
			ship_selected.emit(ship_id)
			queue_redraw()
			return
		var n := _cohort_at(event.position)
		if n > 0:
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
		if w != "":
			move_ordered.emit(w)
			queue_redraw()


func _ship_at(pos: Vector2) -> int:
	for id in _ship_rects:
		if _ship_rects[id].grow(2).has_point(pos):
			return id
	return 0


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
