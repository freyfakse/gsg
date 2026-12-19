class_name GameScreen
extends Control
## The main game view: the sector map fills the screen, a banner along the top
## shows the order's state and opens management pages on the left, a card on
## the right describes the selected world.

const PAGES := ["HQ", "Army", "Recruitment", "Diplomacy", "Charter", "Chronicle"]
const PAGE_TITLES := {
	"HQ": "Headquarters",
	"Army": "Army overview",
	"Recruitment": "Recruitment",
	"Diplomacy": "Diplomacy",
	"Charter": "The Charter of Arms",
	"Chronicle": "Chronicle",
}
const BAD := "#e06c5a"
const GOOD := "#8fbf7f"
const WARN := "#e0b05a"

var state: GameState
var open_page: String = ""

var _map: SectorMap
var _crest: ColorRect
var _title: Label
var _date: Label
var _stats: Dictionary = {}  # key -> Label
var _page_buttons: Dictionary = {}  # page -> Button
var _page_panel: PanelContainer
var _page_title: Label
var _page_body: VBoxContainer
var _world_card: RichTextLabel
var _world_send: Button

var _selected_cohort: int = 1
var _bond_count: int = 5


func setup(game_state: GameState) -> void:
	state = game_state
	_build()
	state.changed.connect(_refresh)
	_map.selected_world = state.order.home_world
	_refresh()


## Closes the open page. Returns false if no page was open.
func close_page() -> bool:
	if open_page == "":
		return false
	_open(open_page)
	return true


# --- Layout ------------------------------------------------------------------

func _build() -> void:
	_map = SectorMap.new()
	_map.state = state
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.offset_top = 64
	_map.offset_right = -356
	_map.world_selected.connect(func(_id): _refresh())
	_map.cohort_selected.connect(func(n):
		_selected_cohort = n
		_refresh())
	_map.move_ordered.connect(func(world_id):
		var c := state.order.cohort(_selected_cohort)
		if c and _can_send(c, state.sector.get_world(world_id)):
			state.move_cohort(c, world_id))
	add_child(_map)

	_build_banner()
	_build_page_panel()
	_build_world_card()

	var end_turn := Button.new()
	end_turn.text = "End month  (Space)"
	end_turn.custom_minimum_size = Vector2(340, 48)
	end_turn.add_theme_font_size_override("font_size", 18)
	end_turn.pressed.connect(func(): state.end_turn())
	add_child(end_turn)
	end_turn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	end_turn.offset_left = -352
	end_turn.offset_top = -60
	end_turn.offset_right = -12
	end_turn.offset_bottom = -12

	var hint := Label.new()
	hint.text = "Esc: menu"
	hint.modulate = Color(1, 1, 1, 0.45)
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 12
	hint.offset_top = -30


func _build_banner() -> void:
	var bar := PanelContainer.new()
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 64
	bar.add_theme_stylebox_override("panel", _panel_style(true))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	bar.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)

	_crest = ColorRect.new()
	_crest.custom_minimum_size = Vector2(34, 34)
	_crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_crest)
	var name_box := VBoxContainer.new()
	name_box.alignment = BoxContainer.ALIGNMENT_CENTER
	name_box.add_theme_constant_override("separation", 0)
	row.add_child(name_box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 18)
	name_box.add_child(_title)
	_date = Label.new()
	_date.modulate = Color(1, 1, 1, 0.65)
	name_box.add_child(_date)

	row.add_child(VSeparator.new())
	for key in ["warriors", "vael", "credits", "materiel", "renown", "standing"]:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		_stats[key] = l

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	for page in PAGES:
		var b := Button.new()
		b.text = page
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 42)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_open.bind(page))
		row.add_child(b)
		_page_buttons[page] = b


func _build_page_panel() -> void:
	_page_panel = PanelContainer.new()
	add_child(_page_panel)
	_page_panel.anchor_top = 0.0
	_page_panel.anchor_bottom = 1.0
	_page_panel.offset_left = 12
	_page_panel.offset_top = 76
	_page_panel.offset_right = 532
	_page_panel.offset_bottom = -40
	_page_panel.visible = false
	_page_panel.add_theme_stylebox_override("panel", _panel_style())
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	_page_panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_page_title = Label.new()
	_page_title.add_theme_font_size_override("font_size", 22)
	_page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_page_title)
	var close := Button.new()
	close.text = "×"
	close.custom_minimum_size = Vector2(36, 36)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_page)
	head.add_child(close)
	_page_body = VBoxContainer.new()
	_page_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", 8)
	col.add_child(_page_body)


