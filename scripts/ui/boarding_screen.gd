class_name BoardingScreen
extends BattleScreen
## A boarding played out on the decks of the enemy ship: first the player picks
## and places the boarders, then they fight. FleetSandbox opens it over the
## battle between the fleets, and carries on there when it closes.

signal closed

## Floor, its patches, and walls for each kind of defender, as in the garrisons
## of data/space.json.
const DECK_COLOURS := {
	"order": [Color("35302a"), Color("40382c"), Color("5f5136")],
	"oathbreakers": [Color("30272a"), Color("3d2b2e"), Color("573639")],
	"navy": [Color("29303d"), Color("323b4b"), Color("465370")],
	"gatewrights": [Color("22343a"), Color("2a4145"), Color("6e6040")],
	"Human": [Color("3a2f27"), Color("4a3425"), Color("573f30")],
	"Vashari": [Color("2d2840"), Color("3a3152"), Color("6f6a8c")],
	"Bloom": [Color("2f3320"), Color("443a30"), Color("4b4f2d")],
}

var boarding: Boarding

var _deploy_box: VBoxContainer
var _deploy_count: Label
var _squad_list: VBoxContainer
var _begin_button: Button
var _return_button: Button
## Squad or Stormcraft being placed, deployed or not.
var _picked: BattleUnit


## Call before adding the screen to the tree.
func setup(new_boarding: Boarding) -> void:
	boarding = new_boarding


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	super()
	var colours: Array = DECK_COLOURS[boarding.defenders()]
	_view.set_ground_colours(colours[0], colours[1])
	_view.wall_top = colours[2]
	_view.wall_face = colours[2].darkened(0.55)
	_set_battle(boarding.battle)
	_log.append_text("[i]The squads of %s make ready to board %s.[/i]\n" % [boarding.ship.name, boarding.target.name])


# --- Layout ------------------------------------------------------------------

func _build_left() -> Control:
	var panel := _panel(440)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(UiKit.label("Boarding", "Title"))
	box.add_child(UiKit.label("%s, %s" % [boarding.target.name, boarding.target.type_name()], "Dim", true))
	box.add_child(UiKit.label("Clear the ship and it is yours, with your squads as its crew. If they fall, they are lost, but so are the defenders they took with them." \
		if boarding.target.can_be_taken() else "Clear the ship and it is destroyed, and your squads return. Humans can't fly an alien ship.", "Dim", true))

	_deploy_box = VBoxContainer.new()
	_deploy_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_deploy_box.add_theme_constant_override("separation", 6)
	box.add_child(_deploy_box)
	_deploy_count = _heading("")
	_deploy_box.add_child(_deploy_count)
	for line in _ways_in():
		_deploy_box.add_child(UiKit.label(line, "Dim", true))
	var row := HBoxContainer.new()
	_deploy_box.add_child(row)
	for b in [_button("Send all" if boarding.squads.size() <= boarding.most else "Fill the boats", boarding.deploy_all), _button("Hold all back", boarding.hold_back_all)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_deploy_box.add_child(scroll)
	_squad_list = VBoxContainer.new()
	_squad_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_squad_list)
	_begin_button = _button("Begin boarding", _begin)
	_begin_button.theme_type_variation = "PrimaryButton"
	_deploy_box.add_child(_begin_button)
	var decline := _button("Not now", func(): closed.emit())
	decline.tooltip_text = "Back to the fleet. Nothing is spent."
	_deploy_box.add_child(decline)

	box.add_child(_build_play_box())
	_enemy_ai.visible = false
	_player_ai.text = "AI plays your boarders"
	var give_up := _button("Give up the boarding", _give_up)
	give_up.tooltip_text = "The squads still aboard are lost."
	_play_box.add_child(give_up)
	_return_button = _button("Back to the fleet", _finish)
	_return_button.theme_type_variation = "PrimaryButton"
	box.add_child(_return_button)
	return panel


## What the player should know about getting aboard.
func _ways_in() -> Array[String]:
	var out: Array[String] = []
	if not boarding.has_breach:
		out.append("Boarding craft can't cross: they need the shields down, from %d cells. Only drop pods and Stormcraft can." % boarding.fleet.data.rule("board_range"))
	var shot_down := boarding.fleet.screen_over(boarding.target)
	if shot_down > 0.0:
		out.append("Escorts will shoot down %d%% of every squad on the way." % roundi(shot_down * 100.0))
	return out


# --- Deployment --------------------------------------------------------------

func _pick(u: BattleUnit) -> void:
	_picked = u
	_refresh()


## Left-click picks a squad; right-click places the picked one, puts it in the
## Stormcraft clicked on, or holds back whoever is there.
func _setup_click(c: Vector2i, button: int) -> void:
	var u := battle.unit_at(c)
	if button == MOUSE_BUTTON_LEFT:
		_pick(u if u and boarding.can_command(u) else null)
	elif u and _picked and _picked != u and boarding.embark(_picked, u):
		pass
	elif u and boarding.can_command(u):
		boarding.hold_back(u)
	elif u == null and _picked:
		boarding.deploy(_picked, c)


func _rearm(u: BattleUnit, type: String, weapon := "") -> void:
	var armed := boarding.rearm(u, type, weapon)
	_pick(armed)


func _begin() -> void:
	_picked = null
	_view.clear_selection()
	if boarding.begin():
		_maybe_run_ai()


