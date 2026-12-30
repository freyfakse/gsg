class_name HqPage
extends RefCounted
## The HQ page: the cutaway of the headquarters, and beside it the selected
## slot, or how the order as a whole is doing. The page is rebuilt on every
## change, so this object remembers what was selected.

const DETAILS_WIDTH := 316

var game: GameScreen
var state: GameState
## Section, column and row of the selected slot.
var selected := HqView.NOWHERE
## Where the view was scrolled to, measured from the hall, as the
## headquarters can grow to any side.
var _scroll := Vector2.INF

## What opening up a slot is called, by where it lies.
const CLEARING := {
	Hq.WRECK: ["Wreckage", "This part of the ship is wrecked. Cleared, it has space for a room.", "Clear it"],
	Hq.ROCK: ["Solid rock", "Dug out, it has space for a room. The deeper it is, the more the digging costs, and the more a room here costs to keep.", "Dig it out"],
	Hq.LAND: ["Open ground", "Built on, it has space for a room. This takes little materiel, but every step further out costs more credits.", "Build outwards"],
	Hq.AIR: ["Open sky", "A new storey has space for a room, and costs nothing extra to keep. The higher it is, the more materiel it takes.", "Build upwards"],
}


func _init(screen: GameScreen) -> void:
	game = screen
	state = screen.state


