class_name BoardingScreen
extends BattleScreen
## A boarding played out on the decks of the enemy ship. FleetSandbox opens it
## over the battle between the fleets, and carries on there when it closes.

signal closed

var boarding: Boarding

var _recall_button: Button
var _return_button: Button


## Call before adding the screen to the tree.
func setup(new_boarding: Boarding) -> void:
	boarding = new_boarding


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	super()
	_view.set_ground_colours(Color(0.2, 0.22, 0.26), Color(0.25, 0.27, 0.31))
	_set_battle(boarding.battle)
	_log.append_text("[i]The boarders of %s break into %s.[/i]\n" % [boarding.ship.name, boarding.target.name])
	battle.start()


func _build_left() -> Control:
	var panel := _panel(330)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(UiKit.label("Boarding", "Title"))
	box.add_child(UiKit.label("%s, %s" % [boarding.target.name, boarding.target.type_name()], "Dim", true))
	box.add_child(UiKit.label("Clear the ship and it is yours. If your squads fall, they are lost, but so are the defenders they took with them." \
		if boarding.target.race() != "Bloom" else "Clear the ship and it burns. Nobody can crew a ship of the Bloom.", "Dim", true))
	box.add_child(_build_play_box())
	_enemy_ai.visible = false
	_player_ai.text = "AI plays your boarders"
	_recall_button = _button("Give up the boarding", _give_up)
	_recall_button.tooltip_text = "The squads still aboard are lost."
	_play_box.add_child(_recall_button)
	_return_button = _button("Back to the fleet", _finish)
	_return_button.theme_type_variation = "PrimaryButton"
	box.add_child(_return_button)
	return panel


func _refresh() -> void:
	var over := _shown_winner() != ""
	_play_box.visible = not over
	_return_button.visible = over
	_refresh_play()
	if over:
		var won := battle.winner() == Battle.TEAM_PLAYER
		_hint.text = "The boarders are lost." if not won else \
			("%s is burned out." if boarding.target.race() == "Bloom" else "%s is yours.") % boarding.target.name
	elif battle.turn_team == Battle.TEAM_PLAYER:
		_turn_label.text = "Round %d · Your boarders" % battle.round_number


func _give_up() -> void:
	_stop_ai()
	_finish()


func _finish() -> void:
	boarding.settle()
	closed.emit()
