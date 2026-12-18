extends Control
## Entry point: shows campaign setup, then the game.

var state: GameState


func _ready() -> void:
	_show_setup()


func _show_setup() -> void:
	_clear()
	var setup := SetupScreen.new()
	add_child(setup)
	setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup.start_requested.connect(_start_campaign)


func _start_campaign(settings: CampaignSettings) -> void:
	state = GameState.new_campaign(settings)
	_clear()
	var game := GameScreen.new()
	add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.setup(state)
	game.new_campaign_requested.connect(_show_setup)


func _clear() -> void:
	for child in get_children():
		child.queue_free()
