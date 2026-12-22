class_name GameScreen
extends Control
## The main game view: the sector map fills the screen, a banner along the top
## shows the order's state and opens management pages on the left, a card on
## the right describes the selected world.

const PAGES := ["HQ", "Army", "Fleet", "Recruitment", "Diplomacy", "Charter", "Chronicle"]
const PAGE_TITLES := {
	"HQ": "Headquarters",
	"Army": "Army overview",
	"Fleet": "Fleet",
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
var _world_actions: VBoxContainer
var _toast: Label
var _toast_tween: Tween

var _selected_cohort: int = 1
var _selected_ship: int = 0
var _bond_count: int = 5
## Fittings picked in the shipyard, for a new ship or the one being refitted.
var _ship_design: Array[String] = []
var _refitting: bool = false
## The deployment dialogue or battle in progress, if any.
var _siege_screen: SiegeScreen


func setup(game_state: GameState) -> void:
	state = game_state
	_build()
	state.changed.connect(_refresh)
	_map.selected_world = state.order.home_world
	_refresh()
	_prompt_sieges()


## Stops keys and any battle while a menu covers the screen.
func set_paused(paused: bool) -> void:
	set_process_unhandled_key_input(not paused)
	if _siege_screen:
		_siege_screen.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT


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
	_map.cohort_selected.connect(_select_cohort)
	_map.ship_selected.connect(_select_ship)
	_map.move_ordered.connect(_order_move)
	add_child(_map)

	_build_banner()
	_build_page_panel()
	_build_world_card()

	var end_turn := Button.new()
	end_turn.text = "End month  (Space)"
	end_turn.custom_minimum_size = Vector2(340, 48)
	end_turn.add_theme_font_size_override("font_size", 18)
	end_turn.focus_mode = Control.FOCUS_NONE
	end_turn.pressed.connect(_end_month)
	add_child(end_turn)
	end_turn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	end_turn.offset_left = -352
	end_turn.offset_top = -60
	end_turn.offset_right = -12
	end_turn.offset_bottom = -12

	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -500
	_toast.offset_right = 140
	_toast.offset_top = -70
	_toast.offset_bottom = -40

	var hint := Label.new()
	hint.text = "Esc: menu · Click a ship or cohort, right-click a world to send the ship"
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
	_world_card.fit_content = true
	_world_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.add_child(_world_card)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_world_actions = VBoxContainer.new()
	_world_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_world_actions)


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
	_map.selected_ship = _selected_ship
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
		"Fleet": _page_fleet()
		"Recruitment": _page_recruitment()
		"Diplomacy": _page_diplomacy()
		"Charter": _page_charter()
		"Chronicle": _page_chronicle()


func _page_hq() -> void:
	var o := state.order
	var home := state.sector.get_world(o.home_world).name
	var t := ""
	if o.base == CampaignSettings.Base.FLEET:
		t += "Fleet-based. The fortress-ship lies at anchor over [b]%s[/b]. Every cohort has its own ship.\n\n" % home
	else:
		t += "Homeworld: [b]%s[/b]. Its forges add %d materiel a month and it sends twice the recruits.\n\n" % [
			home, GameState.HOME_WORLD_MATERIEL]
	t += "[b]Fleet[/b]: %d ships, %d in the yard\n\n" % [o.ships.size(), o.shipyard.size()]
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
	var raise_text := "Raise a new cohort (%d credits)" % state.raise_cohort_cost()
	if o.base == CampaignSettings.Base.FLEET:
		raise_text = "Raise a new cohort and its ship (%d credits)" % state.raise_cohort_cost()
	_page_body.add_child(_button(raise_text,
		func(): state.raise_cohort(), o.credits < state.raise_cohort_cost(),
		"The Charter allows %d cohorts. More is possible, but costs standing every month." % GameState.SIZE_CAP_COHORTS))


func _page_army() -> void:
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 250)
	list.focus_mode = Control.FOCUS_NONE
	for c in state.order.cohorts:
		list.add_item("%s   %d/%d   %s" % [c.display_name(), c.strength(), c.capacity, _cohort_where(c)])
	if _selected_cohort - 1 < list.item_count:
		list.select(_selected_cohort - 1)
	list.item_selected.connect(func(i): _select_cohort(i + 1))
	_page_body.add_child(list)

	var c := state.order.cohort(_selected_cohort)
	if c == null:
		return
	var actions := HBoxContainer.new()
	_page_body.add_child(actions)
	if c.is_aboard():
		actions.add_child(_button("Select its ship", func(): _select_ship(c.ship_id)))
		actions.add_child(_button("Unload", func(): state.unload_cohort(c), state.cohort_in_transit(c)))
	actions.add_child(_button("Promote veterans", func(): state.promote_veterans(c), c.number == 1,
		"Move this cohort's veterans into the First Cohort (both on the ground at the same world)."))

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


