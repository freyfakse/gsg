class_name GameScreen
extends HBoxContainer
## The main game view: the sector map on the left, the order's panels on the right.

signal new_campaign_requested

var state: GameState

var _map: SectorMap
var _header: RichTextLabel
var _tabs: TabContainer
var _end_turn: Button

# Order tab
var _cohort_list: ItemList
var _cohort_detail: RichTextLabel
var _send_button: Button
var _promote_button: Button
var _raise_button: Button
# Recruitment tab
var _recruit_info: RichTextLabel
var _trials: OptionButton
var _bond_count: SpinBox
var _bond_button: Button
# World tab
var _world_info: RichTextLabel
# Chronicle tab
var _chronicle: RichTextLabel

var _selected_cohort: int = 1


func setup(game_state: GameState) -> void:
	state = game_state
	_build()
	state.changed.connect(_refresh)
	_map.selected_world = state.order.home_world
	_refresh()


func _build() -> void:
	add_theme_constant_override("separation", 0)

	_map = SectorMap.new()
	_map.state = state
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.world_selected.connect(_on_world_selected)
	add_child(_map)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	_header = _rich(0)
	_header.fit_content = true
	_header.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.add_child(_header)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)
	_tabs.add_child(_build_order_tab())
	_tabs.add_child(_build_recruitment_tab())
	_tabs.add_child(_build_world_tab())
	_tabs.add_child(_build_chronicle_tab())

	var bottom := HBoxContainer.new()
	col.add_child(bottom)
	var restart := Button.new()
	restart.text = "New campaign"
	restart.pressed.connect(func(): new_campaign_requested.emit())
	bottom.add_child(restart)
	_end_turn = Button.new()
	_end_turn.text = "End month"
	_end_turn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_turn.custom_minimum_size = Vector2(0, 40)
	_end_turn.pressed.connect(_on_end_turn)
	bottom.add_child(_end_turn)


