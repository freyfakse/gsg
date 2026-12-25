class_name FramedPanel
extends PanelContainer
## A panel with brass brackets on its corners.

const ARM := 16.0


func _draw() -> void:
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at: Vector2 = corner * size + Vector2(1, 1) - corner * 2.0
		var inward: Vector2 = Vector2.ONE - corner * 2.0
		draw_polyline(PackedVector2Array([at + Vector2(ARM * inward.x, 0), at, at + Vector2(0, ARM * inward.y)]), UiKit.BRASS, 2.0)
