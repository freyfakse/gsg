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
const PAGE_ICONS := {
	"HQ": "hq", "Army": "army", "Fleet": "fleet", "Recruitment": "recruitment",
	"Diplomacy": "diplomacy", "Charter": "charter", "Chronicle": "chronicle",
}
const STATS := ["warriors", "vael", "credits", "materiel", "renown", "standing"]
const CULTURE_NAMES := {
	"hive": "Hive world", "agri": "Agri-world", "industrial": "Industrial world",
	"void": "Void station", "ocean": "Ocean world", "frontier": "Frontier world",
}
const BANNER_HEIGHT := 68.0
const BAD := "#e06c5a"
const GOOD := "#8fbf7f"
const WARN := "#e0b05a"

var state: GameState
var open_page: String = ""

var _map: SectorMap
var _crest: TextureRect
var _title: Label
var _date: Label
var _stats: Dictionary = {}  # key -> Label with its value
var _stat_notes: Dictionary = {}  # key -> Label under it
var _page_buttons: Dictionary = {}  # page -> Button
var _page_panel: PanelContainer
var _page_title: Label
var _page_body: VBoxContainer
var _page_icon: TextureRect
var _world_card: VBoxContainer
var _world_actions: VBoxContainer
var _toast: Label
var _toast_tween: Tween

var _selected_cohort: int = 1
var _selected_ship: int = 0
var _bond_count: int = 5
var _army_page: ArmyPage
## Fittings picked in the shipyard, for a new ship or the one being refitted.
var _ship_design: Array[String] = []
var _refitting: bool = false
## The deployment dialogue or battle in progress, if any.
var _siege_screen: SiegeScreen


func setup(game_state: GameState) -> void:
	state = game_state
	_army_page = ArmyPage.new(self)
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
	theme = UiKit.theme()
	add_child(SectorMap.make_sky())
	_map = SectorMap.new()
	_map.state = state
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.offset_top = BANNER_HEIGHT
	_map.offset_right = -356
	_map.world_selected.connect(func(_id): _refresh())
	_map.cohort_selected.connect(_select_cohort)
	_map.ship_selected.connect(_select_ship)
	_map.move_ordered.connect(_order_move)
	add_child(_map)

	_build_banner()
	_build_page_panel()
	_build_world_card()

	var end_turn := _primary("End month", _end_month)
	end_turn.tooltip_text = "Space"
	end_turn.icon = Sprites.icon("next", 18)
	end_turn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(end_turn)
	end_turn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	end_turn.offset_left = -352
	end_turn.offset_top = -60
	end_turn.offset_right = -12
	end_turn.offset_bottom = -12

	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 17)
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

	var hint := UiKit.label("Esc: menu · Space: end month · Click a ship or cohort, then right-click a world to send the ship", "Caption")
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 12
	hint.offset_top = -30


func _build_banner() -> void:
	var bar := PanelContainer.new()
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = BANNER_HEIGHT
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiKit.PANEL, 1.0)
	style.border_color = UiKit.BRASS_DIM
	style.border_width_bottom = 1
	style.content_margin_left = 14
	style.content_margin_right = 10
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 8
	bar.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bar.add_child(row)

	_crest = TextureRect.new()
	_crest.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(_crest)
	var name_box := VBoxContainer.new()
	name_box.alignment = BoxContainer.ALIGNMENT_CENTER
	name_box.add_theme_constant_override("separation", -3)
	row.add_child(name_box)
	_title = UiKit.label("", "Heading")
	_title.add_theme_color_override("font_color", UiKit.TEXT)
	_title.add_theme_font_size_override("font_size", 21)
	name_box.add_child(_title)
	_date = UiKit.label("", "Caption")
	name_box.add_child(_date)

	var rule := VSeparator.new()
	row.add_child(rule)
	for key in STATS:
		row.add_child(_build_stat(key))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 0)
	row.add_child(nav)
	for page in PAGES:
		var b := Button.new()
		b.theme_type_variation = "NavButton"
		b.text = page
		b.icon = Sprites.icon(PAGE_ICONS[page], 24)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(74, 0)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_open.bind(page))
		nav.add_child(b)
		_page_buttons[page] = b


