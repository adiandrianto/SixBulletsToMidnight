extends StoryTableau


func _draw() -> void:
	# The bell moves independently of its clapper in the empty arch.
	draw_set_transform(Vector2(172, 43), 0.29 * sin(time * PI))
	box(-1, -1, 2, 10, INK)
	shape([-7, 20, -5, 17, -4, 10, -2, 8, 2, 8, 4, 10, 5, 17, 7, 20], INK)
	box(-4, 18, 8, 1, NIGHT)
	draw_circle(Vector2(2 * sin(time * PI - 1), 21), 1.6, INK)
	draw_set_transform(Vector2.ZERO)
	for x in [180, 241]:
		glow(x, 136, 14, 17, Color(CREAM, 0.29 + 0.09 * sin(time * TAU + x)))
	var shadow := Color(INK, reveal * 0.9)
	var pos := 150 - 4 * reveal
	draw_circle(Vector2(pos, 137), 2.6, shadow)
	shape([pos - 3, 140, pos + 3, 140, pos + 6, 152, pos - 6, 152], shadow)
