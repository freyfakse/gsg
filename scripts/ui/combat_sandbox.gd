class_name CombatSandbox
extends Control
## A sandbox for trying out battles: paint terrain, place units of any side,
## then fight it out turn by turn against the AI (or both sides by hand).
## Unit and terrain numbers come from data/combat.json.

signal exit_requested

const LAYOUT_PATH := "user://sandbox_layout.json"
const AI_STEP_SECONDS := 0.25
const ERASE := "_erase"

var battle: Battle
var _view: BattleView
## Layout saved when a battle starts, so "Back to editing" restores it.
var _layout_before_battle: Dictionary = {}
## Current brush: a terrain id, "unit:<type>", or ERASE.
var _brush: String = "unit:line"
var _brush_group := ButtonGroup.new()

var _edit_box: VBoxContainer
var _play_box: VBoxContainer
var _start_button: Button
var _turn_label: Label
var _end_turn_button: Button
var _enemy_ai: CheckBox
var _player_ai: CheckBox
var _preset: OptionButton
var _width: SpinBox
var _height: SpinBox
var _info: RichTextLabel
var _log: RichTextLabel
var _hint: Label

var _ai_timer: Timer
## Units still to act in the AI's current turn.
var _ai_queue: Array[int] = []


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)

	row.add_child(_build_left())
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(middle)
	_view = BattleView.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.cell_pressed.connect(_on_cell_pressed)
	_view.cell_dragged.connect(_on_cell_dragged)
	_view.cell_hovered.connect(_on_cell_hovered)
	middle.add_child(_view)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate = Color(1, 1, 1, 0.55)
	_hint.custom_minimum_size = Vector2(0, 28)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	middle.add_child(_hint)
	row.add_child(_build_right())

	_ai_timer = Timer.new()
	_ai_timer.wait_time = AI_STEP_SECONDS
	_ai_timer.timeout.connect(_ai_step)
	add_child(_ai_timer)

	_load_preset(BattlePresets.NAMES[0])


# --- Layout ------------------------------------------------------------------

func _panel(width: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.15)
	sb.border_color = Color(0.3, 0.33, 0.4)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.modulate = Color(0.85, 0.75, 0.5)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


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
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)

	_start_button = _button("Start battle", _toggle_battle)
	_start_button.custom_minimum_size = Vector2(0, 40)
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
			ugrid.add_child(_brush_button("unit:" + t, data.units[t]["name"], data.colour_of_side(side), data.unit_shape(t)))
	_edit_box.add_child(_heading("Remove"))
	_edit_box.add_child(_brush_button(ERASE, "Eraser", Color(0.4, 0.4, 0.45)))

	# Battle controls.
	_play_box = VBoxContainer.new()
	_play_box.add_theme_constant_override("separation", 6)
	_play_box.visible = false
	box.add_child(_play_box)
	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 18)
	_play_box.add_child(_turn_label)
	_end_turn_button = _button("End turn (Space)", _end_turn)
	_end_turn_button.custom_minimum_size = Vector2(0, 36)
	_play_box.add_child(_end_turn_button)
	_enemy_ai = CheckBox.new()
	_enemy_ai.text = "AI plays the enemy"
	_enemy_ai.button_pressed = true
	_play_box.add_child(_enemy_ai)
	_player_ai = CheckBox.new()
	_player_ai.text = "AI plays the Order and Levy"
	_play_box.add_child(_player_ai)
	_play_box.add_child(_button("AI plays this turn", _start_ai_turn))

	box.add_child(HSeparator.new())
	box.add_child(_button("Back to menu", func(): exit_requested.emit()))

	for b in _brush_group.get_buttons():
		if b.get_meta("brush") == _brush:
			b.button_pressed = true
	return panel


