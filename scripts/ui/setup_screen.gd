class_name SetupScreen
extends PanelContainer
## Campaign setup: customise the order and pick the starting situation. The
## crest and the world on the left follow what is chosen on the right.

signal start_requested(settings: CampaignSettings)
signal load_requested
signal sandbox_requested
signal fleet_sandbox_requested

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
var _sector: Sector
var _crest: TextureRect
var _planet: ColorRect
var _planet_name: Label
var _planet_note: Label


func _ready() -> void:
	_sector = Sector.load_from_file("res://data/sector.json")
	theme = UiKit.theme()
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(SectorMap.make_sky())
	_build_scene()

	var sides := HBoxContainer.new()
	add_child(sides)
	var left := Control.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sides.add_child(left)
	var center := CenterContainer.new()
	sides.add_child(center)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_right", 90)
	center.add_child(margin)
	var panel := FramedPanel.new()
	margin.add_child(panel)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(pad)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(500, 0)
	box.add_theme_constant_override("separation", 14)
	pad.add_child(box)
	box.add_child(UiKit.section("The order"))

	var grid := _grid(box)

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
	for w in _sector.all_worlds():
		_world_ids.append(w.id)
		var sub := _sector.subsector_of(w)
		_home.add_item(w.name if sub.is_empty() else "%s · %s" % [w.name, sub["name"]])
	_home.selected = _world_ids.find(settings.home_world)
	_add_row(grid, "Home world or anchorage", _home)

	_home.item_selected.connect(func(_i): _show_choices())
	_colour.color_changed.connect(func(_c): _show_choices())

	box.add_child(UiKit.section("How it begins"))
	grid = _grid(box)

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
	start.theme_type_variation = "PrimaryButton"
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
	var fleet_button := Button.new()
	fleet_button.text = "Fleet sandbox"
	fleet_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fleet_button.pressed.connect(func(): fleet_sandbox_requested.emit())
	row.add_child(fleet_button)
	var exit_button := Button.new()
	exit_button.text = "Exit game"
	exit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_button.pressed.connect(func(): get_tree().quit())
	row.add_child(exit_button)
	_show_choices()


## The left side: the game's name and the chosen world rising from below.
func _build_scene() -> void:
	var stage := Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.clip_contents = true
	add_child(stage)
	_planet = ColorRect.new()
	_planet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_planet)
	_crest = TextureRect.new()
	_crest.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	stage.add_child(_crest)
	var title := UiKit.label("Writ and Blood", "Title")
	title.add_theme_font_size_override("font_size", 84)
	var tagline := UiKit.label("Found your Chartered Order and choose how it begins.", "Dim")
	tagline.add_theme_font_size_override("font_size", 19)
	_planet_name = UiKit.label("", "Heading")
	_planet_name.add_theme_font_size_override("font_size", 26)
	_planet_note = UiKit.label("", "Dim")
	var words := [title, tagline, _planet_name, _planet_note]
	for l: Label in words:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.8))
		l.add_theme_constant_override("outline_size", 8)
		stage.add_child(l)
	var arrange := func():
		var across := stage.size.x - 660.0
		var middle := across / 2.0 + 10.0
		var big := maxf(across, stage.size.y) * 1.45
		_planet.size = Vector2(big, big)
		_planet.position = Vector2(middle - big / 2.0, stage.size.y * 1.12 - big / 2.0)
		_crest.size = Vector2(across, 170)
		_crest.position = Vector2(10, stage.size.y * 0.09)
		var y := stage.size.y * 0.09 + 176.0
		for i in 2:
			words[i].size = Vector2(across, 0)
			words[i].position = Vector2(10, y + i * 104.0)
		for i in [2, 3]:
			words[i].size = Vector2(across, 0)
			words[i].position = Vector2(10, stage.size.y - 170.0 + (i - 2) * 36.0)
	stage.resized.connect(arrange)


## Shows the chosen colours and world.
func _show_choices() -> void:
	_crest.texture = Sprites.icon("crest", 160, _colour.color)
	var w := _sector.get_world(_world_ids[_home.selected])
	_planet.material = PlanetLook.make_material(w)
	_planet_name.text = w.name
	_planet_note.text = "%s · %d million people" % [GameScreen.CULTURE_NAMES[w.culture], w.population]


func _grid(parent: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	parent.add_child(grid)
	return grid


func _option(names: Array, selected: int) -> OptionButton:
	var ob := OptionButton.new()
	for n in names:
		ob.add_item(n)
	ob.selected = selected
	return ob


func _add_row(grid: GridContainer, label_text: String, control: Control) -> void:
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(190, 0)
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
