class_name UiKit
extends RefCounted
## The look shared by every screen: colours, fonts, the theme, and the small
## pieces that pages are put together from.
##
## Set theme() on a screen's root and plain controls below it look right.
## Special kinds are theme variations: "Title", "Heading", "Caption" and "Dim"
## labels, and "PrimaryButton", "NavButton" and "QuietButton" buttons.

const INK := Color(0.055, 0.065, 0.09)
const PANEL := Color(0.075, 0.088, 0.12, 0.95)
const RAISED := Color(0.145, 0.165, 0.215)
const LINE := Color(0.27, 0.31, 0.39)
const BRASS := Color(0.84, 0.72, 0.47)
const BRASS_DIM := Color(0.46, 0.40, 0.28)
const TEXT := Color(0.89, 0.91, 0.94)
const TEXT_DIM := Color(0.60, 0.65, 0.73)
const GOOD := Color("8fbf7f")
const WARN := Color("e0b05a")
const BAD := Color("e06c5a")

const BODY := preload("res://assets/fonts/barlow-latin-500-normal.woff2")
const BOLD := preload("res://assets/fonts/barlow-latin-600-normal.woff2")
const ITALIC := preload("res://assets/fonts/barlow-latin-400-italic.woff2")
const DISPLAY := preload("res://assets/fonts/alegreya-sc-latin-700-normal.woff2")

static var _theme: Theme


static func theme() -> Theme:
	if _theme == null:
		_theme = _make_theme()
	return _theme


static func _box(fill: Color, border := Color.TRANSPARENT, h := 10.0, v := 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(1 if border.a > 0.0 else 0)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	return sb


static func _make_theme() -> Theme:
	var t := Theme.new()
	for font: FontFile in [BODY, BOLD, ITALIC, DISPLAY]:
		font.fallbacks = [ThemeDB.fallback_font]
	t.default_font = BODY
	t.default_font_size = 16

	t.set_color("font_color", "Label", TEXT)
	_label_kind(t, "Title", DISPLAY, 28, TEXT)
	_label_kind(t, "Heading", DISPLAY, 19, BRASS)
	_label_kind(t, "Caption", BODY, 13, TEXT_DIM)
	_label_kind(t, "Dim", BODY, 15, TEXT_DIM)
	_label_kind(t, "Value", BOLD, 17, TEXT)

	t.set_font("normal_font", "RichTextLabel", BODY)
	t.set_font("bold_font", "RichTextLabel", BOLD)
	t.set_font("italics_font", "RichTextLabel", ITALIC)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_constant("line_separation", "RichTextLabel", 2)

	var panel := _box(PANEL, LINE, 16, 14)
	panel.shadow_color = Color(0, 0, 0, 0.4)
	panel.shadow_size = 10
	t.set_stylebox("panel", "PanelContainer", panel)
	var side := _box(Color(PANEL, 1.0), Color.TRANSPARENT, 14, 14)
	side.set_corner_radius_all(0)
	side.border_color = LINE
	side.border_width_left = 1
	side.border_width_right = 1
	t.set_type_variation("SidePanel", "PanelContainer")
	t.set_stylebox("panel", "SidePanel", side)
	t.set_type_variation("Plate", "PanelContainer")
	t.set_stylebox("panel", "Plate", _box(Color(RAISED, 0.45), Color(LINE, 0.5), 12, 9))

	for kind in ["Button", "OptionButton", "ColorPickerButton"]:
		_button_kind(t, kind, _box(RAISED, LINE), _box(RAISED.lightened(0.08), BRASS_DIM.lightened(0.2)),
			_box(Color(0.25, 0.22, 0.16), BRASS), _box(Color(RAISED, 0.35), Color(LINE, 0.4)), TEXT, BRASS.lightened(0.3))
	t.set_font_size("font_size", "Button", 15)
	t.set_font_size("font_size", "OptionButton", 15)
	t.set_stylebox("focus", "Button", _box(Color.TRANSPARENT, BRASS))
	t.set_stylebox("focus", "OptionButton", _box(Color.TRANSPARENT, BRASS))
	t.set_stylebox("focus", "ColorPickerButton", _box(Color.TRANSPARENT, BRASS))

	t.set_type_variation("PrimaryButton", "Button")
	_button_kind(t, "PrimaryButton", _box(BRASS.darkened(0.12), BRASS.lightened(0.25), 16, 8), _box(BRASS.lightened(0.12), BRASS.lightened(0.4), 16, 8),
		_box(BRASS.darkened(0.3), BRASS, 16, 8), _box(Color(BRASS_DIM, 0.25), Color(BRASS_DIM, 0.5), 16, 8), INK, INK)
	t.set_font("font", "PrimaryButton", DISPLAY)
	t.set_font_size("font_size", "PrimaryButton", 20)

	t.set_type_variation("QuietButton", "Button")
	_button_kind(t, "QuietButton", _box(Color.TRANSPARENT), _box(Color(1, 1, 1, 0.07)), _box(Color(1, 1, 1, 0.12)),
		_box(Color.TRANSPARENT), TEXT_DIM, TEXT)

	t.set_type_variation("NavButton", "Button")
	var open := _box(Color(BRASS, 0.13), BRASS, 9, 5)
	open.set_border_width_all(0)
	open.border_width_bottom = 3
	open.set_corner_radius_all(0)
	_button_kind(t, "NavButton", _box(Color.TRANSPARENT, Color.TRANSPARENT, 9, 5), _box(Color(1, 1, 1, 0.06), Color.TRANSPARENT, 9, 5),
		open, _box(Color.TRANSPARENT, Color.TRANSPARENT, 9, 5), TEXT_DIM.lightened(0.2), BRASS.lightened(0.2))
	t.set_font_size("font_size", "NavButton", 13)
	t.set_constant("h_separation", "NavButton", 1)

	var none := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		t.set_stylebox(state, "CheckBox", none)
	t.set_icon("unchecked", "CheckBox", Sprites.icon("box", 22, TEXT_DIM))
	t.set_icon("checked", "CheckBox", Sprites.icon("box_checked", 22, BRASS))
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_color("font_color", "CheckBox", TEXT_DIM)

	t.set_stylebox("normal", "LineEdit", _box(INK, LINE, 10, 6))
	t.set_stylebox("focus", "LineEdit", _box(Color.TRANSPARENT, BRASS, 10, 6))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("selection_color", "LineEdit", Color(BRASS, 0.35))

	t.set_stylebox("panel", "ItemList", _box(Color(INK, 0.7), Color(LINE, 0.6), 6, 6))
	t.set_stylebox("focus", "ItemList", none)
	var picked := _box(Color(BRASS, 0.18), Color(BRASS, 0.7), 6, 3)
	for state in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		t.set_stylebox(state, "ItemList", picked)
	t.set_stylebox("hovered", "ItemList", _box(Color(1, 1, 1, 0.05)))
	t.set_stylebox("cursor", "ItemList", none)
	t.set_stylebox("cursor_unfocused", "ItemList", none)
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", BRASS.lightened(0.35))
	t.set_color("guide_color", "ItemList", Color(LINE, 0.25))
	t.set_constant("v_separation", "ItemList", 7)
	t.set_constant("h_separation", "ItemList", 16)

	t.set_stylebox("panel", "PopupMenu", _box(Color(PANEL, 1.0), LINE, 6, 6))
	t.set_stylebox("hover", "PopupMenu", _box(Color(BRASS, 0.2)))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", BRASS.lightened(0.35))
	t.set_stylebox("panel", "TooltipPanel", _box(INK, BRASS_DIM, 10, 7))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 14)

	var groove := _box(Color(INK, 0.6), Color.TRANSPARENT, 3, 3)
	for bar in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", bar, groove)
		t.set_stylebox("grabber", bar, _box(LINE, Color.TRANSPARENT, 3, 3))
		t.set_stylebox("grabber_highlight", bar, _box(BRASS_DIM, Color.TRANSPARENT, 3, 3))
		t.set_stylebox("grabber_pressed", bar, _box(BRASS, Color.TRANSPARENT, 3, 3))
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 8)
	var rule := StyleBoxLine.new()
	rule.color = Color(LINE, 0.8)
	t.set_stylebox("separator", "HSeparator", rule)
	var upright := rule.duplicate()
	upright.vertical = true
	t.set_stylebox("separator", "VSeparator", upright)
	return t