func _refresh() -> void:
	var over := _shown_winner() != ""
	_deploy_box.visible = not battle.started
	_play_box.visible = battle.started and not over
	_return_button.visible = over
	if not battle.started:
		_refresh_deployment()
		return
	_refresh_play()
	if over:
		var won := battle.winner() == Battle.TEAM_PLAYER
		_hint.text = "The boarders are lost." if not won else \
			("%s is yours." if boarding.target.can_be_taken() else "%s is destroyed.") % boarding.target.name
	elif battle.turn_team == Battle.TEAM_PLAYER:
		_turn_label.text = "Round %d · Your boarders" % battle.round_number


func _refresh_deployment() -> void:
	_view.selected = _picked
	_view.move_cells = boarding.deploy_cells(_picked) if _picked else {}
	_view.drop_cells = boarding.pod_cells(_picked) if _picked else {}
	_view.heal_targets = boarding.craft.filter(func(c): return battle.units.has(c) and c.passenger == null) \
		if boarding.squads.has(_picked) else []
	_view.queue_redraw()
	var out := boarding.deployed().size()
	_deploy_count.text = "Your squads: %d of %d go" % [out, boarding.most]
	if boarding.squads.size() > boarding.most:
		_deploy_count.text += "\n%d squads aboard to choose from" % boarding.squads.size()
	if boarding.ship.pods() > 0:
		_deploy_count.text += "\nDrop pods: %d of %d used" % [boarding.pods_used(), boarding.ship.pods()]
	_begin_button.disabled = out == 0
	_hint.text = "Click a squad, then right-click a blue cell to send it in there."
	if boarding.ship.pods() > 0:
		_hint.text += " Drop pods land on any amber cell."
	if not boarding.craft.is_empty():
		_hint.text += " Pick who flies in each Stormcraft from its list, or right-click it to put the squad aboard."
	_hint.text += " Right-click a squad to hold it back."
	for child in _squad_list.get_children():
		_squad_list.remove_child(child)
		child.queue_free()
	for u in boarding.craft:
		var row := HBoxContainer.new()
		_squad_list.add_child(row)
		row.add_child(_unit_button(u))
		row.add_child(_passenger_choice(u))
	for u in boarding.squads:
		var row := HBoxContainer.new()
		_squad_list.add_child(row)
		row.add_child(_unit_button(u))
		if not boarding.members.has(u):  # real squads carry what they were issued
			row.add_child(_type_choice(u))
			row.add_child(_weapon_choice(u))
	_show_info(_view.hover)


func _unit_button(u: BattleUnit) -> Button:
	var called := u.name if boarding.craft.has(u) else Boarding.leader_of(u)
	if boarding.members.has(u):
		called = "%s · %d" % [u.name, u.models()]
	var b := _button(called + _way_of(u), _pick.bind(u))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.icon = Sprites.unit(u.type_id, 24, battle.data.colour_of_side(u.side))
	b.toggle_mode = true
	b.button_pressed = u == _picked
	if not boarding.is_deployed(u):
		b.modulate = Color(1, 1, 1, 0.6)
	return b


func _type_choice(u: BattleUnit) -> OptionButton:
	var b := OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	for type in Boarding.TYPES:
		b.add_item(String(battle.data.units[type]["name"]).trim_suffix(" squad"))
	b.select(Boarding.TYPES.find(u.type_id))
	b.item_selected.connect(func(i): _rearm(u, Boarding.TYPES[i]))
	return b


## Which squad flies in a Stormcraft.
func _passenger_choice(into: BattleUnit) -> OptionButton:
	var b := OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.fit_to_longest_item = false
	b.clip_text = true
	b.custom_minimum_size.x = 200
	b.tooltip_text = "The squad it carries"
	b.add_item("Carries nobody")
	for u in boarding.squads:
		b.add_item("%s, %s" % [Boarding.leader_of(u), u.type_name().trim_suffix(" squad")])
	b.select(boarding.squads.find(into.passenger) + 1)
	b.disabled = not boarding.is_deployed(into)
	b.item_selected.connect(func(i): boarding.assign(into, boarding.squads[i - 1] if i > 0 else null))
	return b


## The same special weapons that cohorts can be given.
func _weapon_choice(u: BattleUnit) -> OptionButton:
	var b := OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.fit_to_longest_item = false
	b.clip_text = true
	b.custom_minimum_size.x = 158
	b.add_item("Standard")
	var options := battle.data.weapons_for(u.type_id)
	var ids := [""] + options.keys()
	for id in options:
		b.add_item(options[id]["name"])
		b.set_item_tooltip(b.item_count - 1, options[id]["about"])
	b.select(ids.find(u.weapon_id))
	b.disabled = options.is_empty()
	b.tooltip_text = options.get(u.weapon_id, {}).get("about", "")
	b.item_selected.connect(func(i): _rearm(u, u.type_id, ids[i]))
	return b


## How a unit goes in, for the list.
func _way_of(u: BattleUnit) -> String:
	if not boarding.is_deployed(u):
		return " · stays"
	if boarding.craft.has(u):
		return ""
	if boarding.in_pod(u):
		return " · pod"
	return "" if battle.units.has(u) else " · air"


# --- Aftermath ---------------------------------------------------------------

func _end_turn() -> void:
	if battle.started and battle.winner() == "":
		super()


func _give_up() -> void:
	_stop_ai()
	_finish()


func _finish() -> void:
	boarding.settle()
	closed.emit()