func _spin(lo: int, hi: int, v: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = v
	return s


func _brush_button(brush: String, text: String, colour: Color, shape: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = _brush_group
	b.set_meta("brush", brush)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.icon = _swatch(colour, shape)
	b.toggled.connect(func(on): if on: _brush = brush)
	return b


## A small icon: a colour bar for terrain, or the unit's shape in its side's colour.
func _swatch(colour: Color, shape: String) -> Texture2D:
	if shape == "":
		var bar := Image.create(10, 18, false, Image.FORMAT_RGBA8)
		bar.fill(colour)
		return ImageTexture.create_from_image(bar)
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := Rect2(3, 3, n - 6, n - 6)
	var poly := BattleView.shape_points(shape, r)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var inside := false
			if shape == "circle":
				inside = p.distance_to(r.get_center()) <= r.size.x * 0.55
			else:
				inside = Geometry2D.is_point_in_polygon(p, poly)
			if inside:
				img.set_pixel(x, y, colour)
	return ImageTexture.create_from_image(img)


func _build_right() -> Control:
	var panel := _panel(320)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_heading("Unit"))
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	_info.custom_minimum_size = Vector2(0, 170)
	box.add_child(_info)
	box.add_child(_heading("Battle log"))
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log)
	return panel


# --- Editing -----------------------------------------------------------------

func _set_battle(b: Battle) -> void:
	_stop_ai()
	battle = b
	battle.event.connect(_on_battle_event)
	battle.changed.connect(_refresh)
	_view.set_battle(battle)
	_width.value = battle.width
	_height.value = battle.height
	_log.clear()
	_refresh()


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
		battle.add_unit(type, c)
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


func _ai_controls(team: String) -> bool:
	return _enemy_ai.button_pressed if team == Battle.TEAM_ENEMY else _player_ai.button_pressed


func _end_turn() -> void:
	if not battle.started or _ai_running():
		return
	_view.clear_selection()
	battle.end_turn()
	_maybe_run_ai()


func _maybe_run_ai() -> void:
	if battle.started and battle.winner() == "" and _ai_controls(battle.turn_team):
		_start_ai_turn()


func _start_ai_turn() -> void:
	if not battle.started or battle.winner() != "" or _ai_running():
		return
	_view.clear_selection()
	_ai_queue.clear()
	for u in battle.team_units(battle.turn_team):
		_ai_queue.append(u.id)
	_ai_timer.start()
	_refresh()


func _ai_running() -> bool:
	return not _ai_timer.is_stopped()


func _stop_ai() -> void:
	if _ai_timer:
		_ai_timer.stop()
	_ai_queue.clear()


func _ai_step() -> void:
	while not _ai_queue.is_empty():
		var u := battle.unit_by_id(_ai_queue.pop_front())
		if u and battle.winner() == "":
			BattleAI.act(battle, u)
			return
	_ai_timer.stop()
	battle.end_turn()
	_maybe_run_ai()
	_refresh()


func _select(u: BattleUnit) -> void:
	_view.clear_selection()
	if u == null:
		return
	_view.selected = u
	if battle.team_of(u) == battle.turn_team and not _ai_controls(battle.turn_team):
		if battle.can_move(u):
			_view.move_cells = battle.reachable(u)
		if battle.can_act(u):
			for t in battle.units:
				if battle.can_attack(u, t):
					_view.targets[t] = battle.forecast(u, t)
			for t in battle.units:
				if battle.can_heal(u, t):
					_view.heal_targets.append(t)
	_view.queue_redraw()


func _play_click(c: Vector2i, button: int) -> void:
	if _ai_running() or battle.winner() != "":
		return
	var sel := _view.selected
	var clicked := battle.unit_at(c)
	if button == MOUSE_BUTTON_RIGHT:
		if sel and clicked and _view.heal_targets.has(clicked):
			battle.heal(sel, clicked)
			_select(sel)
		return
	if sel and clicked and _view.targets.has(clicked):
		battle.attack(sel, clicked)
		_select(sel if sel.is_alive() else null)
		return
	if sel and (clicked == null or clicked == sel) and _view.move_cells.has(c) and c != sel.cell:
		battle.move_unit(sel, c)
		_select(sel)
		return
	_select(clicked)


# --- Events ------------------------------------------------------------------

func _on_cell_pressed(c: Vector2i, button: int) -> void:
	if battle.started:
		_play_click(c, button)
	else:
		_paint(c, button)
	_show_info(c)


func _on_cell_dragged(c: Vector2i, button: int) -> void:
	# Dragging paints terrain or erases; units are placed one click at a time.
	if not battle.started and (button == MOUSE_BUTTON_RIGHT or not _brush.begins_with("unit:")):
		_paint(c, button)


func _on_cell_hovered(c: Vector2i) -> void:
	_show_info(c)


