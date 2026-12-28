class_name FleetSandbox
extends Control
## A sandbox for battles in space: place ships and terrain, then fight it out
## turn by turn against the AI, or play both sides. The space counterpart of
## CombatSandbox. Numbers come from data/space.json.

signal exit_requested

## Pause between the AI's ships, after their animations.
const AI_STEP_SECONDS := 0.2
const ERASE := "_erase"
## Fittings that matter in a fight.
const FITTINGS: Array[String] = [Ship.TORPEDO_TUBES, Ship.STORMCRAFT_BAY, Ship.DROP_PODS]
const SIDE_HIT := {"bow": "Hits its bow, the best protected part.", "side": "Hits its side.", "stern": "Hits its stern, the weakest part."}

var battle: SpaceBattle
var _layout: Dictionary = {}
var _brush: String = "ship:cruiser"
var _brush_group := ButtonGroup.new()
## Fittings for the Order's ships to come, in the order they were added.
var _loadout: Array[String] = []
var _fittings_box: VBoxContainer
## Whether human ships are placed against the player instead of alongside.
var _hostile := false

var _view: SpaceView
var _start_button: Button
var _edit_box: VBoxContainer
var _play_box: VBoxContainer
var _turn_label: Label
var _end_turn_button: Button
var _enemy_ai: CheckBox
var _player_ai: CheckBox
var _fight_boardings: CheckBox
var _board_box: VBoxContainer
## The boarding being played out, if any.
var _boarding: BoardingScreen
var _info: RichTextLabel
var _log: RichTextLabel
var _hint: Label
var _ai_timer: Timer
## Ships still to act in the AI's current turn.
var _ai_queue: Array[SpaceShip] = []


func _ready() -> void:
	theme = UiKit.theme()
	var bg := ColorRect.new()
	bg.color = UiKit.INK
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
	_view = SpaceView.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.cell_pressed.connect(_on_cell_pressed)
	_view.cell_dragged.connect(_on_cell_dragged)
	_view.cell_hovered.connect(func(_c): _show_info())
	_view.wheel_turned.connect(_on_wheel_turned)
	_view.animator.finished.connect(func(): if battle: _refresh())
	middle.add_child(_view)
	_hint = UiKit.label("", "Caption", true)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.custom_minimum_size = Vector2(0, 40)
	middle.add_child(_hint)
	row.add_child(_build_right())

	_ai_timer = Timer.new()
	_ai_timer.wait_time = AI_STEP_SECONDS
	_ai_timer.timeout.connect(_ai_step)
	add_child(_ai_timer)
	_load_preset(SpacePresets.NAMES[0])


# --- Layout ------------------------------------------------------------------

func _panel(width: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0)
	p.theme_type_variation = "SidePanel"
	return p


func _button(text: String, cb: Callable, kind := "") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = kind
	# Space ends the turn, so it must not press a focused button.
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _check(text: String, on: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	return c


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

	_play_box = VBoxContainer.new()
	box.add_child(_play_box)
	_turn_label = UiKit.label("", "Heading")
	_play_box.add_child(_turn_label)
	_end_turn_button = _button("End turn (Space)", _end_turn, "PrimaryButton")
	_play_box.add_child(_end_turn_button)
	_enemy_ai = _check("AI plays the enemy", true)
	_play_box.add_child(_enemy_ai)
	_player_ai = _check("AI plays your side", false)
	_play_box.add_child(_player_ai)
	_play_box.add_child(_button("AI plays this turn", _start_ai_turn))
	_fight_boardings = _check("Fight your boardings yourself", true)
	_fight_boardings.tooltip_text = "Pick the squads, place them, and play each boarding out on the decks of the enemy ship. Otherwise all go, and chance decides it at once."
	_play_box.add_child(_fight_boardings)
	_board_box = VBoxContainer.new()
	_play_box.add_child(_board_box)
	var animations := _check("Show animations", BattleAnimator.enabled)
	animations.toggled.connect(func(on):
		BattleAnimator.enabled = on
		if not on:
			_view.animator.finish())
	_play_box.add_child(animations)
	_play_box.add_child(UiKit.label("Fields of fire", "Heading"))
	for arc in SpaceView.ARC_TINTS:
		_play_box.add_child(UiKit.tinted("■ " + {"bow": "Bow", "port": "Port, to the left", "starboard": "Starboard, to the right"}[arc],
			Color(SpaceView.ARC_TINTS[arc], 1.0)))
	_play_box.add_child(UiKit.label("○ All round", "Dim"))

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


func _build_right() -> Control:
	var panel := _panel(320)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(UiKit.label("Ship", "Heading"))
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	_info.custom_minimum_size = Vector2(0, 250)
	box.add_child(_info)
	box.add_child(UiKit.label("Battle log", "Heading"))
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log)
	return panel