func _rich(min_height: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.custom_minimum_size = Vector2(0, min_height)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return r


func _build_order_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Order"
	_cohort_list = ItemList.new()
	_cohort_list.custom_minimum_size = Vector2(0, 220)
	_cohort_list.item_selected.connect(_on_cohort_selected)
	box.add_child(_cohort_list)

	var actions := HBoxContainer.new()
	box.add_child(actions)
	_send_button = Button.new()
	_send_button.pressed.connect(_on_send)
	actions.add_child(_send_button)
	_promote_button = Button.new()
	_promote_button.text = "Promote veterans"
	_promote_button.tooltip_text = "Move this cohort's veterans into the First Cohort (same world only)."
	_promote_button.pressed.connect(_on_promote)
	actions.add_child(_promote_button)

	_cohort_detail = _rich(120)
	box.add_child(_cohort_detail)

	_raise_button = Button.new()
	_raise_button.text = "Raise a new cohort (%d credits)" % GameState.RAISE_COHORT_COST
	_raise_button.tooltip_text = "The Charter allows %d cohorts. More is possible, but costs standing every month." % GameState.SIZE_CAP_COHORTS
	_raise_button.pressed.connect(func(): state.raise_cohort())
	box.add_child(_raise_button)
	return box


func _build_recruitment_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Recruitment"
	_recruit_info = _rich(200)
	box.add_child(_recruit_info)

	var trials_row := HBoxContainer.new()
	box.add_child(trials_row)
	var tl := Label.new()
	tl.text = "Trials"
	trials_row.add_child(tl)
	_trials = OptionButton.new()
	for t in Order.TRIAL_NAMES:
		_trials.add_item(t)
	_trials.tooltip_text = "Harsher trials give fewer candidates, but they survive bonding more often."
	_trials.item_selected.connect(func(i): state.set_trials(i as Order.Trials))
	trials_row.add_child(_trials)

	var bond_row := HBoxContainer.new()
	box.add_child(bond_row)
	_bond_count = SpinBox.new()
	_bond_count.min_value = 1
	_bond_count.max_value = 60
	_bond_count.value = 5
	bond_row.add_child(_bond_count)
	_bond_button = Button.new()
	_bond_button.text = "Bond candidates"
	_bond_button.tooltip_text = "Each bonding uses one Vael culture. Some candidates do not survive."
	_bond_button.pressed.connect(func(): state.bond_candidates(int(_bond_count.value)))
	bond_row.add_child(_bond_button)
	return box


func _build_world_tab() -> Control:
	_world_info = _rich(200)
	_world_info.name = "World"
	return _world_info


func _build_chronicle_tab() -> Control:
	_chronicle = _rich(200)
	_chronicle.name = "Chronicle"
	return _chronicle


# --- Refresh -----------------------------------------------------------------

func _refresh() -> void:
	_refresh_header()
	_refresh_order()
	_refresh_recruitment()
	_refresh_world()
	_refresh_chronicle()
	_map.selected_cohort = _selected_cohort
	_map.queue_redraw()


func _refresh_header() -> void:
	var o := state.order
	var t := "[font_size=22][color=#%s]■[/color] %s[/font_size]\n" % [o.colour.to_html(false), o.name]
	t += "%s\n" % state.date_string()
	t += "Warriors [b]%d[/b] · Novices %d · Candidates %d\n" % [o.total_warriors(), o.novices.size(), o.candidates.size()]
	t += "Vael cultures [b]%d[/b] (%s) · Credits [b]%d[/b] · Materiel %d · Renown %d\n" % [
		o.vael_cultures, o.strain_name(), o.credits, o.materiel, o.renown]
	t += "Charter standing [b]%d[/b]" % roundi(o.charter_standing)
	for clause in state.charter_clauses():
		if clause["status"] != "kept":
			t += "  [color=#e06c5a]%s: %s[/color]" % [clause["name"], clause["status"]]
	if o.total_warriors() < GameState.HARMLESS_BELOW:
		t += "\n[color=#8fbf7f]The order looks harmless; the Assembly warms to it.[/color]"
	if o.oathbreaker:
		t += "\n[color=#e06c5a][b]Charter revoked. The order is Oathbreaker.[/b][/color]"
	_header.text = t


func _refresh_order() -> void:
	_cohort_list.clear()
	for c in state.order.cohorts:
		var where := state.sector.get_world(c.location).name
		if c.is_travelling():
			where = "to %s, %d mo" % [state.sector.get_world(c.destination).name, c.months_to_arrive]
		_cohort_list.add_item("%s   %d/%d   %s" % [c.display_name(), c.strength(), c.capacity, where])
	var idx := _selected_cohort - 1
	if idx >= 0 and idx < _cohort_list.item_count:
		_cohort_list.select(idx)

	var c := state.order.cohort(_selected_cohort)
	if c == null:
		return
	var target := state.sector.get_world(_map.selected_world)
	_send_button.text = "Send to %s" % (target.name if target else "...")
	_send_button.disabled = c.is_travelling() or target == null or target.id == c.location or c.strength() == 0
	_promote_button.disabled = c.number == 1
	_raise_button.disabled = state.order.credits < GameState.RAISE_COHORT_COST

	var t := "[b]%s[/b] · %d fit of %d · %d veterans\n" % [c.display_name(), c.fit_strength(), c.strength(), _veterans(c)]
	var shown := 0
	for w in c.warriors:
		t += w.summary() + "\n"
		shown += 1
		if shown >= 150:
			t += "..."
			break
	if c.strength() == 0:
		t += "[i]This cohort exists only on the rolls. Novices will fill it.[/i]"
	_cohort_detail.text = t


func _veterans(c: Cohort) -> int:
	var n := 0
	for w in c.warriors:
		if w.is_veteran():
			n += 1
	return n


func _refresh_recruitment() -> void:
	var o := state.order
	_trials.selected = o.trials
	var barren := o.strain == CampaignSettings.Strain.BARREN
	_bond_button.disabled = barren or o.candidates.is_empty() or o.vael_cultures == 0
	var t := "[b]Vael strain:[/b] %s\n" % o.strain_name()
	if barren:
		t += "[color=#e06c5a]The line is barren. No candidate can be bonded; every death is final.[/color]\n"
	t += "[b]Vael cultures:[/b] %d (%d Strainkeepers tending them)\n" % [o.vael_cultures, o.count_role(Warrior.Role.STRAINKEEPER)]
	t += "[b]Candidates waiting:[/b] %d\n" % o.candidates.size()
	t += "[b]Novitiate:[/b] %d novices" % o.novices.size()
	if not o.novices.is_empty():
		var soonest := 999
		for n in o.novices:
			soonest = mini(soonest, n["months_left"])
		t += ", the next finish in %d months" % soonest
	t += "\n\n[b]Recruiting worlds[/b]\n"
	for w in state.sector.all_worlds():
		if w.recruiting:
			var note := "" if w.loyalty >= 30.0 and not w.in_bloom else " [color=#e06c5a](sending none)[/color]"
			t += "%s · %s · %dM people%s\n" % [w.name, w.culture, w.population, note]
	_recruit_info.text = t


func _refresh_world() -> void:
	var w := state.sector.get_world(_map.selected_world)
	if w == null:
		_world_info.text = "Click a world on the map."
		return
	var t := "[font_size=20]%s[/font_size]\n" % w.name
	t += "Culture: %s · Population: %d million\n" % [w.culture, w.population]
	t += "Loyalty: %d · Threat: %s\n" % [roundi(w.loyalty), w.threat_label()]
	t += "Recruiting world: %s\n" % ("yes" if w.recruiting else "no")
	if w.id == state.order.home_world:
		t += "[color=#%s]The order's home.[/color]\n" % state.order.colour.to_html(false)
	t += "\n[b]Lanes[/b]\n"
	for n in state.sector.neighbours(w.id):
		var lane := state.sector.lane_between(w.id, n)
		t += "%s · %s · %d months\n" % [state.sector.get_world(n).name, lane["kind"], state.sector.lane_months(lane)]
	t += "\n[b]Cohorts here[/b]\n"
	var any := false
	for c in state.order.cohorts:
		if not c.is_travelling() and c.location == w.id and c.strength() > 0:
			t += "%s (%d)\n" % [c.display_name(), c.strength()]
			any = true
	if not any:
		t += "None\n"
	if w.has_threat() and not w.in_bloom:
		t += "\n[i]Station cohorts here to push the threat back. Expect losses.[/i]"
	_world_info.text = t


func _refresh_chronicle() -> void:
	var lines := state.chronicle.duplicate()
	lines.reverse()
	_chronicle.text = "\n".join(lines.slice(0, 200))


# --- Input -------------------------------------------------------------------

func _on_world_selected(_id: String) -> void:
	_refresh()


func _on_cohort_selected(index: int) -> void:
	_selected_cohort = index + 1
	_refresh()


func _on_send() -> void:
	var c := state.order.cohort(_selected_cohort)
	if c:
		state.move_cohort(c, _map.selected_world)


func _on_promote() -> void:
	var c := state.order.cohort(_selected_cohort)
	if c:
		state.promote_veterans(c)


func _on_end_turn() -> void:
	state.end_turn()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and event is InputEventKey and event.keycode == KEY_SPACE:
		state.end_turn()
