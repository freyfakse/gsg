class_name EscMenu
extends Control
## The pause menu: resume, save, load, new campaign and exit.

signal resume_requested
signal new_campaign_requested
signal game_loaded(state: GameState)

## The running campaign, or null when opened from the setup screen (load only).
var state: GameState

var _panel_box: VBoxContainer
var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := FramedPanel.new()
	panel.custom_minimum_size = Vector2(440, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	_panel_box = VBoxContainer.new()
	_panel_box.add_theme_constant_override("separation", 10)
	margin.add_child(_panel_box)
	if state == null:
		show_load()
	else:
		show_main()


func _clear() -> void:
	for child in _panel_box.get_children():
		_panel_box.remove_child(child)
		child.queue_free()


func _title(text: String) -> void:
	if state:
		var crest := UiKit.icon("crest", 88, state.order.colour)
		_panel_box.add_child(crest)
	var l := UiKit.label(text, "Title")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_box.add_child(l)


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(action)
	_panel_box.add_child(b)
	return b


func _add_status() -> void:
	_status = Label.new()
	_status.visible = false
	_status.theme_type_variation = "Dim"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_box.add_child(_status)


func _set_status(text: String) -> void:
	_status.text = text
	_status.visible = true


func show_main() -> void:
	_clear()
	_title("Paused")
	_button("Resume", func(): resume_requested.emit()).theme_type_variation = "PrimaryButton"
	_button("Save campaign", show_save)
	_button("Load campaign", show_load)
	_button("New campaign", func(): new_campaign_requested.emit())
	_button("Exit game", func(): get_tree().quit())
	_add_status()


func show_save() -> void:
	_clear()
	_title("Save campaign")
	var name_edit := LineEdit.new()
	name_edit.text = "%s, %s" % [state.order.name, state.date_string()]
	name_edit.select_all_on_focus = true
	_panel_box.add_child(name_edit)
	_button("Save", func():
		var path := SaveSystem.save(state, name_edit.text)
		show_main()
		_set_status("Saved." if path != "" else "Saving failed."))
	var existing := SaveSystem.list_saves()
	if not existing.is_empty():
		var hint := Label.new()
		hint.text = "Or overwrite an existing save:"
		_panel_box.add_child(hint)
		var list := _save_list(existing)
		list.item_activated.connect(func(i):
			SaveSystem.save(state, existing[i]["name"])
			show_main()
			_set_status("Saved over \"%s\"." % existing[i]["name"]))
	_button("Back", show_main)
	name_edit.grab_focus()


func show_load() -> void:
	_clear()
	_title("Load campaign")
	var saves := SaveSystem.list_saves()
	if saves.is_empty():
		var none := Label.new()
		none.text = "No saved campaigns yet."
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_panel_box.add_child(none)
	else:
		var list := _save_list(saves)
		var load_it := func(i: int):
			var gs := SaveSystem.load_game(saves[i]["path"])
			if gs:
				game_loaded.emit(gs)
		list.item_activated.connect(load_it)
		_button("Load selected", func():
			var sel := list.get_selected_items()
			if not sel.is_empty():
				load_it.call(sel[0]))
	if state == null:
		_button("Back", func(): resume_requested.emit())
	else:
		_button("Back", show_main)


func _save_list(saves: Array[Dictionary]) -> ItemList:
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 220)
	for s in saves:
		var idx := list.add_item("%s\n%s" % [s["name"], s["detail"]])
		list.set_item_tooltip(idx, s["path"])
	if list.item_count > 0:
		list.select(0)
	_panel_box.add_child(list)
	return list
