extends Control
## Entry point: campaign setup, the game, and the Escape menu.

var state: GameState
var _game: GameScreen
var _menu: EscMenu
## CombatSandbox or FleetSandbox, while one is open.
var _sandbox: Control


func _ready() -> void:
	_show_setup()


func _show_setup() -> void:
	_clear()
	state = null
	var setup := SetupScreen.new()
	add_child(setup)
	setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup.start_requested.connect(_start_campaign)
	setup.load_requested.connect(func(): _open_menu())
	setup.sandbox_requested.connect(_show_sandbox.bind(CombatSandbox))
	setup.fleet_sandbox_requested.connect(_show_sandbox.bind(FleetSandbox))


func _show_sandbox(kind: GDScript) -> void:
	_clear()
	_sandbox = kind.new()
	add_child(_sandbox)
	_sandbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sandbox.exit_requested.connect(_show_setup)


func _start_campaign(settings: CampaignSettings) -> void:
	_show_game(GameState.new_campaign(settings))


func _show_game(game_state: GameState) -> void:
	_clear()
	state = game_state
	CombatData.order_colour = state.order.colour
	_game = GameScreen.new()
	add_child(_game)
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game.setup(state)


func _clear() -> void:
	_close_menu()
	_game = null
	_sandbox = null
	CombatData.order_colour = Color.TRANSPARENT
	for child in get_children():
		child.queue_free()


func _open_menu() -> void:
	if _menu:
		return
	_menu = EscMenu.new()
	_menu.state = state
	_menu.resume_requested.connect(_close_menu)
	_menu.new_campaign_requested.connect(_show_setup)
	_menu.game_loaded.connect(_show_game)
	add_child(_menu)
	if _game:
		_game.set_paused(true)


func _close_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null
	if _game:
		_game.set_paused(false)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _sandbox:
		_show_setup()
	elif _menu:
		_close_menu()
	elif _game and (_game.close_prompt() or _game.close_page()):
		pass
	elif _game:
		_open_menu()
