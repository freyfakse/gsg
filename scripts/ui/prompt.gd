class_name Prompt
extends Control
## A question in the middle of the screen, with everything behind it dimmed.
## Add lines and choices, then add it to the screen. Escape picks the last
## choice, so put the one that changes nothing there.

var _column: VBoxContainer
var _choices: VBoxContainer
var _way_out: Callable


func _init(title: String, symbol := "", colour := UiKit.BRASS) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := FramedPanel.new()
	panel.custom_minimum_size = Vector2(500, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	margin.add_child(outer)
	_column = VBoxContainer.new()
	outer.add_child(_column)
	_choices = VBoxContainer.new()
	outer.add_child(_choices)
	var head := HBoxContainer.new()
	if symbol != "":
		head.add_child(UiKit.icon(symbol, 28, colour))
	head.add_child(UiKit.label(title, "Title"))
	_column.add_child(head)
	_column.add_child(HSeparator.new())


func add_line(control: Control) -> void:
	_column.add_child(control)


func add_choice(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		b.theme_type_variation = "PrimaryButton"
	_way_out = func():
		queue_free()
		action.call()
	b.pressed.connect(_way_out)
	_choices.add_child(b)
	return b


## Takes the last choice.
func dismiss() -> void:
	_way_out.call()