func _build_world_card() -> void:
	var card := PanelContainer.new()
	add_child(card)
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 0.0
	card.anchor_bottom = 1.0
	card.offset_left = -352
	card.offset_right = -12
	card.offset_top = 76
	card.offset_bottom = -72
	card.add_theme_stylebox_override("panel", _panel_style())
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	card.add_child(margin)
	var col := VBoxContainer.new()
	margin.add_child(col)
	_world_card = _rich()
	col.add_child(_world_card)
	_world_send = Button.new()
	_world_send.focus_mode = Control.FOCUS_NONE
	_world_send.pressed.connect(_send_selected_cohort)
	col.add_child(_world_send)


static func _panel_style(bottom_border := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.15)
	sb.border_color = Color(0.3, 0.33, 0.4)
	if bottom_border:
		sb.border_width_bottom = 1
	else:
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
	return sb


func _rich() -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return r


func _button(text: String, action: Callable, disabled := false, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func _open(page: String) -> void:
	open_page = "" if open_page == page else page
	_refresh()


# --- Refresh -----------------------------------------------------------------

func _refresh() -> void:
	_refresh_banner()
	_refresh_page()
	_refresh_world_card()
	_map.selected_cohort = _selected_cohort
	_map.queue_redraw()


func _refresh_banner() -> void:
	var o := state.order
	_crest.color = o.colour
	_title.text = o.name
	_date.text = state.date_string()
	_stats["warriors"].text = "Warriors %d" % o.total_warriors()
	_stats["warriors"].tooltip_text = "%d novices, %d candidates waiting" % [o.novices.size(), o.candidates.size()]
	_stats["vael"].text = "Vael %d" % o.vael_cultures
	_stats["vael"].tooltip_text = "Vael cultures (%s strain), about %.1f grown per year" % [o.strain_name(), state.vael_per_year()]
	var net := state.monthly_tithe() - state.monthly_upkeep()
	_stats["credits"].text = "Credits %d (%+d)" % [o.credits, net]
	_stats["credits"].tooltip_text = "Tithe %d, upkeep %d per month" % [state.monthly_tithe(), state.monthly_upkeep()]
	_stats["materiel"].text = "Materiel %d" % o.materiel
	_stats["renown"].text = "Renown %d" % o.renown
	_stats["standing"].text = "Standing %d" % roundi(o.charter_standing)
	_stats["standing"].tooltip_text = "Charter standing. Sets the Assembly's tithe; at 0 the order becomes Oathbreaker."
	_stats["standing"].modulate = Color(BAD) if o.charter_standing < 25.0 or o.oathbreaker else Color.WHITE
	for page in PAGES:
		_page_buttons[page].button_pressed = page == open_page


func _refresh_page() -> void:
	_page_panel.visible = open_page != ""
	for child in _page_body.get_children():
		_page_body.remove_child(child)
		child.queue_free()
	if open_page == "":
		return
	_page_title.text = PAGE_TITLES[open_page]
	match open_page:
		"HQ": _page_hq()
		"Army": _page_army()
		"Recruitment": _page_recruitment()
		"Diplomacy": _page_diplomacy()
		"Charter": _page_charter()
		"Chronicle": _page_chronicle()


func _page_hq() -> void:
	var o := state.order
	var home := state.sector.get_world(o.home_world).name
	var t := ""
	if o.base == CampaignSettings.Base.FLEET:
		t += "Fleet-based. The fortress-ship lies at anchor over [b]%s[/b].\n\n" % home
	else:
		t += "Homeworld: [b]%s[/b].\n\n" % home
	t += "[b]Monthly ledger[/b]\n"
	t += "Assembly tithe  +%d\n" % state.monthly_tithe()
	t += "Upkeep  -%d\n" % state.monthly_upkeep()
	t += "Net  [b]%+d[/b] credits · Materiel %+d\n\n" % [state.monthly_tithe() - state.monthly_upkeep(), state.monthly_materiel()]
	t += "[b]Vael[/b]\n%d cultures in store, %s strain, about %.1f grown per year by %d Strainkeepers.\n\n" % [
		o.vael_cultures, o.strain_name().to_lower(), state.vael_per_year(), o.count_role(Warrior.Role.STRAINKEEPER)]
	t += "[b]Strength[/b]\n%d warriors in %d cohorts · %d novices · %d candidates\n" % [
		o.total_warriors(), o.cohorts.size(), o.novices.size(), o.candidates.size()]
	for c in o.cohorts:
		var filled := roundi(20.0 * c.strength() / c.capacity)
		t += "[code]%-4s %s%s[/code] %d/%d\n" % [str(c.number), "█".repeat(filled), "░".repeat(20 - filled), c.strength(), c.capacity]
	var info := _rich()
	info.text = t
	_page_body.add_child(info)
	_page_body.add_child(_button("Raise a new cohort (%d credits)" % GameState.RAISE_COHORT_COST,
		func(): state.raise_cohort(), o.credits < GameState.RAISE_COHORT_COST,
		"The Charter allows %d cohorts. More is possible, but costs standing every month." % GameState.SIZE_CAP_COHORTS))


func _page_army() -> void:
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 250)
	list.focus_mode = Control.FOCUS_NONE
	for c in state.order.cohorts:
		var where := state.sector.get_world(c.location).name
		if c.is_travelling():
			where = "to %s, %d mo" % [state.sector.get_world(c.destination).name, c.months_to_arrive]
		list.add_item("%s   %d/%d   %s" % [c.display_name(), c.strength(), c.capacity, where])
	if _selected_cohort - 1 < list.item_count:
		list.select(_selected_cohort - 1)
	list.item_selected.connect(func(i):
		_selected_cohort = i + 1
		_refresh())
	_page_body.add_child(list)

	var c := state.order.cohort(_selected_cohort)
	if c == null:
		return
	var actions := HBoxContainer.new()
	_page_body.add_child(actions)
	var target := state.sector.get_world(_map.selected_world)
	actions.add_child(_button("Send to %s" % target.name, _send_selected_cohort, not _can_send(c, target)))
	actions.add_child(_button("Promote veterans", func(): state.promote_veterans(c), c.number == 1,
		"Move this cohort's veterans into the First Cohort (both must be at the same world)."))

	var veterans := 0
	for w in c.warriors:
		if w.is_veteran():
			veterans += 1
	var t := "[b]%s[/b] · %d fit of %d · %d veterans\n" % [c.display_name(), c.fit_strength(), c.strength(), veterans]
	if c.strength() == 0:
		t += "[i]This cohort exists only on the rolls. Novices will fill it.[/i]"
	for i in mini(c.warriors.size(), 150):
		t += c.warriors[i].summary() + "\n"
	var detail := _rich()
	detail.text = t
	_page_body.add_child(detail)