func _page_fleet() -> void:
	var o := state.order
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 150)
	list.focus_mode = Control.FOCUS_NONE
	for ship in o.ships:
		list.add_item("%s   %d/%d   %s" % [ship.name, o.space_used(ship), ship.capacity, _ship_where(ship)])
	for i in o.ships.size():
		if o.ships[i].id == _selected_ship:
			list.select(i)
	list.item_selected.connect(func(i): _select_ship(o.ships[i].id))
	_page_body.add_child(list)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_body.add_child(scroll)
	var cargo := VBoxContainer.new()
	cargo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cargo)

	var ship := o.ship(_selected_ship)
	if ship:
		var t := "[b]%s[/b] · %s\nCarrying %d of %d warriors · %s\n" % [
			ship.name, _ship_where(ship), o.space_used(ship), ship.capacity, ship.fittings_text()]
		if ship.is_travelling():
			t += "Cohorts can't land until it arrives.\n"
		else:
			t += "Right-click a world on the map to send it there.\n"
		var info := _rich()
		info.fit_content = true
		info.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		info.text = t
		cargo.add_child(info)
		for c in o.cohorts_aboard(ship):
			cargo.add_child(_row("%s (%d)" % [c.display_name(), c.strength()],
				[_button("Unload", func(): state.unload_cohort(c), ship.is_travelling())]))
		if not ship.is_travelling():
			for c in state.cohorts_on_ground(ship.location):
				if c.strength() == 0:
					continue
				var problem := state.load_problem(c, ship)
				cargo.add_child(_row("%s on the ground (%d)" % [c.display_name(), c.strength()],
					[_button("Board", func(): state.load_cohort(c, ship), problem != "", problem)]))
	else:
		var hint := Label.new()
		hint.text = "Select a ship to see its cargo or refit it."
		cargo.add_child(hint)
	_shipyard(ship)


## The bottom of the Fleet page: ships in the yard, and the design of a new
## ship or of the selected ship's refit.
func _shipyard(ship: Ship) -> void:
	var o := state.order
	if ship == null:
		_refitting = false
	_page_body.add_child(HSeparator.new())
	for s in o.shipyard:
		_page_body.add_child(_dim_label("%s: %s, %d mo left · %s" % [
			s.name, "refitting" if s.refitting else "building", s.yard_months, s.fittings_text()]))
	var mode: Button
	if _refitting:
		mode = _button("New ship instead", _start_design.bind(null))
	elif ship:
		var problem := state.dock_problem(ship)
		mode = _button("Refit the %s" % ship.name, _start_design.bind(ship), problem != "", problem)
	var title := _row("Refit the %s" % ship.name if _refitting else "Build a ship", [mode] if mode else [])
	title.get_child(0).add_theme_font_size_override("font_size", 16)
	_page_body.add_child(title)

	var full := _ship_design.size() >= Ship.SLOTS
	for id in Ship.FITTINGS:
		var f: Dictionary = Ship.FITTINGS[id]
		var n := _ship_design.count(id)
		var row := _row("%s ×%d" % [f["name"], n] if n > 0 else f["name"], [
			_button(" − ", func(): _ship_design.erase(id); _refresh_page(), n == 0),
			_button(" + ", func(): _ship_design.append(id); _refresh_page(), full,
				"All %d slots are taken." % Ship.SLOTS if full else ""),
		])
		row.get_child(0).mouse_filter = Control.MOUSE_FILTER_STOP
		row.get_child(0).tooltip_text = "%s\n%d credits, %d materiel, %d months each." % [
			f["about"], f["credits"], f["materiel"], f["months"]]
		_page_body.add_child(row)
	_page_body.add_child(_dim_label("%d of %d slots used · carries %d warriors" % [_ship_design.size(), Ship.SLOTS,
		Ship.CAPACITY + Ship.STOWAGE_CAPACITY * _ship_design.count(Ship.EXTRA_STOWAGE)]))

	var cost := state.refit_cost(ship, _ship_design) if _refitting else state.ship_cost(_ship_design)
	var problem := state.refit_problem(ship, _ship_design) if _refitting else state.build_problem(_ship_design)
	_page_body.add_child(_button("%s (%d credits, %d materiel, %d months)" % [
		"Refit" if _refitting else "Build", cost["credits"], cost["materiel"], cost["months"]],
		_commit_design.bind(ship), problem != "",
		problem if problem != "" else "The work is done at %s." % state.sector.get_world(o.home_world).name))


## Starts a design from a ship's current fittings, or a bare new hull.
func _start_design(ship: Ship) -> void:
	_refitting = ship != null
	_ship_design.assign(ship.fittings if ship else [])
	_refresh_page()


func _commit_design(ship: Ship) -> void:
	var design := _ship_design.duplicate()
	var refit := _refitting
	_refitting = false
	_ship_design.clear()
	if refit:
		state.refit_ship(ship, design)
	else:
		state.build_ship(design)


func _row(text: String, buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	row.add_child(l)
	for b in buttons:
		row.add_child(b)
	return row


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 16)
	return l