# --- Editing -----------------------------------------------------------------

func _set_battle(b: SpaceBattle) -> void:
	_stop_ai()
	battle = b
	battle.event.connect(func(text): _log.append_text(text + "\n"))
	battle.changed.connect(_refresh)
	_view.set_battle(b)
	_show_boarding()
	_log.clear()
	_refresh()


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


# --- Playing -----------------------------------------------------------------

func _ai_controls(team: String) -> bool:
	return _enemy_ai.button_pressed if team == Battle.TEAM_ENEMY else _player_ai.button_pressed


func _end_turn() -> void:
	if not battle.started or battle.winner() != "" or _ai_running() or _boarding:
		return
	_view.animator.finish()
	_select(null)
	battle.end_turn()
	_maybe_run_ai()


func _maybe_run_ai() -> void:
	if battle.started and battle.winner() == "" and _ai_controls(battle.turn_team):
		_start_ai_turn()


func _start_ai_turn() -> void:
	if not battle.started or battle.winner() != "" or _ai_running():
		return
	_select(null)
	_ai_queue = battle.team_ships(battle.turn_team)
	_ai_timer.start()
	_refresh()


func _ai_running() -> bool:
	return not _ai_timer.is_stopped()


func _stop_ai() -> void:
	_ai_timer.stop()
	_ai_queue.clear()


func _ai_step() -> void:
	if _view.animator.is_playing():
		return
	while not _ai_queue.is_empty() and battle.winner() == "":
		var s: SpaceShip = _ai_queue.pop_front()
		if s.is_alive():
			SpaceAI.act(battle, s)
			return
	_stop_ai()
	battle.end_turn()
	_maybe_run_ai()
	_refresh()


func _select(s: SpaceShip) -> void:
	_view.clear_selection()
	_view.selected = s
	if s and battle.is_active(s) and not _ai_controls(s.team):
		if battle.can_move(s):
			_view.show_moves(battle.reachable(s))
		for t in battle.enemies_of(s):
			if battle.can_fire(s, t):
				_view.targets[t] = battle.forecast(s, t)
			if battle.can_board(s, t):
				_view.boardable[t] = battle.boarding_odds(s, s.cell, t)
	_show_boarding()
	_show_info()


## A button for each ship the selected one can board.
func _show_boarding() -> void:
	for child in _board_box.get_children():
		_board_box.remove_child(child)
		child.queue_free()
	if _view.boardable.is_empty():
		return
	_board_box.add_child(UiKit.label("Boarding", "Heading"))
	for t: SpaceShip in _view.boardable:
		var s := _view.selected
		var squads := battle.boarders_sent(s, s.cell, t)
		var b := _button("Board %s · %d%%" % [t.name, roundi(_view.boardable[t] * 100.0)], _board.bind(s, t))
		b.clip_text = true
		b.tooltip_text = "Up to %d %s can go. The chance is what they have if all go and fight on their own." % [squads, "squad" if squads == 1 else "squads"]
		_board_box.add_child(b)


