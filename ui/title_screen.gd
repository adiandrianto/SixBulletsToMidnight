extends Control

signal enter_requested


func _ready() -> void:
	%Enter.pressed.connect(enter_requested.emit)
	%Enter.grab_focus()
	$Art.modulate = Color.BLACK
	create_tween().tween_property($Art, "modulate", Color.WHITE, 0.45).set_trans(Tween.TRANS_SINE)
	resized.connect(queue_redraw)


func _draw() -> void:
	var brass := Color("ad8552")
	var ivory := Color("efd8ae")
	var center := Vector2(floorf(size.x / 2.0), size.y - 33)
	for side: int in [-1, 1]:
		var axis := Vector2(side, 0)
		draw_line(center + axis * 82, center + axis * 158, brass, 1.0)
		for distance: int in [82, 148, 158]:
			var p := center + axis * distance
			var radius := 3 if distance == 148 else 2
			draw_colored_polygon(PackedVector2Array([
				p + Vector2.UP * radius, p + Vector2.RIGHT * radius,
				p + Vector2.DOWN * radius, p + Vector2.LEFT * radius,
			]), ivory)