## One of the order's resources: its symbol, how much there is, and a note.
func _build_stat(key: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(UiKit.icon(key, 24, UiKit.BRASS))
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", -4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(col)
	_stats[key] = UiKit.label("", "Value")
	_stat_notes[key] = UiKit.label(key.capitalize(), "Caption")
	col.add_child(_stats[key])
	col.add_child(_stat_notes[key])
	return box


func _build_page_panel() -> void:
	_page_panel = FramedPanel.new()
	add_child(_page_panel)
	_page_panel.anchor_top = 0.0
	_page_panel.anchor_bottom = 1.0
	_page_panel.offset_left = 12
	_page_panel.offset_top = BANNER_HEIGHT + 12
	_page_panel.offset_right = 552
	_page_panel.offset_bottom = -40
	_page_panel.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_page_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	col.add_child(head)
	_page_icon = TextureRect.new()
	_page_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	head.add_child(_page_icon)
	_page_title = UiKit.label("", "Title")
	_page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_page_title)
	var close := _button("", close_page)
	close.theme_type_variation = "QuietButton"
	close.icon = Sprites.icon("close", 18)
	close.tooltip_text = "Esc"
	head.add_child(close)
	col.add_child(HSeparator.new())
	_page_body = VBoxContainer.new()
	_page_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", 10)
	col.add_child(_page_body)


func _build_world_card() -> void:
	var card := FramedPanel.new()
	add_child(card)
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 0.0
	card.anchor_bottom = 1.0
	card.offset_left = -352
	card.offset_right = -12
	card.offset_top = BANNER_HEIGHT + 12
	card.offset_bottom = -72
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	_world_card = VBoxContainer.new()
	col.add_child(_world_card)
	_world_actions = _scroller(col)


## A scrolling column that fills the rest of its parent.
func _scroller(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 8)
	scroll.add_child(margin)
	var col := VBoxContainer.new()
	margin.add_child(col)
	return col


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


## The one thing a screen or page is there to do.
func _primary(text: String, action: Callable, disabled := false, tooltip := "") -> Button:
	var b := _button(text, action, disabled, tooltip)
	b.theme_type_variation = "PrimaryButton"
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
	_crest.texture = Sprites.icon("crest", 52, o.colour)
	_title.text = o.name
	_date.text = state.date_string()
	var tips := {
		"warriors": "%d novices, %d candidates waiting" % [o.novices.size(), o.candidates.size()],
		"vael": "Vael cultures (%s strain), about %.1f grown per year" % [o.strain_name(), state.vael_per_year()],
		"credits": "Tithe %d, upkeep %d per month" % [state.monthly_tithe(), state.monthly_upkeep()],
		"materiel": "Spent on weapons and ships",
		"renown": "Won by breaking threats",
		"standing": "Charter standing. Sets the Assembly's tithe; at 0 the order becomes Oathbreaker.",
	}
	var amounts := {
		"warriors": o.total_warriors(), "vael": o.vael_cultures, "credits": o.credits,
		"materiel": o.materiel, "renown": o.renown, "standing": roundi(o.charter_standing),
	}
	for key in STATS:
		_stats[key].text = str(amounts[key])
		_stats[key].get_parent().get_parent().tooltip_text = tips[key]
	var net := state.monthly_tithe() - state.monthly_upkeep()
	_stat_notes["credits"].text = "Credits %+d" % net
	_stat_notes["materiel"].text = "Materiel %+d" % state.monthly_materiel()
	_stat_notes["credits"].add_theme_color_override("font_color", UiKit.BAD if net < 0 else UiKit.TEXT_DIM)
	_stats["standing"].add_theme_color_override("font_color",
		UiKit.BAD if o.charter_standing < 25.0 or o.oathbreaker else UiKit.TEXT)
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
	_page_icon.texture = Sprites.icon(PAGE_ICONS[open_page], 28, UiKit.BRASS)
	match open_page:
		"HQ": _page_hq()
		"Army": _army_page.build(_page_body)
		"Fleet": _page_fleet()
		"Recruitment": _page_recruitment()
		"Diplomacy": _page_diplomacy()
		"Charter": _page_charter()
		"Chronicle": _page_chronicle()


