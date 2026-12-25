class_name BattleScreen
extends Control
## Shared screen for playing a Battle: the map in the middle, unit details and
## the log on the right, turn controls on the left, and the AI's pacing.
## CombatSandbox adds editing before the battle, SiegeScreen adds deployment.

## Pause between the AI's units, after their animations.
const AI_STEP_SECONDS := 0.15

var battle: Battle
var _view: BattleView
var _play_box: VBoxContainer
var _turn_label: Label
var _end_turn_button: Button
var _unload_button: Button
var _enemy_ai: CheckBox
var _player_ai: CheckBox
var _animations: CheckBox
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
	_view.animator.finished.connect(func(): if battle: _refresh())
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


# --- For subclasses ----------------------------------------------------------

## The panel left of the map.
func _build_left() -> Control:
	return _panel(330)


## A click on the map before the battle has started.
func _setup_click(_c: Vector2i, _button_index: int) -> void:
	pass


func _refresh() -> void:
	_refresh_play()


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
	# Space ends the turn, so it must not press a focused button.
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


## Turn label, end-turn button and AI switches, hidden until the battle starts.
func _build_play_box() -> VBoxContainer:
	_play_box = VBoxContainer.new()
	_play_box.add_theme_constant_override("separation", 6)
	_play_box.visible = false
	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 18)
	_play_box.add_child(_turn_label)
	_end_turn_button = _button("End turn (Space)", _end_turn)
	_end_turn_button.custom_minimum_size = Vector2(0, 36)
	_play_box.add_child(_end_turn_button)
	_unload_button = _button("Set down squad", _show_landing)
	_unload_button.tooltip_text = "Shows where the selected Stormcraft can set down the squad aboard."
	_unload_button.visible = false
	_play_box.add_child(_unload_button)
	_enemy_ai = _check("AI plays the enemy", true)
	_play_box.add_child(_enemy_ai)
	_player_ai = _check("AI plays the Order and Levy", false)
	_play_box.add_child(_player_ai)
	_play_box.add_child(_button("AI plays this turn", _start_ai_turn))
	_animations = _check("Show animations", BattleAnimator.enabled)
	_animations.toggled.connect(_set_animated)
	_play_box.add_child(_animations)
	return _play_box


func _set_animated(on: bool) -> void:
	BattleAnimator.enabled = on
	if not on:
		_view.animator.finish()


func _check(text: String, on: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	return c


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


# --- Battle ------------------------------------------------------------------

func _set_battle(b: Battle) -> void:
	_stop_ai()
	battle = b
	battle.event.connect(_on_battle_event)
	battle.changed.connect(_refresh)
	_view.set_battle(battle)
	_log.clear()
	_refresh()


func _ai_controls(team: String) -> bool:
	return _enemy_ai.button_pressed if team == Battle.TEAM_ENEMY else _player_ai.button_pressed


func _end_turn() -> void:
	if not battle.started or _ai_running():
		return
	_view.animator.finish()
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
	if _view.animator.is_playing():
		return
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
		_update_unload_button()
		_show_info(_view.hover)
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
				if battle.can_heal(u, t) or battle.can_board(u, t):
					_view.heal_targets.append(t)
		# Once the carrier has moved, there is nothing else to show.
		if _view.move_cells.is_empty():
			_view.drop_cells = battle.unload_cells(u)
	_update_unload_button()
	_show_info(_view.hover)
	_view.queue_redraw()


func _update_unload_button() -> void:
	var u := _view.selected
	_unload_button.visible = u != null and not _ai_running() and not battle.unload_cells(u).is_empty()


## Shows where the selected carrier can set down its squad, instead of where it
## can fly.
func _show_landing() -> void:
	var u := _view.selected
	if u:
		_view.move_cells = {}
		_view.drop_cells = battle.unload_cells(u)
		_view.queue_redraw()


## Left-click selects; right-click gives the selected unit an order.
func _play_click(c: Vector2i, button: int) -> void:
	if _ai_running() or battle.winner() != "":
		return
	var sel := _view.selected
	var clicked := battle.unit_at(c)
	if button == MOUSE_BUTTON_LEFT:
		_select(clicked)
	elif sel and _view.drop_cells.has(c):
		var landed := sel.passenger
		battle.unload(sel, c)
		_select(landed)
	elif sel and clicked and _view.heal_targets.has(clicked) and battle.can_board(sel, clicked):
		battle.board(sel, clicked)
		_select(clicked)
	elif sel and clicked and _view.heal_targets.has(clicked):
		battle.heal(sel, clicked)
		_select(sel)
	elif sel and clicked and _view.targets.has(clicked):
		battle.attack(sel, clicked)
		_select(sel if sel.is_alive() else null)
	elif sel and (clicked == null or clicked == sel) and _view.move_cells.has(c) and c != sel.cell:
		battle.move_unit(sel, c)
		_select(sel)


## The winner, once the last blow has been shown.
func _shown_winner() -> String:
	return "" if _view.animator.is_playing() else battle.winner()


func _refresh_play() -> void:
	var w := _shown_winner()
	if w != "":
		_turn_label.text = "Victory" if w == Battle.TEAM_PLAYER else "Defeat"
	else:
		_turn_label.text = "Round %d · %s" % [battle.round_number, "Order and Levy" if battle.turn_team == Battle.TEAM_PLAYER else "Enemy"]
	_update_unload_button()
	_end_turn_button.disabled = w != "" or _ai_running()
	_hint.text = "Left-click selects a unit. Right-click a blue cell to move there, a red-ringed enemy to attack (the label shows figures it would kill), a green-ringed ally to heal or a green-ringed Stormcraft to board. Space ends the turn. A click on the field skips an animation."
	_show_info(_view.hover)


# --- Events ------------------------------------------------------------------

func _on_cell_pressed(c: Vector2i, button: int) -> void:
	if battle.started:
		_play_click(c, button)
	else:
		_setup_click(c, button)
	_show_info(c)


func _on_cell_dragged(_c: Vector2i, _button_index: int) -> void:
	pass


func _on_cell_hovered(c: Vector2i) -> void:
	_show_info(c)


func _on_battle_event(text: String) -> void:
	_log.append_text(text + "\n")


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event as InputEventKey).keycode == KEY_SPACE:
		_end_turn()
		get_viewport().set_input_as_handled()


