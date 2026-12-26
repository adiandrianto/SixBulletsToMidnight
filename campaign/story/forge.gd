extends StoryTableau


func _draw() -> void:
	var flame := sin(time * PI * 4) + sin(time * PI * 7)
	glow(246, 68, 74 + 4 * flame, 56, Color(CREAM, 0.19 + flame * 0.035))
	dust(23, 34, 5, CREAM)
	# Silver cross on the anvil dissolves into the blessed cylinder.
	var silver := Color(CREAM, 1.0 - reveal)
	box(199, 64, 5, 22, Color(INK, silver.a))
	box(193, 69, 17, 5, Color(INK, silver.a))
	box(200, 65, 3, 20, silver)
	box(194, 70, 15, 3, silver)
	if reveal > 0:
		draw_set_transform(Vector2(226 - 21 * reveal, 75), 0, Vector2.ONE * reveal)
		draw_circle(Vector2.ZERO, 12, INK)
		draw_circle(Vector2.ZERO, 10, Color("77716a"))
		for i in 6:
			var center := Vector2.UP.rotated(i * TAU / 6) * 6
			draw_circle(center, 3, GOLD if i == 0 else INK)
		glow(0, -6, 16, 14, Color(GOLD, 0.64 + flame * 0.08))
