class_name SetupScreen
extends PanelContainer
## Campaign setup: customise the order and pick the starting situation.

signal start_requested(settings: CampaignSettings)
signal load_requested
signal sandbox_requested

var settings := CampaignSettings.new()
var _world_ids: Array[String] = []

var _name_edit: LineEdit
var _colour: ColorPickerButton
var _base: OptionButton
var _home: OptionButton
var _preset: OptionButton
var _strength: OptionButton
var _strain: OptionButton
var _situation: OptionButton
var _syncing := false


func _ready() -> void:
	var sector := Sector.load_from_file("res://data/sector.json")

	var center := CenterContainer.new()
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := Label.new()
	title.text = "Writ and Blood"
	title.add_theme_font_size_override("font_size", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Found your Chartered Order and choose how it begins."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.modulate = Color(1, 1, 1, 0.7)
	box.add_child(subtitle)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)

	_name_edit = LineEdit.new()
	_name_edit.text = settings.order_name
	_add_row(grid, "Order name", _name_edit)

	_colour = ColorPickerButton.new()
	_colour.color = settings.colour
	_colour.custom_minimum_size = Vector2(0, 32)
	_add_row(grid, "Colours", _colour)

	_base = _option(CampaignSettings.BASE_NAMES, settings.base)
	_add_row(grid, "Base", _base)

	_home = OptionButton.new()
	for w in sector.all_worlds():
		_world_ids.append(w.id)
		var sub := sector.subsector_of(w)
		_home.add_item(w.name if sub.is_empty() else "%s · %s" % [w.name, sub["name"]])
	_home.selected = _world_ids.find(settings.home_world)
	_add_row(grid, "Home world or anchorage", _home)

	grid.add_child(HSeparator.new())
	grid.add_child(HSeparator.new())

	_preset = OptionButton.new()
	for p in CampaignSettings.PRESETS:
		_preset.add_item(p)
	_preset.add_item("Custom")
	_preset.item_selected.connect(_on_preset_selected)
	_add_row(grid, "Preset", _preset)

	_strength = _option(CampaignSettings.STRENGTH_NAMES, settings.strength)
	_strain = _option(CampaignSettings.STRAIN_NAMES, settings.strain)
	_situation = _option(CampaignSettings.SITUATION_NAMES, settings.situation)
	for ob in [_strength, _strain, _situation]:
		ob.item_selected.connect(_on_setting_changed)
	_add_row(grid, "Strength", _strength)
	_add_row(grid, "Vael strain", _strain)
	_add_row(grid, "Situation", _situation)
	_sync_preset()

	var start := Button.new()
	start.text = "Take up the Writ"
	start.custom_minimum_size = Vector2(0, 44)
	start.pressed.connect(_on_start)
	box.add_child(start)

	var row := HBoxContainer.new()
	box.add_child(row)
	var load_button := Button.new()
	load_button.text = "Load campaign"
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.pressed.connect(func(): load_requested.emit())
	row.add_child(load_button)
	var sandbox_button := Button.new()
	sandbox_button.text = "Combat sandbox"
	sandbox_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sandbox_button.pressed.connect(func(): sandbox_requested.emit())
	row.add_child(sandbox_button)
	var exit_button := Button.new()
	exit_button.text = "Exit game"
	exit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_button.pressed.connect(func(): get_tree().quit())
	row.add_child(exit_button)


func _option(names: Array, selected: int) -> OptionButton:
	var ob := OptionButton.new()
	for n in names:
		ob.add_item(n)
	ob.selected = selected
	return ob


func _add_row(grid: GridContainer, label_text: String, control: Control) -> void:
	var label := Label.new()
	label.text = label_text
	grid.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(control)


func _on_preset_selected(index: int) -> void:
	var preset := _preset.get_item_text(index)
	if not CampaignSettings.PRESETS.has(preset):
		return
	settings.apply_preset(preset)
	_syncing = true
	_strength.selected = settings.strength
	_strain.selected = settings.strain
	_situation.selected = settings.situation
	_syncing = false


func _on_setting_changed(_index: int) -> void:
	if _syncing:
		return
	settings.strength = _strength.selected as CampaignSettings.Strength
	settings.strain = _strain.selected as CampaignSettings.Strain
	settings.situation = _situation.selected as CampaignSettings.Situation
	_sync_preset()


func _sync_preset() -> void:
	var preset := settings.preset_name()
	for i in _preset.item_count:
		if _preset.get_item_text(i) == preset:
			_preset.selected = i


func _on_start() -> void:
	settings.order_name = _name_edit.text.strip_edges() if _name_edit.text.strip_edges() != "" else "Nameless Order"
	settings.colour = _colour.color
	settings.base = _base.selected as CampaignSettings.Base
	settings.home_world = _world_ids[_home.selected]
	start_requested.emit(settings)