func _on_battle_event(text: String) -> void:
	_log.append_text(text + "\n")
	if battle.winner() != "" and text.begins_with("The battle is over"):
		_log.append_text("\n[b]Report[/b]\n%s\n" % battle.report())


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event as InputEventKey).keycode == KEY_SPACE:
		_end_turn()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	var editing := not battle.started
	_edit_box.visible = editing
	_play_box.visible = not editing
	_start_button.text = "Start battle" if editing else "Back to editing"
	if editing:
		_hint.text = "Left-click or drag to paint the selected brush; large units are placed by their top-left cell. Right-click removes a unit."
	else:
		var w := battle.winner()
		if w != "":
			_turn_label.text = "Victory" if w == Battle.TEAM_PLAYER else "Defeat"
		else:
			_turn_label.text = "Round %d · %s" % [battle.round_number, "Order and Levy" if battle.turn_team == Battle.TEAM_PLAYER else "Enemy"]
		_end_turn_button.disabled = w != "" or _ai_running()
		_hint.text = "Click a unit, then a blue cell to move or a red-ringed enemy to attack (the label shows figures it would kill). Right-click a green-ringed ally to heal. Space ends the turn."
	_view.queue_redraw()


func _figures_text(u: BattleUnit, kills: int, destroys: bool) -> String:
	if destroys:
		return ", destroying it" if not u.is_squad() else ", wiping it out"
	if not u.is_squad() or kills <= 0:
		return ""
	if u.has_trait("vehicle"):
		return ", %d destroyed" % kills
	return ", %d %s" % [kills, "figure falls" if kills == 1 else "figures fall"]


func _show_info(c: Vector2i) -> void:
	var u: BattleUnit = null
	if c != BattleView.NO_CELL:
		u = battle.unit_at(c)
	if u == null and _view.selected and battle.units.has(_view.selected):
		u = _view.selected
	var t := ""
	if u:
		var side_col := battle.data.colour_of_side(u.side).to_html(false)
		var race := battle.data.race_name(u.type_id)
		t += "[b][color=#%s]%s[/color][/b]\n%s · %s%s\n" % [side_col, u.name, u.type_name(), battle.data.sides[u.side]["name"],
			(" · " + race) if race != "" else ""]
		if u.is_squad():
			t += "Figures %d/%d · Health %d/%d\n" % [u.models(), u.max_models(), u.hp, u.max_hp]
		else:
			t += "Health %d/%d\n" % [u.hp, u.max_hp]
		t += "Armour %d · Move %d%s\n" % [u.armour(), u.move(), " · %d×%d cells" % [u.size(), u.size()] if u.size() > 1 else ""]
		if u.has_ranged():
			var w := u.ranged()
			t += "Ranged: power %d, range %s%d%s%s\n" % [w["power"], "%d–" % u.min_range() if u.min_range() > 0 else "", w["range"],
				", indirect" if u.is_indirect() else "", ", anti-vehicle" if w.get("anti_vehicle", false) else ""]
		if u.has_melee():
			t += "Melee: power %d%s\n" % [u.melee()["power"], ", anti-vehicle" if u.melee().get("anti_vehicle", false) else ""]
		var traits: Array = battle.data.units[u.type_id]["traits"]
		if not traits.is_empty():
			t += "Traits: %s\n" % ", ".join(traits)
		if battle.is_commanded(u, u.cell):
			t += "[color=#e0c070]Under the Captain's command: +%d%% damage[/color]\n" % int(battle.data.rule("command_bonus"))
		if u.kills > 0:
			t += "Kills: %d\n" % u.kills
		var sel := _view.selected
		if battle.started and sel and sel != u and _view.targets.has(u):
			var f: Dictionary = _view.targets[u]
			t += "\n[color=#ff6655]%s: about %d damage%s.[/color]\n" % [
				"Charge" if f["mode"] == "melee" else "Fire", f["damage"], _figures_text(u, f["kills"], f["destroys"])]
			if f["counter"] > 0:
				t += "[color=#ff9966]Counterattack: about %d damage%s.[/color]\n" % [f["counter"], _figures_text(sel, f["counter_kills"], false)]
			else:
				t += "[color=#999999]No counterattack.[/color]\n"
	if c != BattleView.NO_CELL:
		var info := battle.terrain_info(c)
		t += "\n[color=#999999]%s · move cost %d · cover %d%%%s[/color]" % [
			info["name"], info["move_cost"], info["cover"], " · blocks sight" if info["blocks_sight"] else ""]
	_info.text = t