## Boards a ship, on its decks if the player wants to lead the fight.
func _board(s: SpaceShip, t: SpaceShip) -> void:
	if _boarding or not battle.can_board(s, t):
		return
	_view.animator.finish()
	if s.team == Battle.TEAM_PLAYER and _fight_boardings.button_pressed:
		_boarding = BoardingScreen.new()
		_boarding.setup(Boarding.create(battle, s, t))
		_boarding.closed.connect(_end_boarding.bind(s))
		_boarding.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_boarding)
	else:
		battle.board(s, t)
		_select(s)


func _end_boarding(s: SpaceShip) -> void:
	_boarding.queue_free()
	_boarding = null
	_select(s)


## Left-click selects; right-click gives the selected ship an order.
func _play_click(c: Vector2i, button: int) -> void:
	if _ai_running() or _boarding or battle.winner() != "":
		return
	var sel := _view.selected
	var there := battle.ship_at(c)
	if button == MOUSE_BUTTON_LEFT:
		_select(there)
	elif sel and there and _view.targets.has(there):
		battle.fire(sel, there)
		_select(sel if sel.is_alive() else null)
	elif sel and _view.move_cells.has(c):
		if battle.move_ship(sel, Vector3i(c.x, c.y, _view.planned_facing)):
			_select(sel)


func _on_cell_pressed(c: Vector2i, button: int) -> void:
	if battle.started:
		_play_click(c, button)
	else:
		_paint(c, button)
	_show_info()


func _on_cell_dragged(c: Vector2i, button: int) -> void:
	# Dragging paints terrain or erases; ships are placed one click at a time.
	if not battle.started and (button == MOUSE_BUTTON_RIGHT or not _brush.begins_with("ship:")):
		_paint(c, button)


func _on_wheel_turned(c: Vector2i, by: int) -> void:
	if battle.started:
		_view.turn_plan(by)
		return
	var s := battle.ship_at(c)
	if s:
		s.facing = posmod(s.facing + by, 8)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or _boarding:
		return
	match (event as InputEventKey).keycode:
		KEY_SPACE:
			if not event.is_echo():
				_end_turn()
		KEY_Q:
			_on_wheel_turned(_view.hover, -1)
		KEY_E:
			_on_wheel_turned(_view.hover, 1)
		_:
			return
	get_viewport().set_input_as_handled()


# --- Refreshing --------------------------------------------------------------

func _refresh() -> void:
	_edit_box.visible = not battle.started
	_play_box.visible = battle.started
	_start_button.text = "Back to editing" if battle.started else "Start battle"
	_start_button.disabled = not battle.started and (battle.team_ships(Battle.TEAM_PLAYER).is_empty() or battle.team_ships(Battle.TEAM_ENEMY).is_empty())
	if not battle.started:
		_hint.text = "Left-click places what is picked on the left. Right-click removes. The mouse wheel, or Q and E, turns the ship under the pointer."
	else:
		var winner := "" if _view.animator.is_playing() else battle.winner()
		if winner != "":
			_turn_label.text = "Victory" if winner == Battle.TEAM_PLAYER else "Defeat"
		else:
			_turn_label.text = "Round %d · %s" % [battle.round_number, "Your side" if battle.turn_team == Battle.TEAM_PLAYER else "Enemy"]
		_end_turn_button.disabled = battle.winner() != "" or _ai_running()
		_hint.text = "Left-click selects a ship. Point at a blue dot and turn the mouse wheel (or Q and E) to choose which way to face, then right-click to go. Right-click a ringed enemy to fire everything that bears. Firing ends a ship's movement. A ship ringed in gold dashes can be boarded. Space ends the turn."
	_show_info()