static func _label_kind(t: Theme, kind: String, font: Font, size: int, colour: Color) -> void:
	t.set_type_variation(kind, "Label")
	t.set_font("font", kind, font)
	t.set_font_size("font_size", kind, size)
	t.set_color("font_color", kind, colour)


static func _button_kind(t: Theme, kind: String, normal: StyleBox, hover: StyleBox, pressed: StyleBox, disabled: StyleBox,
		text: Color, lit: Color) -> void:
	t.set_stylebox("normal", kind, normal)
	t.set_stylebox("hover", kind, hover)
	t.set_stylebox("pressed", kind, pressed)
	t.set_stylebox("hover_pressed", kind, pressed)
	t.set_stylebox("disabled", kind, disabled)
	for part in ["font", "icon"]:
		var plain := text
		# Icons that bring their own colours (units, swatches) keep them.
		if part == "icon" and kind in ["Button", "OptionButton"]:
			continue
		var middle := "_" if part == "font" else "_normal_"
		t.set_color(part + middle + "color", kind, plain)
		t.set_color(part + "_hover_color", kind, lit)
		t.set_color(part + "_pressed_color", kind, lit)
		t.set_color(part + "_hover_pressed_color", kind, lit)
		t.set_color(part + "_focus_color", kind, plain)
		t.set_color(part + "_disabled_color", kind, Color(TEXT_DIM, 0.55))


# --- Pieces ------------------------------------------------------------------

static func label(text: String, kind := "", wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = kind
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func tinted(text: String, colour: Color, kind := "", wrap := false) -> Label:
	var l := label(text, kind, wrap)
	l.add_theme_color_override("font_color", colour)
	return l


static func icon(symbol: String, size: int, colour := TEXT_DIM) -> TextureRect:
	var r := TextureRect.new()
	r.texture = Sprites.icon(symbol, size, colour)
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A heading with a rule running out to the right of it.
static func section(text: String, note := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_child(label(text, "Heading"))
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rule)
	if note != "":
		row.add_child(label(note, "Caption"))
	return row


## One line of a table: what it is on the left, how much on the right.
static func entry(name: String, value: String, symbol := "", colour := TEXT) -> HBoxContainer:
	var row := HBoxContainer.new()
	if symbol != "":
		row.add_child(icon(symbol, 17))
	var l := label(name, "Dim")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	row.add_child(l)
	row.add_child(tinted(value, colour, "Value"))
	return row


static func meter(value: float, most: float, colour: Color, height := 8.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = most
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := _box(INK, Color(LINE, 0.7), 0, 0)
	back.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", back)
	var fill := _box(colour, Color.TRANSPARENT, 0, 0)
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


static func opinion_colour(opinion: float) -> Color:
	return GOOD if opinion >= 60.0 else (BAD if opinion < 40.0 else WARN)


## A slightly raised plate to group things on. Returns the plate and its column.
static func plate() -> Array:
	var p := PanelContainer.new()
	p.theme_type_variation = "Plate"
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	p.add_child(col)
	return [p, col]
