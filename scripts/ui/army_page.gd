class_name ArmyPage
extends RefCounted
## The Army page: every cohort with its planned makeup and warriors, and the
## designer for the squads those plans are made of. The page is rebuilt on
## every change, so this object remembers what was open and selected.

const TABS := ["Cohorts", "Transfers", "Squad designs"]
const DIM := Color(1, 1, 1, 0.6)

var game: GameScreen
var state: GameState
var tab: int = 0
var selected_design: int = 1

var _scroll: Array[int] = [0, 0, 0]
## Number of the cohort that transfers go to.
var _transfer_to: int = 0


func _init(screen: GameScreen) -> void:
	game = screen
	state = screen.state


func build(body: VBoxContainer) -> void:
	body.add_child(game._tabs(TABS, tab, _open_tab))
	match tab:
		0: _build_cohorts(body)
		1: _build_transfers(body)
		2: _build_designs(body)


func _open_tab(i: int) -> void:
	tab = i
	game._refresh()


## A scrolling column that keeps its place when the page is rebuilt.
func _scroller(body: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	scroll.add_child(col)
	var slot := tab
	var place := _scroll[slot]
	# The column has no height until it is laid out.
	(func(): if is_instance_valid(scroll): scroll.scroll_vertical = place).call_deferred()
	scroll.get_v_scroll_bar().scrolling.connect(func(): _scroll[slot] = scroll.scroll_vertical)
	scroll.gui_input.connect(func(_e): _scroll[slot] = scroll.scroll_vertical)
	return col


func _text(text: String, colour := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = colour
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


# --- Cohorts -----------------------------------------------------------------

func _build_cohorts(body: VBoxContainer) -> void:
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 190)
	list.focus_mode = Control.FOCUS_NONE
	for c in state.order.cohorts:
		list.add_item("%s   %d/%d   %s" % [c.display_name(), c.strength(), c.capacity, game._cohort_where(c)])
		if c.number == game._selected_cohort:
			list.select(list.item_count - 1)
	# Deferred, since the page and this list are rebuilt: the list isn't done
	# with the click when it sends the signal.
	list.item_selected.connect(func(i):
		_scroll[0] = 0
		game._select_cohort(state.order.cohorts[i].number), CONNECT_DEFERRED)
	body.add_child(list)
	game._keep_place(list, "cohorts")
	var c := state.order.cohort(game._selected_cohort)
	if c == null:
		return

	var actions := HBoxContainer.new()
	body.add_child(actions)
	if c.is_aboard():
		actions.add_child(game._button("Select its ship", func(): game._select_ship(c.ship_id)))
		actions.add_child(game._button("Unload", func(): state.unload_cohort(c), state.cohort_in_transit(c)))
	actions.add_child(game._button("Transfer warriors", _open_tab.bind(1), c.strength() == 0))
	actions.add_child(game._button("Promote veterans", func(): state.promote_veterans(c), c.number == 1 or state.order.cohort(1) == null,
		"There is no First Cohort yet. It is founded on the HQ page." if state.order.cohort(1) == null else "Move this cohort's veterans into the First Cohort (both on the ground at the same world)."))
	var problem := state.dissolve_problem(c)
	actions.add_child(game._button("Dissolve…", _ask_dissolve.bind(c), problem != "", problem))

	var col := _scroller(body)
	_build_makeup(col, c)
	_build_roster(col, c)


func _ask_dissolve(c: Cohort) -> void:
	var p := Prompt.new("Dissolve the %s?" % c.display_name(), "army")
	var plan := state.dissolution_plan(c)
	if plan.is_empty():
		p.add_line(UiKit.label("It has no warriors. It is struck from the rolls.", "", true))
	else:
		p.add_line(UiKit.label("It is struck from the rolls, and its warriors join the cohorts with it:", "", true))
		for number in plan:
			p.add_line(UiKit.entry(state.order.cohort(number).display_name(), "+%d" % plan[number], "army"))
	if not c.equipment.is_empty():
		p.add_line(UiKit.label("Its weapons are broken up for half their materiel." if plan.is_empty() \
			else "Its weapons go to the cohort that takes the most warriors.", "Dim", true))
	p.add_line(UiKit.label("Raising a new cohort later costs %d credits." % state.raise_cohort_cost(), "Dim", true))
	p.add_choice("Dissolve it", func():
		game._selected_cohort = state.order.cohorts.filter(func(other): return other != c)[0].number
		state.dissolve_cohort(c))
	p.add_choice("Keep the cohort", func(): pass)
	game.ask(p)


# --- Transfers ---------------------------------------------------------------

## Pick warriors of one cohort and send them to another in the same place.
func _build_transfers(body: VBoxContainer) -> void:
	var from := state.order.cohort(game._selected_cohort)
	if from == null:
		return
	var sources := {}
	var targets := {}
	for c in state.order.cohorts:
		sources[c.number] = "%s   %d/%d   %s" % [c.display_name(), c.strength(), c.capacity, game._cohort_where(c)]
		if c != from and state.are_together(from, c):
			targets[c.number] = "%s   %d/%d   room for %d" % [c.display_name(), c.strength(), c.capacity, state.room_for_transfer(from, c)]
	body.add_child(_field("From", _choice(sources, from.number, func(n): game._select_cohort(n))))
	if targets.is_empty():
		body.add_child(_text("No other cohort is in the same place. Warriors can only move between cohorts at the same world or aboard the same ship.", DIM))
		return
	if not targets.has(_transfer_to):
		_transfer_to = targets.keys()[0]
	body.add_child(_field("To", _choice(targets, _transfer_to, func(n):
		_transfer_to = n
		game._refresh())))
	var to := state.order.cohort(_transfer_to)
	if to.number == 1:
		body.add_child(_text("Only veterans may join the First Cohort.", DIM))

	var able := from.warriors.filter(func(w): return to.number != 1 or w.is_veteran())
	able.sort_custom(func(a, b): return a.role < b.role or (a.role == b.role and a.months_service > b.months_service))
	var list := ItemList.new()
	list.select_mode = ItemList.SELECT_TOGGLE
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.focus_mode = Control.FOCUS_NONE
	for w in able:
		list.add_item(w.summary())

	var chosen := func() -> Array[Warrior]:
		var out: Array[Warrior] = []
		for i in list.get_selected_items():
			out.append(able[i])
		return out
	var move := game._primary("", func(): state.transfer_warriors(chosen.call(), from, to))
	var note := UiKit.label("", "Dim")
	var update := func():
		var picked: Array[Warrior] = chosen.call()
		var problem := state.transfer_problem(picked, from, to)
		move.text = "Move %d to the %s" % [picked.size(), to.display_name()]
		move.disabled = problem != ""
		note.text = problem if problem != "" else "The %s will have %d, the %s %d." % [
			from.display_name(), from.strength() - picked.size(), to.display_name(), to.strength() + picked.size()]
	list.multi_selected.connect(func(_i, _on): update.call())

	# Each button adds everyone of a kind to the choice, or takes them out again.
	var kinds := HFlowContainer.new()
	body.add_child(kinds)
	var add_kind := func(text: String, fits: Callable) -> void:
		var members := range(able.size()).filter(func(i): return fits.call(able[i]))
		if members.is_empty():
			return
		kinds.add_child(game._button("%s %d" % [text, members.size()], func():
			var all_in: bool = members.all(func(i): return list.is_selected(i))
			for i in members:
				if all_in:
					list.deselect(i)
				else:
					list.select(i, false)
			update.call()))
	add_kind.call("All", func(_w): return true)
	add_kind.call("Veterans", func(w): return w.is_veteran())
	for role in Warrior.Role.values():
		add_kind.call(Warrior.ROLE_NAMES[role], func(w): return w.role == role)
	add_kind.call("Wounded", func(w): return not w.is_fit())
	body.add_child(list)
	body.add_child(note)
	body.add_child(move)
	update.call()


# --- Makeup ------------------------------------------------------------------

func _build_makeup(col: VBoxContainer, c: Cohort) -> void:
	var limit := CohortPlan.max_squads(c)
	var full := c.planned_squads() >= limit
	var title := game._heading("Makeup: %d of %d squads planned" % [c.planned_squads(), limit])
	col.add_child(title)
	if c.makeup.is_empty():
		col.add_child(_text("No plan, so squads form by what each warrior is trained for. Add squads below to decide yourself.", DIM))
	for d in state.order.designs:
		var n: int = c.makeup.get(d.id, 0)
		var less := game._button("−", func(): state.plan_squads(c, d, n - 1), n == 0)
		var more := game._button("+", func(): state.plan_squads(c, d, n + 1), full,
			"The cohort has no room for another squad." if full else "")
		var count := Label.new()
		count.text = str(n)
		count.custom_minimum_size = Vector2(24, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for b in [less, more]:
			b.custom_minimum_size = Vector2(34, 0)
		var row := game._row("%s · %s" % [d.name, _kit_text(d)], [less, count, more])
		row.get_child(0).tooltip_text = "%s · %s" % [d.name, _kit_text(d)]
		row.get_child(0).mouse_filter = Control.MOUSE_FILTER_PASS
		row.get_child(0).modulate = Color.WHITE if n > 0 else DIM
		col.add_child(row)

	var buttons := HFlowContainer.new()
	col.add_child(buttons)
	var cost := state.equip_cost(c)
	if cost > 0:
		buttons.add_child(game._button("Issue weapons (%d materiel)" % cost, func(): state.equip_cohort(c),
			cost > state.order.materiel, "Until then these squads carry standard arms. The weapons stay with the cohort for good."))
	buttons.add_child(game._button("Copy to other cohorts", func(): _copy_plan(c), c.number == 1 or c.makeup.is_empty(),
		"Give every other regular cohort this makeup. Each still needs its own weapons."))
	buttons.add_child(game._button("Clear plan", func(): state.clear_plan(c), c.makeup.is_empty()))

	if cost > state.order.materiel:
		col.add_child(_text("Not enough materiel for its weapons: %d of %d." % [state.order.materiel, cost], Color(GameScreen.WARN)))
	var missing := CohortPlan.shortfall(c, state.order.designs)
	if missing.has(Warrior.Role.STRAINKEEPER):
		col.add_child(_text("Strainkeepers missing: %d. They can't be retrained from the line." % missing[Warrior.Role.STRAINKEEPER], Color(GameScreen.WARN)))
		missing.erase(Warrior.Role.STRAINKEEPER)
	if not missing.is_empty():
		var parts: Array[String] = []
		for role in missing:
			parts.append("%d %s" % [missing[role], Warrior.ROLE_NAMES[role]])
		col.add_child(_text("Still to train: %s. Up to %d warriors retrain each month." % [", ".join(parts), GameState.RETRAIN_PER_MONTH], Color(GameScreen.WARN)))

	var squads := CohortPlan.muster(c, state.order.designs)
	if squads.is_empty():
		return
	var lines: Array[String] = []
	for s in squads:
		var line := "%s · %d" % [s["name"], s["warriors"].size()]
		var kit := _gear_names(s["weapon"], s["specialist"])
		if kit != "":
			line += " · " + kit
		var old_hands: int = s["warriors"].filter(func(w): return w.is_veteran()).size()
		if old_hands > 0:
			line += " · %d veteran%s, +%d%% damage" % [old_hands, "" if old_hands == 1 else "s",
				roundi(CombatData.load_default().rule("veteran_bonus") * old_hands / s["warriors"].size())]
		lines.append(line)
	var field := game._heading("Would take the field today")
	col.add_child(field)
	col.add_child(_text("\n".join(lines)))


func _copy_plan(c: Cohort) -> void:
	var n := state.copy_plan(c)
	game.show_toast("%d cohorts now share the makeup of the %s." % [n, c.display_name()])


func _build_roster(col: VBoxContainer, c: Cohort) -> void:
	var veterans := 0
	for w in c.warriors:
		if w.is_veteran():
			veterans += 1
	var title := game._heading("Warriors: %d fit of %d, %d veterans" % [c.fit_strength(), c.strength(), veterans])
	col.add_child(title)
	if c.strength() == 0:
		col.add_child(_text("This cohort exists only on the rolls. Novices will fill it.", DIM))
		return
	var names: Array[String] = []
	for w in c.warriors:
		names.append(w.summary())
	col.add_child(_text("\n".join(names)))


# --- Squad designs -----------------------------------------------------------

func _build_designs(body: VBoxContainer) -> void:
	var designs := state.order.designs
	if state.order.design(selected_design) == null and not designs.is_empty():
		selected_design = designs[0].id
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 190)
	list.focus_mode = Control.FOCUS_NONE
	for i in designs.size():
		list.add_item(_design_line(designs[i]))
		if designs[i].id == selected_design:
			list.select(i)
	list.item_selected.connect(func(i):
		selected_design = designs[i].id
		game._refresh(), CONNECT_DEFERRED)
	body.add_child(list)
	game._keep_place(list, "designs")

	var d := state.order.design(selected_design)
	var row := HBoxContainer.new()
	body.add_child(row)
	row.add_child(game._button("New design", _add_design.bind(null)))
	row.add_child(game._button("Duplicate", _add_design.bind(d), d == null))
	row.add_child(game._button("Delete", func(): state.remove_design(d), d == null or designs.size() == 1,
		"Also takes these squads out of every cohort's plan."))
	if d:
		_build_editor(_scroller(body), d, list)


func _add_design(from: SquadDesign) -> void:
	# Select it before the page rebuilds.
	var id := 1
	for d in state.order.designs:
		id = maxi(id, d.id + 1)
	selected_design = id
	state.add_design(from)


func _design_line(d: SquadDesign) -> String:
	var used := 0
	for c in state.order.cohorts:
		used += c.makeup.get(d.id, 0)
	return "%s · %s%s" % [d.name, _kit_text(d), "   ×%d" % used if used > 0 else ""]


func _build_editor(col: VBoxContainer, d: SquadDesign, list: ItemList) -> void:
	var data := CombatData.load_default()
	var name_edit := LineEdit.new()
	name_edit.text = d.name
	name_edit.max_length = 28
	# Renaming doesn't rebuild the page, which would take away the cursor.
	name_edit.text_changed.connect(func(text):
		d.name = text.strip_edges() if text.strip_edges() != "" else data.units[d.type]["name"]
		list.set_item_text(state.order.designs.find(d), _design_line(d)))
	name_edit.text_submitted.connect(func(_t): name_edit.release_focus())
	col.add_child(_field("Name", name_edit))

	var types := {}
	for t in SquadDesign.TYPES:
		types[t] = data.units[t]["name"]
	col.add_child(_field("Squad", _choice(types, d.type, func(t): _change_type(d, t))))

	var weapons := {"": "Standard arms"}
	var options := data.weapons_for(d.type)
	for id in options:
		weapons[id] = "%s (%d materiel)" % [options[id]["name"], options[id]["cost"]]
	col.add_child(_field("Weapons", _choice(weapons, d.weapon,
		func(w): state.edit_design(d, d.type, w, d.specialist), options.is_empty())))
	if d.weapon != "":
		col.add_child(_text(options[d.weapon]["about"], DIM))

	var experts := {"": "None"}
	for id in data.specialists:
		experts[id] = data.specialists[id]["name"]
	col.add_child(_field("Specialist", _choice(experts, d.specialist,
		func(s): state.edit_design(d, d.type, d.weapon, s))))
	if d.specialist != "":
		col.add_child(_text("%s Takes one of the squad's eight places." % data.specialists[d.specialist]["about"], DIM))

	col.add_child(HSeparator.new())
	var plain := BattleUnit.create(data, d.type)
	var fitted := BattleUnit.create(data, d.type)
	fitted.fit_out(data, d.weapon, d.specialist)
	var stats := game._rich()
	stats.fit_content = true
	stats.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stats.text = _stats_text(plain, fitted)
	col.add_child(stats)


func _change_type(d: SquadDesign, type: String) -> void:
	var data := CombatData.load_default()
	if d.name == data.units[d.type]["name"] or d.name == "New squad":
		d.name = data.units[type]["name"]
	state.edit_design(d, type, d.weapon, d.specialist)


func _field(label: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(90, 0)
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


## A dropdown over {id: label} that reports the chosen id.
func _choice(options: Dictionary, current: Variant, picked: Callable, disabled := false) -> OptionButton:
	var b := OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = disabled
	var ids := options.keys()
	for id in ids:
		b.add_item(options[id])
	b.select(maxi(0, ids.find(current)))
	b.item_selected.connect(func(i): picked.call(ids[i]))
	return b


# --- Descriptions ------------------------------------------------------------

func _gear_names(weapon: String, specialist: String) -> String:
	var data := CombatData.load_default()
	var parts: Array[String] = []
	if weapon != "":
		parts.append(data.weapon(weapon)["name"])
	if specialist != "":
		parts.append(data.specialists[specialist]["name"])
	return " + ".join(parts)


func _kit_text(d: SquadDesign) -> String:
	var type_name: String = CombatData.load_default().units[d.type]["name"]
	var kit := _gear_names(d.weapon, d.specialist)
	if kit == "":
		return "standard arms" if d.name == type_name else type_name
	return kit if d.name == type_name else "%s, %s" % [type_name, kit]


## The squad's numbers, with what the design changed marked against standard.
func _stats_text(plain: BattleUnit, fitted: BattleUnit) -> String:
	var t := "[b]At full strength[/b] (standard in brackets)\n"
	t += "Armour %s · Move %s · Health %d\n" % [_versus(fitted.armour(), plain.armour()), _versus(fitted.move(), plain.move()), fitted.max_hp]
	var r := fitted.ranged()
	var pr := plain.ranged()
	if fitted.has_ranged():
		t += "Ranged: power %s, range %s%s\n" % [_versus(r["power"], pr["power"]), _versus(r["range"], pr["range"]), _weapon_notes(r)]
	else:
		t += "Ranged: none\n"
	t += "Melee: power %s%s\n" % [_versus(fitted.melee()["power"], plain.melee()["power"]), _weapon_notes(fitted.melee())]
	if fitted.has_trait("heal"):
		t += "Heals %d health a turn instead of attacking\n" % fitted.heal_amount(CombatData.load_default())
	return t


func _versus(now: float, before: float) -> String:
	if roundi(now) == roundi(before):
		return str(roundi(now))
	return "[color=%s]%d[/color] (%d)" % [GameScreen.GOOD if now > before else GameScreen.BAD, roundi(now), roundi(before)]


func _weapon_notes(w: Dictionary) -> String:
	var t := ""
	if int(w.get("min_range", 0)) > 0:
		t += ", not closer than %d" % w["min_range"]
	if w.get("indirect", false):
		t += ", indirect"
	if w.get("anti_vehicle", false):
		t += ", anti-vehicle"
	if w.get("ignores_cover", false):
		t += ", ignores cover"
	if w.get("ignores_evasion", false):
		t += ", ignores evasion"
	for victim in w.get("bonus_vs", {}):
		t += ", ×%s against the %s" % [w["bonus_vs"][victim], String(victim).capitalize()]
	return t