func _show_info() -> void:
	var s := battle.ship_at(_view.hover) if _view.hover != SpaceView.NO_CELL else null
	if s == null and _view.selected and _view.selected.is_alive():
		s = _view.selected
	var t := ""
	if s:
		var size := battle.data.class_text(s.type_id)
		t += "[b][color=#%s]%s[/color][/b]\n%s · %s\n" % [SpaceData.colour_of_side(s.flag()).lightened(0.2).to_html(false), s.name,
			s.type_name() + (" · " + size if size != "" else ""),
			s.race() if s.flag() == "enemy" else SpaceData.side_name(s.flag())]
		t += "Hull %d/%d · Shields %d/%d\n" % [s.hull, s.max_hull(), s.shield, s.max_shield()]
		t += "Armour %d · Evasion %d%%\nMove %d · Turning 45° costs %d\n" % [s.armour(), s.evasion(), battle.move_of(s), s.turn_cost()]
		if s.recharge() > 0:
			t += "Shields recharge %d a round\n" % s.recharge()
		if s.regrow() > 0:
			t += "Regrows %d hull a round\n" % s.regrow()
		if s.jump_range() > 0:
			t += "Jump: up to %d cells, %s\n" % [s.jump_range(), "ready" if s.jump_rest == 0 else "ready in %d rounds" % s.jump_rest]
		if s.can_be_boarded():
			t += "Crew: as strong as %d %s" % [s.crew + s.troops, "squad" if s.crew + s.troops == 1 else "squads"]
			t += ", %d of them ready to board\n" % s.troops if s.troops > 0 else "\n"
		if s.troops > 0 and s.pods() > 0:
			t += "Drop pods: %d squads a boarding, through shields from %d cells\n" % [s.pods(), battle.data.rule("pod_range")]
		if s.troops > 0 and s.craft_mount() >= 0:
			t += "Stormcraft: carry a squad each, through shields from %d cells\n" % battle.data.rule("pod_range")
		if s.line_bonus() > 0:
			t += "Line of battle: +%d%% damage for each of up to %d Navy ships within %d cells\n" % [s.line_bonus(), battle.data.rule("line_ships"), battle.data.rule("near")]
		if s.screen() > 0:
			t += "Screen: stops %d%% of torpedoes, craft and boarders sent at friends within %d cells\n" % [s.screen(), battle.data.rule("near")]
		if s.pack_bonus() > 0:
			t += "Pack: +%d%% damage to a ship others have hit this turn\n" % s.pack_bonus()
		if s.lurks():
			t += "At home among asteroids: %d%% cover there, and not slowed\n" % battle.data.rule("lurk_cover")
		if s.spawns() != "":
			t += "Launches a %s in %d %s\n" % [battle.data.ships[s.spawns()]["name"], maxi(1, s.spawn_rest), "round" if s.spawn_rest <= 1 else "rounds"]
		if s.corroded > 0:
			t += "[color=#c0d850]Acid has eaten %d of its armour[/color]\n" % s.corroded
		if s.anchor_range() > 0:
			t += "Anchor: enemies within %d cells can't jump\n" % s.anchor_range()
		if s.slowed > 0:
			t += "[color=#e0b05a]Tethered: moves %d less[/color]\n" % s.slowed
		if battle.is_crippled(s):
			t += "[color=#e0b05a]Crippled: slower and hits less hard[/color]\n"
		for i in s.weapons.size():
			var w := s.weapons[i]
			t += "[color=#%s]%s: power %d, range %s%d%s%s[/color]\n" % ["d0d4dc" if s.ready_to_fire(i) else "777c88", w["name"], w["power"],
				"%d–" % w["min_range"] if w.has("min_range") else "", w["range"], (", ignores shields" if w.get("pierces", false) else "") + (", slows by %d" % w["slows"] if w.has("slows") else "") + (", eats armour" if w.has("corrodes") else ""),
				"" if s.ready_to_fire(i) else (" (fired)" if s.reloading[i] == 1 else " (reloading, %d)" % (s.reloading[i] - 1))]
		if _view.targets.has(s):
			var f: Dictionary = _view.targets[s]
			t += "\n[color=#ff6655]%s would do about %d to shields and %d to the hull%s.[/color]\n%s\n" % [
				", ".join(f["weapons"]), f["shield"], f["hull"], ", destroying it" if f["destroys"] else "", SIDE_HIT[f["side"]]]
	var ground := battle.terrain_info(_view.hover)
	if not ground.is_empty():
		t += "\n[color=#999999]%s: %s[/color]" % [ground["name"], ground["about"]]
	_info.text = t