func _refresh_world_card() -> void:
	for child in _world_actions.get_children():
		_world_actions.remove_child(child)
		child.queue_free()
	var w := state.sector.get_world(_map.selected_world)
	if w == null:
		_world_card.text = "Click a world on the map."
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
	if w.has_threat() and not w.in_bloom:
		t += "\n[b]Under siege.[/b] " + _levy_text(w)
		t += "\n[i]Fight a battle to lift the siege, or land cohorts to wear the threat down month by month. Expect losses.[/i]"
	_world_card.text = t
	if w.is_besieged():
		var problem := state.siege_problem(w.id)
		_world_actions.add_child(_button("Deploy for battle", open_siege.bind(w.id), problem != "", problem))

	var ships := state.ships_at(w.id)
	_world_actions.add_child(HSeparator.new())
	_world_actions.add_child(_heading("Ships in orbit"))
	if ships.is_empty():
		_world_actions.add_child(_dim_label("None"))
	for ship in ships:
		var aboard := state.order.cohorts_aboard(ship)
		var label := "%s  %d/%d" % [ship.name, state.order.space_used(ship), ship.capacity]
		if ship.id == _selected_ship:
			label = "▸ " + label
		_world_actions.add_child(_row(label, [
			_button("Select", _select_ship.bind(ship.id)),
			_button("Unload all", func(): state.unload_all(ship), aboard.is_empty()),
		]))

	_world_actions.add_child(HSeparator.new())
	_world_actions.add_child(_heading("Cohorts on the ground"))
	var ground := state.cohorts_on_ground(w.id).filter(func(c): return c.strength() > 0)
	if ground.is_empty():
		_world_actions.add_child(_dim_label("None"))
	for c in ground:
		var target := _boarding_ship(c, ships)
		var board: Button
		if target:
			board = _button("Board %s" % target.name, func(): state.load_cohort(c, target))
		else:
			board = _button("Board", func(): pass, true,
				"No ship in orbit has room." if not ships.is_empty() else "No ship in orbit.")
		_world_actions.add_child(_row("%s (%d)" % [c.display_name(), c.strength()], [board]))

	var active := _map.active_ship()
	if active and not active.is_travelling() and active.location != w.id:
		_world_actions.add_child(HSeparator.new())
		_world_actions.add_child(_button("Send the %s here" % active.name, func(): _order_move(w.id)))


func _levy_text(w: World) -> String:
	if w.levy_garrison().is_empty():
		return "No Levy garrison holds here."
	return "The Levy garrison stands at %d%% strength." % roundi(w.levy_strength * 100.0)


# --- Sieges ------------------------------------------------------------------

func _end_month() -> void:
	if _siege_screen:
		return
	state.end_turn()
	_prompt_sieges()


## Opens the deployment dialogue for the next besieged world just reached.
func _prompt_sieges() -> void:
	var world_id := state.next_pending_siege()
	if world_id != "":
		open_siege(world_id)


func open_siege(world_id: String) -> void:
	var siege := state.prepare_siege(world_id)
	if siege == null or _siege_screen:
		return
	_map.selected_world = world_id
	open_page = ""
	_refresh()
	_siege_screen = SiegeScreen.new()
	_siege_screen.setup(state, siege)
	_siege_screen.closed.connect(_close_siege)
	add_child(_siege_screen)
	_siege_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _close_siege() -> void:
	_siege_screen.queue_free()
	_siege_screen = null
	_refresh()
	_prompt_sieges()


func _dim_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.5)
	return l


## The ship a cohort should board: the selected one if it has room, else the
## first ship in orbit with room.
func _boarding_ship(c: Cohort, ships: Array[Ship]) -> Ship:
	var selected := state.order.ship(_selected_ship)
	if selected and state.load_problem(c, selected) == "":
		return selected
	for ship in ships:
		if state.load_problem(c, ship) == "":
			return ship
	return null


func _cohort_where(c: Cohort) -> String:
	if not c.is_aboard():
		return state.sector.get_world(c.location).name
	var ship := state.order.ship(c.ship_id)
	return "aboard the %s, %s" % [ship.name, _ship_where(ship)]


func _ship_where(ship: Ship) -> String:
	if ship.is_travelling():
		return "bound for %s, %d mo" % [state.sector.get_world(ship.destination).name, ship.months_to_arrive]
	return "over %s" % state.sector.get_world(ship.location).name


func _select_cohort(n: int) -> void:
	_selected_cohort = n
	if _refitting:
		_refitting = false
		_ship_design.clear()
	_selected_ship = 0
	_refresh()


func _select_ship(id: int) -> void:
	if _refitting and id != _selected_ship:
		_refitting = false
		_ship_design.clear()
	_selected_ship = id
	_refresh()


func _order_move(world_id: String) -> void:
	var ship := _map.active_ship()
	if ship == null:
		var c := state.order.cohort(_selected_cohort)
		if c and not c.is_aboard():
			show_toast("The %s is on the ground. Board it onto a ship first." % c.display_name())
		else:
			show_toast("Select a ship, or a cohort aboard one, then right-click a world.")
		return
	if ship.is_travelling():
		show_toast("The %s is already under way." % ship.name)
		return
	if ship.location == world_id:
		return
	state.move_ship(ship, world_id)


func show_toast(text: String) -> void:
	_toast.text = text
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event is InputEventKey and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_end_month()
