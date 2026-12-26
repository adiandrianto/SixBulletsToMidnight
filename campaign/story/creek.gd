extends StoryTableau


func _draw() -> void:
	for i in 18:
		var phase := time * PI + i * 43
		var x := 168 + 52 * sin(i * 2.1) + 6 * sin(phase)
		box(roundf(x), 196 + i * 2, 9 + roundf(6 * sin(phase)), 1, Color(CREAM, 0.68))
	# Moonlight catches the three fresh bouquets.
	for x in [253, 296, 342]:
		var shine := 0.35 + 0.12 * sin(time * PI + x)
		glow(x, 164, 24, 16, Color(CREAM, shine * reveal))
	for i in 3:
		var phase := fposmod(time / 4 + i / 3.0, 1)
		draw_set_transform(Vector2(111, 204), 0, Vector2(1, 0.15))
		draw_arc(Vector2.ZERO, 4 + phase * 48, 0, TAU, 44, Color(CREAM, (1 - phase) * reveal * 0.6), 1)