func _page_hq() -> void:
	var o := state.order
	var home := state.sector.get_world(o.home_world).name
	var col := _scroller(_page_body)
	if o.base == CampaignSettings.Base.FLEET:
		col.add_child(UiKit.label("Fleet-based. The fortress-ship lies at anchor over %s. Every cohort has its own ship." % home, "Dim", true))
	else:
		col.add_child(UiKit.label("Homeworld: %s. Its forges add %d materiel a month and it sends twice the recruits." % [
			home, GameState.HOME_WORLD_MATERIEL], "Dim", true))

	col.add_child(UiKit.section("Monthly ledger"))
	var net := state.monthly_tithe() - state.monthly_upkeep()
	col.add_child(UiKit.entry("Assembly tithe", "+%d" % state.monthly_tithe(), "credits"))
	col.add_child(UiKit.entry("Upkeep", "-%d" % state.monthly_upkeep(), "warriors"))
	col.add_child(UiKit.entry("Net credits", "%+d" % net, "next", UiKit.GOOD if net >= 0 else UiKit.BAD))
	col.add_child(UiKit.entry("Materiel", "%+d" % state.monthly_materiel(), "materiel"))

	col.add_child(UiKit.section("Holdings"))
	col.add_child(UiKit.entry("Ships", "%d, and %d in the yard" % [o.ships.size(), o.shipyard.size()] if not o.shipyard.is_empty() else str(o.ships.size()), "fleet"))
	col.add_child(UiKit.entry("Vael cultures, %s strain" % o.strain_name().to_lower(), str(o.vael_cultures), "vael"))
	col.add_child(UiKit.entry("Grown a year by %d Strainkeepers" % o.count_role(Warrior.Role.STRAINKEEPER), "%.1f" % state.vael_per_year(), "vael"))
	col.add_child(UiKit.entry("Novices and candidates", "%d · %d" % [o.novices.size(), o.candidates.size()], "recruitment"))

	col.add_child(UiKit.section("Strength", "%d warriors in %d cohorts" % [o.total_warriors(), o.cohorts.size()]))
	for c in o.cohorts:
		var row := HBoxContainer.new()
		var name := UiKit.label(c.display_name())
		name.custom_minimum_size = Vector2(96, 0)
		row.add_child(name)
		row.add_child(UiKit.meter(c.strength(), c.capacity, UiKit.BRASS if c.number == 1 else o.colour, 10))
		var count := UiKit.label("%d/%d" % [c.strength(), c.capacity], "Dim")
		count.custom_minimum_size = Vector2(62, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(count)
		col.add_child(row)
	var raise_text := "Raise a new cohort (%d credits)" % state.raise_cohort_cost()
	if o.base == CampaignSettings.Base.FLEET:
		raise_text = "Raise a new cohort and its ship (%d credits)" % state.raise_cohort_cost()
	_page_body.add_child(_primary(raise_text,
		func(): state.raise_cohort(), o.credits < state.raise_cohort_cost(),
		"The Charter allows %d cohorts. More is possible, but costs standing every month." % GameState.SIZE_CAP_COHORTS))


func _page_recruitment() -> void:
	var o := state.order
	var barren := o.strain == CampaignSettings.Strain.BARREN
	var col := _scroller(_page_body)
	col.add_child(UiKit.section("Vael"))
	col.add_child(UiKit.entry("Strain", o.strain_name(), "vael", UiKit.BAD if barren else UiKit.TEXT))
	if barren:
		col.add_child(UiKit.tinted("The line is barren. No candidate can be bonded; every death is final.", UiKit.BAD, "", true))
	col.add_child(UiKit.entry("Cultures in store", str(o.vael_cultures), "vael"))
	col.add_child(UiKit.section("Recruits"))
	col.add_child(UiKit.entry("Candidates waiting", str(o.candidates.size()), "recruitment"))
	col.add_child(UiKit.entry("Novices in training", str(o.novices.size()), "warriors"))
	if not o.novices.is_empty():
		var soonest := 999
		for n in o.novices:
			soonest = mini(soonest, n["months_left"])
		col.add_child(UiKit.entry("The next finish in", "%d months" % soonest, "next"))
	col.add_child(UiKit.section("Recruiting worlds"))
	for w in state.sector.all_worlds():
		if w.recruiting:
			var sends := w.loyalty >= 30.0 and not w.in_bloom
			col.add_child(UiKit.entry("%s · %s" % [w.name, CULTURE_NAMES[w.culture]],
				"%d million" % w.population if sends else "sending none", "loyalty", UiKit.TEXT if sends else UiKit.BAD))

	_page_body.add_child(UiKit.section("Trials and bonding"))
	var trials_row := HBoxContainer.new()
	_page_body.add_child(trials_row)
	var tl := UiKit.label("Trials")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trials_row.add_child(tl)
	var trials := OptionButton.new()
	trials.custom_minimum_size = Vector2(180, 0)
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
	var bond := _primary("Bond candidates", func(): state.bond_candidates(_bond_count),
		barren or o.candidates.is_empty() or o.vael_cultures == 0,
		"Each bonding uses one Vael culture. Some candidates do not survive.")
	bond.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bond_row.add_child(bond)


func _page_diplomacy() -> void:
	var o := state.order
	var col := _scroller(_page_body)
	_faction_plate(col, "Reach Concord Assembly", o.charter_standing,
		"Your employer. Its opinion is your Charter standing.", "Its Charter kept. See the Charter page.")
	for id in Factions.ORDER:
		var info: Dictionary = Factions.INFO[id]
		_faction_plate(col, info["name"], o.opinions[id], info["about"], info["wants"])
	col.add_child(UiKit.label("Envoys, contracts and treaties come with the diplomacy milestone. For now, opinions move with what the order does in the field.", "Caption", true))


func _faction_plate(parent: Control, title: String, opinion: float, about: String, wants: String) -> void:
	var plate := UiKit.plate()
	parent.add_child(plate[0])
	var col: VBoxContainer = plate[1]
	var colour := UiKit.opinion_colour(opinion)
	var head := HBoxContainer.new()
	col.add_child(head)
	var l := UiKit.label(title, "Heading")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	head.add_child(UiKit.tinted("%s · %d" % [Factions.attitude(opinion), roundi(opinion)], colour, "Value"))
	col.add_child(UiKit.meter(opinion, 100.0, colour))
	col.add_child(UiKit.label(about, "", true))
	col.add_child(UiKit.label("Wants: %s" % wants, "Dim", true))


func _page_charter() -> void:
	var o := state.order
	var col := _scroller(_page_body)
	var colour := UiKit.opinion_colour(o.charter_standing)
	col.add_child(UiKit.entry("Charter standing", "%d of 100" % roundi(o.charter_standing), "standing", colour))
	col.add_child(UiKit.meter(o.charter_standing, 100.0, colour, 12))
	col.add_child(UiKit.label("The Assembly's tithe scales with standing (%d credits a month now). At 0 the Charter is revoked and the order becomes Oathbreaker." % state.monthly_tithe(), "Dim", true))
	if o.oathbreaker:
		col.add_child(UiKit.tinted("The Charter has been revoked.", UiKit.BAD, "Heading"))
	if o.total_warriors() < GameState.HARMLESS_BELOW:
		col.add_child(UiKit.tinted("With fewer than %d warriors the order looks harmless, and the Assembly warms to it." % GameState.HARMLESS_BELOW, UiKit.GOOD, "", true))
	col.add_child(UiKit.section("Clauses"))
	for clause in state.charter_clauses():
		var plate := UiKit.plate()
		col.add_child(plate[0])
		var head := HBoxContainer.new()
		plate[1].add_child(head)
		var name := UiKit.label(clause["name"], "Value")
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name)
		var mark := UiKit.GOOD
		match clause["status"]:
			"strained": mark = UiKit.WARN
			"broken": mark = UiKit.BAD
		head.add_child(UiKit.icon("threat" if mark != UiKit.GOOD else "loyalty", 17, mark))
		head.add_child(UiKit.tinted(String(clause["status"]).capitalize(), mark))
		if clause["note"] != "":
			plate[1].add_child(UiKit.label(clause["note"]))
		plate[1].add_child(UiKit.label(clause["effect"], "Dim", true))