func _page_recruitment() -> void:
	var o := state.order
	var barren := o.strain == CampaignSettings.Strain.BARREN
	var t := "[b]Vael strain:[/b] %s\n" % o.strain_name()
	if barren:
		t += "[color=%s]The line is barren. No candidate can be bonded; every death is final.[/color]\n" % BAD
	t += "[b]Vael cultures:[/b] %d\n" % o.vael_cultures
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
			var note := "" if w.loyalty >= 30.0 and not w.in_bloom else " [color=%s](sending none)[/color]" % BAD
			t += "%s · %s · %dM people%s\n" % [w.name, w.culture, w.population, note]
	var info := _rich()
	info.text = t
	_page_body.add_child(info)

	var trials_row := HBoxContainer.new()
	_page_body.add_child(trials_row)
	var tl := Label.new()
	tl.text = "Trials"
	trials_row.add_child(tl)
	var trials := OptionButton.new()
	for trial_name in Order.TRIAL_NAMES:
		trials.add_item(trial_name)
	trials.selected = o.trials
	trials.tooltip_text = "Harsher trials give fewer candidates, but they survive bonding more often."
	trials.item_selected.connect(func(i): state.set_trials(i as Order.Trials))
	trials_row.add_child(trials)

	var bond_row := HBoxContainer.new()
	_page_body.add_child(bond_row)
	var count := SpinBox.new()
	count.min_value = 1
	count.max_value = 60
	count.value = _bond_count
	count.value_changed.connect(func(v): _bond_count = int(v))
	bond_row.add_child(count)
	bond_row.add_child(_button("Bond candidates", func(): state.bond_candidates(_bond_count),
		barren or o.candidates.is_empty() or o.vael_cultures == 0,
		"Each bonding uses one Vael culture. Some candidates do not survive."))


