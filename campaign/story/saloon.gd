extends StoryTableau


func _draw() -> void:
	glow(242 + 2 * sin(time * PI / 2), 40, 42, 47, Color(CREAM, 0.18 + 0.05 * sin(time * 3 * PI)))
	dust(13, 52, 1, CREAM)
	# Turn the queen over on the address cue.
	var width := maxf(0.05, absf(cos(reveal * PI)))
	draw_set_transform(Vector2(264 - 49 * reveal, 125 - 17 * sin(reveal * PI)), -0.12 - reveal * 0.15, Vector2(width, 1))
	box(-17, -10, 35, 22, INK)
	box(-16, -9, 33, 19, CREAM)
	if reveal < 0.5:
		draw_string(ThemeDB.fallback_font, Vector2(-14, 3), "Q", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RED)
		shape([1, -2, 4, -5, 7, -3, 10, -5, 13, -2, 7, 5], RED)
	else:
		for i in 3:
			box(-12, i * 4 - 5, 24 - i * 4, 1, NIGHT)
			box(-9 + i * 3, i * 4 - 6, 2, 3, NIGHT)
