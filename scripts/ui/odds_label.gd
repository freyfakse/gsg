class_name OddsLabel
extends Label
## Shows a Forecast as it takes shape, and stops it when it is no longer shown.

var forecast: Forecast


func _init(new_forecast: Forecast) -> void:
	forecast = new_forecast
	text = forecast.text()
	tooltip_text = "Trial battles from the same start, with the AI on both sides. You may well do better yourself."
	mouse_filter = Control.MOUSE_FILTER_PASS


func _process(_delta: float) -> void:
	text = forecast.text()
	if forecast.is_done():
		var chance := forecast.chance()
		add_theme_color_override("font_color", UiKit.GOOD if chance >= 0.7 else (UiKit.WARN if chance >= 0.45 else UiKit.BAD))
		set_process(false)


func _exit_tree() -> void:
	forecast.stop()