func build(body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(scroll)
	var view := HqView.new(state.order.hq, state.sector.get_world(state.order.home_world), state.order.colour, selected)
	view.slot_picked.connect(_pick)
	scroll.add_child(view)
	# It has no size until it is laid out.
	(func():
		if not is_instance_valid(scroll) or not scroll.is_inside_tree():
			return
		var from := view.hall_centre()
		if _scroll == Vector2.INF:
			# At first the ground lies a little below the middle.
			_scroll = -scroll.size * Vector2(0.5, 0.0 if state.order.hq.is_fleet else 0.45)
		scroll.scroll_horizontal = int(from.x + _scroll.x)
		scroll.scroll_vertical = int(from.y + _scroll.y)
		var keep := func(_v): _scroll = Vector2(scroll.scroll_horizontal, scroll.scroll_vertical) - view.hall_centre()
		scroll.get_v_scroll_bar().value_changed.connect(keep)
		scroll.get_h_scroll_bar().value_changed.connect(keep)).call_deferred()

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(DETAILS_WIDTH, 0)
	row.add_child(side)
	var slot := state.order.hq.slot(selected.x, selected.y, selected.z)
	if slot.is_empty():
		selected = HqView.NOWHERE
		_build_overview(side)
		return
	match slot["state"]:
		Hq.SOLID: _build_solid(side, slot)
		Hq.OPEN: _build_open(side, slot)
		Hq.ROOM: _build_room(side, slot)
	side.add_child(game._button("Back to the overview", _pick.bind(HqView.NOWHERE)))


func _pick(at: Vector3i) -> void:
	selected = at
	game._refresh()


# --- The order as a whole ----------------------------------------------------

func _build_overview(side: VBoxContainer) -> void:
	var o := state.order
	var hq := o.hq
	var col := game._scroller(side)
	game._keep_column(col, "hq")
	var todo := first_steps()
	if not todo.is_empty():
		col.add_child(UiKit.section("First steps"))
		for step in todo:
			var line := HBoxContainer.new()
			line.add_child(UiKit.icon("box_checked" if step[1] else "box", 18, UiKit.GOOD if step[1] else UiKit.TEXT_DIM))
			line.add_child(UiKit.label(step[0], "Dim" if step[1] else "", true))
			col.add_child(line)

	col.add_child(UiKit.section("Work crews", "%d of %d free" % [hq.free_crews(), hq.output(Hq.HALL)]))
	col.add_child(UiKit.label("Click an empty space to build a room, or %s." % (
		"a wrecked one beside it to clear it" if hq.is_fleet else "a dashed one to build up, out or down. Drag with the right mouse button to look around"), "Dim", true))

	col.add_child(UiKit.section("Every month"))
	var net := state.monthly_income()
	col.add_child(UiKit.entry("Assembly tithe", "+%d" % state.monthly_tithe(), "standing"))
	if hq.has_room(Hq.COUNTING):
		col.add_child(UiKit.entry("Counting houses", "+%d" % hq.output(Hq.COUNTING), "credits"))
	col.add_child(UiKit.entry("Warriors and novices", "-%d" % state.monthly_upkeep(), "warriors"))
	col.add_child(UiKit.entry("Headquarters", "-%d" % hq.upkeep(), "hq"))
	col.add_child(UiKit.entry("Credits", "%+d" % net, "credits", UiKit.GOOD if net >= 0 else UiKit.BAD))
	col.add_child(UiKit.entry("Materiel", "%+d" % state.monthly_materiel(), "materiel"))
	col.add_child(UiKit.entry("Vael cultures a year", "+%.1f" % state.vael_per_year(), "vael"))

	col.add_child(UiKit.section("Room for"))
	col.add_child(_use("Cohorts, in berths", o.berths_needed(), hq.output(Hq.QUARTERS), "army"))
	col.add_child(_use("Novices", o.novices.size(), hq.output(Hq.TRAINING), "recruitment"))
	col.add_child(_use("Ships in the yard", o.shipyard.size(), hq.output(Hq.SHIPYARD), "fleet"))

	col.add_child(UiKit.section("Cohorts", "%d warriors" % o.total_warriors()))
	for c in o.cohorts:
		var row := HBoxContainer.new()
		var name := UiKit.label(c.display_name())
		name.custom_minimum_size = Vector2(92, 0)
		row.add_child(name)
		row.add_child(UiKit.meter(c.strength(), c.capacity, UiKit.BRASS if c.number == 1 else o.colour, 10))
		var count := UiKit.label("%d/%d" % [c.strength(), c.capacity], "Dim")
		count.custom_minimum_size = Vector2(58, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(count)
		col.add_child(row)
	var problem := state.raise_problem()
	side.add_child(game._primary("Raise a cohort (%d credits)" % state.raise_cohort_cost(), func(): state.raise_cohort(), problem != "",
		problem if problem != "" else ("It comes with a frigate to carry it. " if o.base == CampaignSettings.Base.FLEET else "") \
		+ "The Charter allows %d cohorts. More is possible, but costs standing every month." % GameState.SIZE_CAP_COHORTS))
	if problem != "":
		side.add_child(_wrapped(UiKit.label(problem, "Caption", true)))
	if o.cohort(1) == null:
		problem = state.first_cohort_problem()
		side.add_child(game._button("Found the First Cohort (%d credits)" % GameState.FIRST_COHORT_COST, func(): state.found_first_cohort(), problem != "", problem))
		if problem != "":
			side.add_child(_wrapped(UiKit.label("The order's finest, at double strength. " + problem, "Caption", true)))
	if hq.is_fleet:
		side.add_child(game._button("Dock another hull…", _ask_dock))


## A wrapped label that knows its width from the start. Otherwise it asks for
## the height it would need at no width at all, and the page outgrows the screen.
func _wrapped(l: Label) -> Label:
	l.custom_minimum_size.x = DETAILS_WIDTH
	return l


func _use(name: String, used: int, room: int, symbol: String) -> HBoxContainer:
	return UiKit.entry(name, "%d of %d" % [used, room], symbol, UiKit.WARN if used >= room and room > 0 else UiKit.TEXT)


## What a new order should see to first: [[what, done]]. Empty once it is all done.
func first_steps() -> Array:
	var o := state.order
	var hq := o.hq
	var steps := [
		["Build a Bonding chamber", hq.has_room(Hq.BONDING)],
		["Build a Training ground", hq.has_room(Hq.TRAINING)],
		["Bond your first candidates (Recruitment)", not o.novices.is_empty() or o.total_warriors() > 60],
		["Build a Vael vault, best beside the Bonding chamber", hq.has_room(Hq.VAULT)],
		["Build a Shipyard", hq.has_room(Hq.SHIPYARD)],
		["Make space for more Quarters and raise a second cohort", o.cohorts.size() > 1],
	]
	return [] if steps.all(func(s): return s[1]) else steps


func _ask_dock() -> void:
	var p := Prompt.new("Dock another hull?", "fleet")
	p.add_line(UiKit.label("It is tied to the hearthship for good, and gives you more space for rooms. Each hull costs %d credits a month to keep, and makes the next one dearer." % Hq.HULL_UPKEEP, "", true))
	for kind: String in Hq.HULLS:
		var h: Dictionary = Hq.HULLS[kind]
		var problem := state.hq_dock_problem(kind)
		p.add_line(UiKit.section(h["name"], "%d slots" % (h["cols"] * h["rows"])))
		p.add_line(UiKit.label(h["about"], "Dim", true))
		p.add_line(UiKit.entry("Price", game._cost_text(state.order.hq.hull_cost(kind)), "credits"))
		if problem != "":
			p.add_line(UiKit.tinted(problem, UiKit.WARN))
		else:
			p.add_choice("Dock %s" % ("an old freighter" if kind == "derelict" else "a new hull"), func(): state.hq_dock(kind))
	p.add_choice("Not now", func(): pass)
	game.ask(p)


# --- One slot ----------------------------------------------------------------

func _build_solid(side: VBoxContainer, slot: Dictionary) -> void:
	var hq := state.order.hq
	var col := game._scroller(side)
	var words: Array = CLEARING[hq.place(selected.z)]
	col.add_child(UiKit.section(words[0]))
	if slot["work"] != "":
		col.add_child(UiKit.entry("Ready in", "%d mo" % slot["months"], "next"))
		return
	col.add_child(UiKit.label(words[1], "Dim", true))
	var problem := state.hq_clear_problem(selected.x, selected.y, selected.z)
	if problem != "":
		side.add_child(_wrapped(UiKit.tinted(problem, UiKit.WARN, "", true)))
	side.add_child(UiKit.label(game._cost_text(hq.clear_cost(selected.y, selected.z)), "Dim"))
	side.add_child(game._primary(words[2], func(): state.hq_clear(selected.x, selected.y, selected.z), problem != "", problem))


func _build_open(side: VBoxContainer, slot: Dictionary) -> void:
	var hq := state.order.hq
	var col := game._scroller(side)
	if slot["work"] != "":
		col.add_child(UiKit.section(Hq.ROOMS[slot["work"]]["name"]))
		col.add_child(UiKit.entry("Finished in", "%d mo" % slot["months"], "next"))
		return
	game._keep_column(col, "hq build")
	col.add_child(UiKit.section("Build a room"))
	if hq.free_crews() == 0:
		col.add_child(UiKit.tinted("Every work crew is busy.", UiKit.WARN))
	for room: String in Hq.ROOMS:
		if room == Hq.HALL:
			continue
		var r: Dictionary = Hq.ROOMS[room]
		var problem := state.hq_build_problem(selected.x, selected.y, selected.z, room)
		var plate := UiKit.plate()
		col.add_child(plate[0])
		var head := HBoxContainer.new()
		plate[1].add_child(head)
		var name := UiKit.label(r["name"], "Value")
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name)
		head.add_child(game._button("Build", func(): state.hq_build(selected.x, selected.y, selected.z, room), problem != "", problem))
		plate[1].add_child(UiKit.label(r["about"], "Dim", true))
		var helped := hq.helpers(selected.x, selected.y, selected.z, room)
		var gives: String = r["unit"] % hq.room_output(selected.x, selected.y, selected.z, room, 1)
		plate[1].add_child(UiKit.tinted("%s here%s" % [gives, ", with help from next door" if helped > 0 else ""], UiKit.GOOD if helped > 0 else UiKit.TEXT, "", true))
		plate[1].add_child(UiKit.label("%s · %d a month to keep" % [game._cost_text(Hq.room_cost(room)), hq.room_upkeep(selected.z, room, 1)], "Caption", true))
		if not r["beside"].is_empty():
			plate[1].add_child(UiKit.label(_beside_text(r), "Caption", true))


func _beside_text(r: Dictionary) -> String:
	return "+%d for each %s next to it" % [r["bonus"], " or ".join(r["beside"].map(func(id): return Hq.ROOMS[id]["name"]))]


func _build_room(side: VBoxContainer, slot: Dictionary) -> void:
	var hq := state.order.hq
	var room: String = slot["room"]
	var r: Dictionary = Hq.ROOMS[room]
	var col := game._scroller(side)
	col.add_child(UiKit.section(r["name"], "level %d of %d" % [slot["level"], Hq.MAX_LEVEL]))
	col.add_child(UiKit.label(r["about"], "Dim", true))
	col.add_child(UiKit.entry("Gives", r["unit"] % hq.room_output(selected.x, selected.y, selected.z, room, slot["level"]), "hq", UiKit.BRASS))
	col.add_child(UiKit.entry("Costs to keep", "%d credits a month" % hq.room_upkeep(selected.z, room, slot["level"]), "credits"))
	if not r["beside"].is_empty():
		col.add_child(UiKit.label("%s. There %s now." % [_beside_text(r), "is 1" if hq.helpers(selected.x, selected.y, selected.z, room) == 1 \
			else "are %d" % hq.helpers(selected.x, selected.y, selected.z, room)], "Dim", true))
	if slot["work"] != "":
		col.add_child(UiKit.entry("Level %d in" % (slot["level"] + 1), "%d mo" % slot["months"], "next"))
		col.add_child(UiKit.label("It keeps working meanwhile.", "Dim", true))
	elif slot["level"] < Hq.MAX_LEVEL:
		var problem := state.hq_upgrade_problem(selected.x, selected.y, selected.z)
		col.add_child(UiKit.section("Level %d" % (slot["level"] + 1)))
		col.add_child(UiKit.entry("Gives", r["unit"] % hq.room_output(selected.x, selected.y, selected.z, room, slot["level"] + 1), "hq"))
		col.add_child(UiKit.label(game._cost_text(state.hq_upgrade_cost(selected.x, selected.y, selected.z)), "Dim"))
		if problem != "":
			side.add_child(_wrapped(UiKit.tinted(problem, UiKit.WARN, "", true)))
		side.add_child(game._primary("Upgrade", func(): state.hq_upgrade(selected.x, selected.y, selected.z), problem != "", problem))
	if room == Hq.BONDING:
		side.add_child(game._button("Go to Recruitment", game._open.bind("Recruitment")))
	elif room == Hq.SHIPYARD:
		side.add_child(game._button("Go to the Fleet page", game._open.bind("Fleet")))
	if room != Hq.HALL:
		var problem := state.hq_remove_problem(selected.x, selected.y, selected.z)
		side.add_child(game._button("Tear it out…", _ask_remove.bind(r["name"]), problem != "", problem))


func _ask_remove(room_name: String) -> void:
	var p := Prompt.new("Tear out the %s?" % room_name.to_lower(), "hq")
	p.add_line(UiKit.label("The space can be used for another room. Nothing you paid comes back.", "", true))
	p.add_choice("Tear it out", func(): state.hq_remove(selected.x, selected.y, selected.z))
	p.add_choice("Keep it", func(): pass)
	game.ask(p)
