extends StoryTableau


func _draw() -> void:
	for tip in [Vector2(164, 63), Vector2(156, 76), Vector2(172, 76), Vector2(460, 71), Vector2(452, 85), Vector2(470, 84), Vector2(270, 83), Vector2(122, 124)]:
		var flicker := sin(time * TAU * 3 + tip.x)
		glow(tip.x, tip.y, 11 + flicker, 16 + flicker * 2, Color(CREAM, 0.33 + 0.13 * flicker))
		box(tip.x, tip.y - 2 + roundf(flicker), 1, 4, CREAM)
	dust(21, 182, 1, CREAM)
	# The coffin is already open. Lucille wakes on her own cue.
	if reveal > 0:
		box(208, 187, 6, 2 * reveal, INK)
		box(210, 187, 3, 2 * reveal, RED)
		box(211, 187, 1, reveal, CREAM)
		box(224, 184, 4, 2 * reveal, INK)
		box(225, 184, 2, 2 * reveal, RED)
