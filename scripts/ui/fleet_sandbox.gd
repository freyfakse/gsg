class_name FleetSandbox
extends SpaceScreen
## A sandbox for battles in space: place ships and terrain, then fight it out
## turn by turn against the AI, or play both sides. The space counterpart of
## CombatSandbox. Numbers come from data/space.json.

signal exit_requested

const ERASE := "_erase"
## Fittings that matter in a fight.
const FITTINGS: Array[String] = [Ship.TORPEDO_TUBES, Ship.STORMCRAFT_BAY, Ship.DROP_PODS]

var _layout: Dictionary = {}
var _brush: String = "ship:cruiser"
var _brush_group := ButtonGroup.new()
## Fittings for the Order's ships to come, in the order they were added.
var _loadout: Array[String] = []
var _fittings_box: VBoxContainer
## Whether human ships are placed against the player instead of alongside.
var _hostile := false
var _start_button: Button
var _edit_box: VBoxContainer


func _ready() -> void:
	super()
	_load_preset(SpacePresets.NAMES[0])


# --- Layout ------------------------------------------------------------------

func _build_left() -> Control:
	var panel := _panel(330)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	box.add_child(UiKit.label("Fleet sandbox", "Title"))
	_start_button = _button("Start battle", _toggle_battle, "PrimaryButton")
	box.add_child(_start_button)

	_edit_box = VBoxContainer.new()
	box.add_child(_edit_box)
	_edit_box.add_child(UiKit.label("Scenario", "Heading"))
	_edit_box.add_child(_choice(SpacePresets.NAMES, func(i): _load_preset(SpacePresets.NAMES[i])))
	var row := HBoxContainer.new()
	_edit_box.add_child(row)
	for b in [_button("Random terrain", func(): SpacePresets.scatter(battle, randi())), _button("Clear ships", _clear_ships)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	var data := SpaceData.load_default()
	for side in SpaceData.side_ids():
		_edit_box.add_child(UiKit.label(SpaceData.side_name(side), "Heading"))
		var grid := _brush_grid()
		for id in data.ship_ids_for_side(side):
			var b := _brush_button("ship:" + id, data.ships[id]["name"], Sprites.ship(id, 16, SpaceData.colour_of_side(side)))
			b.tooltip_text = data.class_text(id)
			grid.add_child(b)
		if side == "order":
			_fittings_box = VBoxContainer.new()
			_edit_box.add_child(_fittings_box)
			_show_fittings()
	var hostile := _check("Place human ships as enemies", false)
	hostile.tooltip_text = "Ships of the Order, Navy and Gatewrights you place fight against you. The Order's become Oathbreakers."
	hostile.toggled.connect(func(on): _hostile = on)
	_edit_box.add_child(hostile)
	_edit_box.add_child(UiKit.label("In the way", "Heading"))
	var grid := _brush_grid()
	for id in data.terrain:
		var b := _brush_button(id, data.terrain[id]["name"], null)
		b.tooltip_text = "%s: %s" % [data.terrain[id]["name"], data.terrain[id]["about"]]
		grid.add_child(b)
	grid.add_child(_brush_button(ERASE, "Eraser", null))

	box.add_child(_build_play_box())
	box.add_child(HSeparator.new())
	box.add_child(_button("Back to menu", func(): exit_requested.emit()))
	return panel


func _choice(names: Array, picked: Callable) -> OptionButton:
	var b := OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	for n in names:
		b.add_item(n)
	b.item_selected.connect(picked)
	return b


func _brush_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	_edit_box.add_child(grid)
	return grid


## Slots of the Order ship being placed, or of the largest while it isn't one.
func _slots() -> int:
	return Ship.HULLS.get(_brush.trim_prefix("ship:"), Ship.HULLS[Ship.CAPITAL])["slots"]


## A row for each fitting, to add and remove it. A smaller ship leaves out the
## ones added last.
func _show_fittings() -> void:
	for child in _fittings_box.get_children():
		_fittings_box.remove_child(child)
		child.queue_free()
	var fitted := _loadout.slice(0, _slots())
	_fittings_box.add_child(UiKit.label("Fittings for the next ship: %d of %d slots" % [fitted.size(), _slots()], "Dim"))
	for f in FITTINGS:
		var row := HBoxContainer.new()
		_fittings_box.add_child(row)
		var label := UiKit.label(Ship.FITTINGS[f]["name"])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.tooltip_text = Ship.FITTINGS[f]["about"]
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(label)
		var fewer := _button("−", _fit.bind(f, -1))
		fewer.disabled = fitted.count(f) == 0
		row.add_child(fewer)
		var count := UiKit.label(str(fitted.count(f)))
		count.custom_minimum_size = Vector2(24, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(count)
		var more := _button("+", _fit.bind(f, 1))
		more.disabled = fitted.size() >= _slots()
		row.add_child(more)


func _fit(fitting: String, by: int) -> void:
	_loadout = _loadout.slice(0, _slots())
	if by > 0 and _loadout.size() < _slots():
		_loadout.append(fitting)
	elif by < 0:
		_loadout.erase(fitting)
	_show_fittings()


func _brush_button(brush: String, text: String, picture: Texture2D) -> Button:
	var b := _button(text, func():
		_brush = brush
		_show_fittings())
	b.toggle_mode = true
	b.button_group = _brush_group
	b.button_pressed = brush == _brush
	b.icon = picture
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.tooltip_text = text
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_constant_override("h_separation", 4)
	return b


# --- Editing -----------------------------------------------------------------

func _load_preset(preset: String) -> void:
	_set_battle(SpacePresets.build(preset))


func _clear_ships() -> void:
	battle.ships.clear()
	battle.changed.emit()


func _paint(c: Vector2i, button: int) -> void:
	var there := battle.ship_at(c)
	if button == MOUSE_BUTTON_RIGHT or _brush == ERASE:
		if there:
			battle.remove_ship(there)
		else:
			battle.set_terrain(c, "")
	elif _brush.begins_with("ship:"):
		if there:
			battle.remove_ship(there)
		var type := _brush.substr(5)
		var fitted: Array[String] = []
		if battle.data.ships[type]["side"] == "order":
			fitted.assign(_loadout.slice(0, _slots()))
		battle.add_ship(type, c, -1, "", fitted, Battle.TEAM_ENEMY if _hostile else "")
	else:
		battle.set_terrain(c, _brush)


func _toggle_battle() -> void:
	if battle.started:
		_set_battle(SpaceBattle.from_dict(_layout))
		return
	_layout = battle.to_dict()
	battle.start()
	_maybe_run_ai()


func _setup_click(c: Vector2i, button: int) -> void:
	_paint(c, button)


## Dragging paints terrain or erases; ships are placed one click at a time.
func _setup_drag(c: Vector2i, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT or not _brush.begins_with("ship:"):
		_paint(c, button)


func _setup_wheel(c: Vector2i, by: int) -> void:
	var s := battle.ship_at(c)
	if s:
		s.facing = posmod(s.facing + by, 8)


func _refresh() -> void:
	_edit_box.visible = not battle.started
	_play_box.visible = battle.started
	_start_button.text = "Back to editing" if battle.started else "Start battle"
	_start_button.disabled = not battle.started and (battle.team_ships(Battle.TEAM_PLAYER).is_empty() or battle.team_ships(Battle.TEAM_ENEMY).is_empty())
	if battle.started:
		_refresh_play()
	else:
		_hint.text = "Left-click places what is picked on the left. Right-click removes. The mouse wheel, or Q and E, turns the ship under the pointer."
		_show_info()
