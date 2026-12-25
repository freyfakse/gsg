class_name CombatSandbox
extends BattleScreen
## A sandbox for trying out battles: paint terrain, place units of any side,
## then fight it out turn by turn against the AI (or both sides by hand).
## Unit and terrain numbers come from data/combat.json.

signal exit_requested

const LAYOUT_PATH := "user://sandbox_layout.json"
const ERASE := "_erase"

## Layout saved when a battle starts, so "Back to editing" restores it.
var _layout_before_battle: Dictionary = {}
## Current brush: a terrain id, "unit:<type>", or ERASE.
var _brush: String = "unit:line"
var _brush_group := ButtonGroup.new()

var _edit_box: VBoxContainer
var _start_button: Button
var _preset: OptionButton
var _width: SpinBox
## Attached to Order squads as they are placed, "" for none.
var _specialist: String = ""
var _height: SpinBox


func _ready() -> void:
	super()
	_load_preset(BattlePresets.NAMES[0])


# --- Layout ------------------------------------------------------------------

func _build_left() -> Control:
	var panel := _panel(330)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "Combat sandbox"
	title.theme_type_variation = "Title"
	box.add_child(title)

	_start_button = _button("Start battle", _toggle_battle)
	_start_button.theme_type_variation = "PrimaryButton"
	box.add_child(_start_button)

	# Editing tools.
	_edit_box = VBoxContainer.new()
	_edit_box.add_theme_constant_override("separation", 6)
	box.add_child(_edit_box)

	_edit_box.add_child(_heading("Scenario"))
	_preset = OptionButton.new()
	for n in BattlePresets.NAMES:
		_preset.add_item(n)
	_preset.item_selected.connect(func(i): _load_preset(BattlePresets.NAMES[i]))
	_edit_box.add_child(_preset)
	var r1 := HBoxContainer.new()
	_edit_box.add_child(r1)
	for b in [_button("Random terrain", _random_terrain), _button("Clear units", _clear_units)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r1.add_child(b)
	var r2 := HBoxContainer.new()
	_edit_box.add_child(r2)
	_width = _spin(8, 40, 22)
	_height = _spin(6, 30, 14)
	r2.add_child(_width)
	var x := Label.new()
	x.text = "×"
	r2.add_child(x)
	r2.add_child(_height)
	var resize := _button("Resize", _resize)
	resize.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(resize)
	var r3 := HBoxContainer.new()
	_edit_box.add_child(r3)
	for b in [_button("Save layout", _save_layout), _button("Load layout", _load_layout)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r3.add_child(b)

	var data := CombatData.load_default()
	_edit_box.add_child(_heading("Terrain"))
	var tgrid := GridContainer.new()
	tgrid.columns = 2
	_edit_box.add_child(tgrid)
	for id in data.terrain_ids():
		tgrid.add_child(_brush_button(id, data.terrain[id]["name"], data.terrain_colour(id)))
	for side in data.sides:
		_edit_box.add_child(_heading(data.sides[side]["name"]))
		var ugrid := GridContainer.new()
		ugrid.columns = 2
		_edit_box.add_child(ugrid)
		for t in data.unit_ids_for_side(side):
			ugrid.add_child(_brush_button("unit:" + t, data.units[t]["name"], data.colour_of_side(side), t))
		if side == "order":
			_edit_box.add_child(_specialist_choice(data))
	_edit_box.add_child(_heading("Remove"))
	_edit_box.add_child(_brush_button(ERASE, "Eraser", Color(0.4, 0.4, 0.45)))

	box.add_child(_build_play_box())

	box.add_child(HSeparator.new())
	box.add_child(_button("Back to menu", func(): exit_requested.emit()))

	for b in _brush_group.get_buttons():
		if b.get_meta("brush") == _brush:
			b.button_pressed = true
	return panel


func _specialist_choice(data: CombatData) -> OptionButton:
	var b := OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Attached to the Order squads you place. Captains have their own retinue."
	b.add_item("No specialist")
	var ids := data.specialists.keys()
	for id in ids:
		b.add_item("With %s" % data.specialists[id]["name"])
	b.item_selected.connect(func(i): _specialist = ids[i - 1] if i > 0 else "")
	return b


func _spin(lo: int, hi: int, v: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = v
	return s


func _brush_button(brush: String, text: String, colour: Color, unit_type: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = _brush_group
	b.set_meta("brush", brush)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.tooltip_text = text
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_constant_override("icon_max_width", 28)
	b.add_theme_constant_override("h_separation", 4)
	b.icon = _swatch(colour, unit_type)
	b.toggled.connect(func(on): if on: _brush = brush)
	return b


## A small icon: the unit's figure in its side's colour, or a colour bar.
func _swatch(colour: Color, unit_type: String) -> Texture2D:
	var figure := Sprites.unit(unit_type, 22, colour) if unit_type != "" else null
	if figure:
		return figure
	var bar := Image.create(10, 18, false, Image.FORMAT_RGBA8)
	bar.fill(colour)
	return ImageTexture.create_from_image(bar)


# --- Editing -----------------------------------------------------------------

func _set_battle(b: Battle) -> void:
	super(b)
	_width.value = battle.width
	_height.value = battle.height


func _load_preset(preset_name: String) -> void:
	_set_battle(BattlePresets.build(preset_name))
	_log.append_text("[i]%s loaded.[/i]\n" % preset_name)


func _random_terrain() -> void:
	BattlePresets.random_map(battle)


func _clear_units() -> void:
	battle.units.clear()
	battle.changed.emit()


func _resize() -> void:
	var old := battle
	var b := Battle.create(int(_width.value), int(_height.value))
	b.rng = old.rng
	for y in mini(old.height, b.height):
		for x in mini(old.width, b.width):
			b.terrain[y * b.width + x] = old.terrain_at(Vector2i(x, y))
	for u in old.units:
		if b.in_bounds(u.cell):
			b.units.append(u)
	b._next_id = old._next_id
	_set_battle(b)


func _save_layout() -> void:
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(battle.to_dict(), "\t"))
	_log.append_text("[i]Layout saved.[/i]\n")


func _load_layout() -> void:
	if not FileAccess.file_exists(LAYOUT_PATH):
		_log.append_text("[i]No saved layout yet.[/i]\n")
		return
	_set_battle(Battle.from_dict(JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))))
	_log.append_text("[i]Layout loaded.[/i]\n")


func _setup_click(c: Vector2i, button: int) -> void:
	_paint(c, button)


func _paint(c: Vector2i, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT or _brush == ERASE:
		var u := battle.unit_at(c)
		if u:
			battle.remove_unit(u)
		elif _brush == ERASE:
			battle.set_terrain(c, "open")
	elif _brush.begins_with("unit:"):
		var type := _brush.substr(5)
		var n := int(battle.data.units[type].get("size", 1))
		for dy in n:
			for dx in n:
				var existing := battle.unit_at(c + Vector2i(dx, dy))
				if existing:
					battle.remove_unit(existing)
		var takes_expert: bool = battle.data.units[type]["side"] == "order" and type != "captain" and not "vehicle" in battle.data.units[type]["traits"]
		battle.add_unit(type, c, _specialist if takes_expert else "")
	else:
		battle.set_terrain(c, _brush)


# --- Battle ------------------------------------------------------------------

func _toggle_battle() -> void:
	if battle.started:
		var b := Battle.from_dict(_layout_before_battle)
		_set_battle(b)
		_log.append_text("[i]Back to editing. The layout is as it was before the battle.[/i]\n")
	else:
		_layout_before_battle = battle.to_dict()
		battle.start()
		_maybe_run_ai()
	_refresh()


# --- Events ------------------------------------------------------------------

func _on_cell_dragged(c: Vector2i, button: int) -> void:
	# Dragging paints terrain or erases; units are placed one click at a time.
	if not battle.started and (button == MOUSE_BUTTON_RIGHT or not _brush.begins_with("unit:")):
		_paint(c, button)


func _on_battle_event(text: String) -> void:
	super(text)
	if battle.winner() != "" and text.begins_with("The battle is over"):
		_log.append_text("\n[b]Report[/b]\n%s\n" % battle.report())


func _refresh() -> void:
	var editing := not battle.started
	_edit_box.visible = editing
	_play_box.visible = not editing
	_start_button.text = "Start battle" if editing else "Back to editing"
	if editing:
		_hint.text = "Left-click or drag to paint the selected brush; large units are placed by their top-left cell. Right-click removes a unit."
	else:
		_refresh_play()
	_view.queue_redraw()
