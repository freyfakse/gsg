class_name SpaceScreen
extends Control
## Shared screen for playing a SpaceBattle: the map in the middle, ship details
## and the log on the right, turn controls on the left, and the AI's pacing.
## FleetSandbox adds editing before the battle, OrbitScreen brings the result
## back to the campaign. The space counterpart of BattleScreen.

## Pause between the AI's ships, after their animations.
const AI_STEP_SECONDS := 0.2
const SIDE_HIT := {"bow": "Hits its bow, the best protected part.", "side": "Hits its side.", "stern": "Hits its stern, the weakest part."}

var battle: SpaceBattle

var _view: SpaceView
var _play_box: VBoxContainer
var _turn_label: Label
var _end_turn_button: Button
var _enemy_ai: CheckBox
var _player_ai: CheckBox
var _fight_boardings: CheckBox
## What the selected ship can do besides moving and firing.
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
	_view = _make_view()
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


# --- For subclasses ----------------------------------------------------------

func _make_view() -> SpaceView:
	return SpaceView.new()


## The panel left of the map.
func _build_left() -> Control:
	return _panel(330)


## A click on the map before the battle has started.
func _setup_click(_c: Vector2i, _button_index: int) -> void:
	pass


func _setup_drag(_c: Vector2i, _button_index: int) -> void:
	pass


func _setup_wheel(_c: Vector2i, _by: int) -> void:
	pass


func _refresh() -> void:
	_refresh_play()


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


## Turn label, end-turn button and AI switches.
func _build_play_box() -> VBoxContainer:
	_play_box = VBoxContainer.new()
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
	return _play_box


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


# --- Playing -----------------------------------------------------------------

func _set_battle(b: SpaceBattle) -> void:
	_stop_ai()
	battle = b
	battle.event.connect(func(text): _log.append_text(text + "\n"))
	battle.changed.connect(_refresh)
	_view.set_battle(b)
	_show_boarding()
	_log.clear()
	_refresh()


## Whether the AI plays a team. It also plays the player's once only allies are
## left on it.
func _ai_controls(team: String) -> bool:
	if team == Battle.TEAM_ENEMY:
		return _enemy_ai.button_pressed
	return _player_ai.button_pressed or battle.team_ships(team).all(func(s): return s.ally)


func _is_commanded(s: SpaceShip) -> bool:
	return not s.ally and not _ai_controls(s.team)


func _end_turn() -> void:
	if not battle.started or battle.winner() != "" or _ai_running() or _boarding:
		return
	_view.animator.finish()
	_select(null)
	if battle.turn_team == Battle.TEAM_PLAYER:
		# Allies act once the player is done. The turn ends after them.
		_ai_queue = battle.team_ships(Battle.TEAM_PLAYER).filter(func(s): return s.ally)
		if not _ai_queue.is_empty():
			_ai_timer.start()
			_refresh()
			return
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
	if s and battle.is_active(s) and _is_commanded(s):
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
		_setup_click(c, button)
	_show_info()


func _on_cell_dragged(c: Vector2i, button: int) -> void:
	if not battle.started:
		_setup_drag(c, button)


func _on_wheel_turned(c: Vector2i, by: int) -> void:
	if battle.started:
		_view.turn_plan(by)
		return
	_setup_wheel(c, by)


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

## The winner, once the last shot has been shown.
func _shown_winner() -> String:
	return "" if _view.animator.is_playing() else battle.winner()


func _refresh_play() -> void:
	var winner := _shown_winner()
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