func _page_chronicle() -> void:
	var lines := state.chronicle.duplicate()
	lines.reverse()
	var info := _rich()
	var t := ""
	var last := ""
	for line: String in lines.slice(0, 300):
		# Each line starts with its date; say it once for everything that month.
		var date := line.get_slice(": ", 0)
		if date != last:
			t += "%s[color=#%s][b]%s[/b][/color]\n" % ["\n" if last != "" else "", UiKit.BRASS.to_html(false), date]
			last = date
		t += line.substr(date.length() + 2) + "\n"
	info.text = t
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
		cargo.add_child(UiKit.section(ship.name))
		var t := "%s\nCarrying %d of %d warriors · %s\n" % [
			_upper_first(_ship_where(ship)), o.space_used(ship), ship.capacity, ship.fittings_text()]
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
		var hint := UiKit.label("Select a ship to see its cargo or refit it.", "Dim")
		cargo.add_child(hint)
	_shipyard(ship)


## The bottom of the Fleet page: ships in the yard, and the design of a new
## ship or of the selected ship's refit.
func _shipyard(ship: Ship) -> void:
	var o := state.order
	if ship == null:
		_refitting = false
	_page_body.add_child(UiKit.section("Shipyard"))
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
	title.get_child(0).theme_type_variation = "Heading"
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
	_page_body.add_child(_primary("%s (%d credits, %d materiel, %d months)" % [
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
	row.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	row.add_child(l)
	for b in buttons:
		row.add_child(b)
	return row


func _heading(text: String) -> Label:
	return UiKit.label(text, "Heading")


func _upper_first(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func _refresh_world_card() -> void:
	for box: VBoxContainer in [_world_card, _world_actions]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var w := state.sector.get_world(_map.selected_world)
	if w == null:
		_world_card.add_child(UiKit.label("Click a world on the map.", "Dim"))
		return
	_world_card.add_child(_world_header(w))
	_world_card.add_child(_world_meter("loyalty", "Loyalty", w.loyalty, UiKit.opinion_colour(w.loyalty)))
	if w.has_threat() or w.in_bloom:
		var kind := World.THREAT_BLOOM if w.in_bloom else w.threat_kind
		_world_card.add_child(_world_meter("threat", World.THREAT_NAMES[kind], 100.0 if w.in_bloom else w.threat,
			SectorMap.THREAT_COLOURS[kind]))
	if w.in_bloom:
		_world_card.add_child(UiKit.tinted("In bloom. The world is lost to the fungus.", UiKit.BAD, "", true))
	if w.recruiting:
		_world_card.add_child(UiKit.label("Grants recruits to the order", "Dim"))
	if state.sector.dead_gate.get("world", "") == w.id:
		_world_card.add_child(UiKit.label("Every gate in the Reach leads back here. The great gate to the Ecumene has been dead for three centuries.", "Dim", true))
	if w.is_besieged():
		_world_card.add_child(UiKit.section("Under siege"))
		_world_card.add_child(UiKit.label(_levy_text(w), "", true))
		_world_card.add_child(UiKit.label("Fight a battle to lift the siege, or land cohorts to wear the threat down month by month. Expect losses.", "Dim", true))
		var problem := state.siege_problem(w.id)
		_world_card.add_child(_primary("Deploy for battle", open_siege.bind(w.id), problem != "", problem))

	_world_actions.add_child(UiKit.section("Lanes"))
	for n in state.sector.neighbours(w.id):
		var lane := state.sector.lane_between(w.id, n)
		_world_actions.add_child(UiKit.entry(state.sector.get_world(n).name, "%d mo" % state.sector.lane_months(lane), lane["kind"]))

	var ships := state.ships_at(w.id)
	_world_actions.add_child(UiKit.section("Ships in orbit"))
	if ships.is_empty():
		_world_actions.add_child(_dim_label("None"))
	for ship in ships:
		var aboard := state.order.cohorts_aboard(ship)
		var label := "%s %d/%d" % [ship.name, state.order.space_used(ship), ship.capacity]
		if ship.id == _selected_ship:
			label = "▸ " + label
		_world_actions.add_child(_row(label, [
			_button("Select", _select_ship.bind(ship.id)),
			_button("Unload all", func(): state.unload_all(ship), aboard.is_empty()),
		]))

	_world_actions.add_child(UiKit.section("Cohorts on the ground"))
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
		_world_card.add_child(_primary("Send the %s here" % active.name, func(): _order_move(w.id)))


## The world itself, turning, with its name beside it.
func _world_header(w: World) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var planet := ColorRect.new()
	planet.custom_minimum_size = Vector2(104, 104)
	planet.material = PlanetLook.make_material(w)
	planet.material.set_shader_parameter("bloom", PlanetLook.bloom_cover(w))
	row.add_child(planet)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(UiKit.label(w.name, "Title"))
	var sub := state.sector.subsector_of(w)
	if not sub.is_empty():
		col.add_child(UiKit.tinted("%s%s" % ["Gate hub of " if sub["hub"] == w.id else "In ", sub["name"].replace("The ", "the ")], UiKit.BRASS, "Caption"))
	col.add_child(UiKit.label(CULTURE_NAMES[w.culture], "Caption"))
	col.add_child(UiKit.label("%s million people" % w.population, "Caption"))
	if w.id == state.order.home_world:
		col.add_child(UiKit.tinted("The order's home", state.order.colour.lightened(0.25), "Caption"))
	return row


func _world_meter(symbol: String, text: String, value: float, colour: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_child(UiKit.icon(symbol, 18, colour))
	var l := UiKit.label(text, "Dim")
	l.custom_minimum_size = Vector2(62, 0)
	row.add_child(l)
	row.add_child(UiKit.meter(value, 100.0, colour))
	var n := UiKit.label(str(roundi(value)), "Value")
	n.custom_minimum_size = Vector2(30, 0)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(n)
	return row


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
	return UiKit.label(text, "Dim")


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