func _page_diplomacy() -> void:
	var o := state.order
	var t := "[b]Reach Concord Assembly[/b]  %s\n" % _opinion_text(o.charter_standing)
	t += "Your employer. Its opinion is your Charter standing; see the Charter page.\n\n"
	for id in Factions.ORDER:
		var info: Dictionary = Factions.INFO[id]
		t += "[b]%s[/b]  %s\n" % [info["name"], _opinion_text(o.opinions[id])]
		t += "%s\n[i]Wants: %s[/i]\n\n" % [info["about"], info["wants"]]
	t += "[color=#9aa3b0]Envoys, contracts and treaties come with the diplomacy milestone. For now, opinions move with what the order does in the field.[/color]"
	var info_label := _rich()
	info_label.text = t
	_page_body.add_child(info_label)


func _opinion_text(opinion: float) -> String:
	var colour := GOOD if opinion >= 60.0 else (BAD if opinion < 40.0 else WARN)
	var filled := roundi(opinion / 10.0)
	return "[color=%s][code]%s%s[/code] %d · %s[/color]" % [
		colour, "█".repeat(filled), "░".repeat(10 - filled), roundi(opinion), Factions.attitude(opinion)]


func _page_charter() -> void:
	var o := state.order
	var t := "Charter standing [b]%d[/b] of 100.\n" % roundi(o.charter_standing)
	t += "The Assembly's tithe scales with standing (%d credits a month now). At 0 the Charter is revoked and the order becomes Oathbreaker.\n" % state.monthly_tithe()
	if o.oathbreaker:
		t += "[color=%s][b]The Charter has been revoked.[/b][/color]\n" % BAD
	if o.total_warriors() < GameState.HARMLESS_BELOW:
		t += "[color=%s]With fewer than %d warriors the order looks harmless, and the Assembly warms to it.[/color]\n" % [GOOD, GameState.HARMLESS_BELOW]
	t += "\n"
	for clause in state.charter_clauses():
		var colour := GOOD
		match clause["status"]:
			"strained": colour = WARN
			"broken": colour = BAD
		t += "[b]%s[/b]  [color=%s]%s[/color]\n" % [clause["name"], colour, clause["status"]]
		if clause["note"] != "":
			t += "[i]%s[/i]\n" % clause["note"]
		t += "%s\n\n" % clause["effect"]
	var info := _rich()
	info.text = t
	_page_body.add_child(info)


func _page_chronicle() -> void:
	var lines := state.chronicle.duplicate()
	lines.reverse()
	var info := _rich()
	info.text = "\n".join(lines.slice(0, 300))
	_page_body.add_child(info)


func _refresh_world_card() -> void:
	var w := state.sector.get_world(_map.selected_world)
	if w == null:
		_world_card.text = "Click a world on the map."
		_world_send.visible = false
		return
	var t := "[font_size=20]%s[/font_size]\n" % w.name
	t += "%s · %d million people\n" % [w.culture.capitalize(), w.population]
	t += "Loyalty %d · %s\n" % [roundi(w.loyalty), w.threat_label()]
	if w.recruiting:
		t += "Grants recruits to the order\n"
	if w.id == state.order.home_world:
		t += "[color=#%s]The order's home[/color]\n" % state.order.colour.to_html(false)
	t += "\n[b]Lanes[/b]\n"
	for n in state.sector.neighbours(w.id):
		var lane := state.sector.lane_between(w.id, n)
		t += "%s · %s · %d mo\n" % [state.sector.get_world(n).name, lane["kind"], state.sector.lane_months(lane)]
	t += "\n[b]Cohorts here[/b]  [color=#9aa3b0](click one on the map, then right-click a world to send it)[/color]\n"
	var any := false
	for c in state.order.cohorts:
		if not c.is_travelling() and c.location == w.id and c.strength() > 0:
			t += "%s (%d)\n" % [c.display_name(), c.strength()]
			any = true
	if not any:
		t += "None\n"
	if w.has_threat() and not w.in_bloom:
		t += "\n[i]Station cohorts here to push the threat back. Expect losses.[/i]"
	_world_card.text = t
	var c := state.order.cohort(_selected_cohort)
	_world_send.visible = c != null
	if c:
		_world_send.text = "Send the %s here" % c.display_name()
		_world_send.disabled = not _can_send(c, w)


func _can_send(c: Cohort, target: World) -> bool:
	return target != null and not c.is_travelling() and c.strength() > 0 and target.id != c.location


func _send_selected_cohort() -> void:
	var c := state.order.cohort(_selected_cohort)
	if c:
		state.move_cohort(c, _map.selected_world)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event is InputEventKey and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		state.end_turn()