func _figures_text(u: BattleUnit, kills: int, destroys: bool) -> String:
	if destroys:
		return ", destroying it" if not u.is_squad() else ", wiping it out"
	if not u.is_squad() or kills <= 0:
		return ""
	if u.has_trait("vehicle"):
		return ", %d destroyed" % kills
	return ", %d %s" % [kills, "figure falls" if kills == 1 else "figures fall"]


## The cover the whole unit gets where it stands, and where it would go if
## the pointer is on a cell it can move to.
func _cover_text(u: BattleUnit, pointed_at: Vector2i) -> String:
	if u.is_flyer():
		return "Cover: none, it flies"
	var t := "Cover %d%%" % battle.unit_cover(u, u.cell)
	if u == _view.selected and pointed_at != u.cell and (_view.move_cells.has(pointed_at) or _view.drop_cells.has(pointed_at)):
		t += ", %d%% if it moves here" % battle.unit_cover(u, pointed_at)
	if u.size() > 1:
		t += " (its most exposed square counts)"
	return t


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
		t += _cover_text(u, c) + "\n"
		if u.has_ranged():
			var w := u.ranged()
			t += "Ranged: power %d, range %s%d%s%s\n" % [w["power"], "%d–" % u.min_range() if u.min_range() > 0 else "", w["range"],
				", indirect" if u.is_indirect() else "", (", anti-vehicle" if w.get("anti_vehicle", false) else "") + (", anti-air" if w.get("anti_air", false) else "")]
		if u.has_melee():
			t += "Melee: power %d%s\n" % [u.melee()["power"], ", anti-vehicle" if u.melee().get("anti_vehicle", false) else ""]
		if u.weapon_id != "":
			t += "Weapons: %s\n" % battle.data.weapon(u.weapon_id)["name"]
		if u.specialist_id != "":
			t += "Attached: %s\n" % battle.data.specialists[u.specialist_id]["name"]
		if u.passenger:
			t += "Aboard: %s, %d figures\n" % [u.passenger.name, u.passenger.models()]
		var traits := u.traits()
		if not traits.is_empty():
			t += "Traits: %s\n" % ", ".join(traits)
		if battle.is_commanded(u, u.cell):
			t += "[color=#e0c070]Under the Captain's command: +%d%% damage[/color]\n" % int(battle.data.rule("command_bonus"))
		if u.has_ranged() and battle.is_pinned(u, u.cell):
			t += "[color=#e0b05a]Pinned in melee: can't shoot[/color]\n"
		if u.fleeing:
			t += "[color=#e0b05a]Broken: running for the edge of the field[/color]\n"
		elif u.is_shaken():
			t += "[color=#e0b05a]Shaken: may flee[/color]\n"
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
		t += "\n[color=#999999]This square: %s · move cost %d · cover %d%%%s[/color]" % [
			info["name"], info["move_cost"], info["cover"], " · blocks sight" if info["blocks_sight"] else ""]
	_info.text = t
