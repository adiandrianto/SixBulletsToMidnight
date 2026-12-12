extends StoryTableau


func _draw() -> void:
	box(0, 0, 480, 270, Color("311820"))
	glow(256, 91, 224, 160, Color("cb342b"))
	for x in [0, 49, 94, 362, 410, 459]:
		box(x, 0, 23, 185, INK)
		box(x + 19, 0, 3, 182, Color("612328"))
		box(x - 5, 139, 33, 41, INK)
	for radius in [64, 57, 49]:
		draw_circle(Vector2(250, 71), radius, INK if radius != 57 else RED)
	draw_circle(Vector2(250, 71), 45, Color("ff5242"))
	for i in 16:
		var tip := Vector2(250, 71) + Vector2.from_angle(i * PI / 8) * 61
		stroke(250, 71, tip.x, tip.y, INK, 2)
	draw_circle(Vector2(250, 71), 23, INK)
	draw_circle(Vector2(250, 71), 19, RED)
	box(247, 54, 6, 35, INK)
	box(238, 64, 24, 5, INK)
	glow(249, 95, 113, 101, Color("ff24155a"))
	gambler(91, 94, 1.37, RED)
	# Vane's high collar and undertaker's hat.
	shape([
		291, 179, 307, 106, 333, 92, 324, 81, 338, 84, 335, 56,
		362, 56, 356, 85, 371, 79, 364, 96, 393, 112, 407, 180
	], INK)
	box(320, 53, 55, 5, INK)
	box(331, 25, 32, 30, INK)
	box(331, 45, 32, 6, Color("552328"))
	shape([338, 90, 349, 99, 357, 91, 348, 129], Color("dcc2a4"))
	stroke(337, 68, 343, 69, RED, 2)
	for x: int in [34, 49, 142, 154, 169, 291, 305, 412, 428, 445]:
		var y := 113 + x % 20
		box(x, y, 4, 42, Color("bd9278"))
		glow(x + 2, y - 4, 18, 22, Color("ffab5599"))
		shape([x, y, x + 2 + sin(time * PI * 6 + x), y - 8, x + 4, y], CREAM)
	box(0, 158, 480, 112, INK)
	shape([149, 158, 171, 135, 286, 135, 327, 156, 289, 173, 177, 173], Color("55202a"))
	shape([149, 155, 172, 132, 285, 132, 327, 155], INK)
	stroke(149, 155, 327, 155, RED, 2)
	# The lid lifts away from the audience.
	draw_set_transform(Vector2(171, 136), -0.36 * reveal)
	box(0, -6, 120, 7, NIGHT)
	box(0, -7, 120, 1, RED)
	draw_set_transform(Vector2.ZERO)
	if reveal > 0:
		draw_set_transform(Vector2(232, 156), 0, Vector2(1, reveal))
		shape([-30, 0, -21, -24, -16, -47, -9, -55, 7, -55, 17, -46, 20, -25, 34, 0], INK)
		shape([-12, -38, 0, -49, 10, -41, 9, -28, 1, -20, -9, -27], Color("dac6b6"))
		shape([-18, -9, -8, -19, 1, -11, 12, -19, 24, 0, -22, 0], Color("c4aea1"))
		for x in [-6, 4]:
			box(x, -34, 4, 2, RED)
			glow(x + 2, -33, 6, 5, RED)
		draw_set_transform(Vector2.ZERO)
	dust(24, 186, 1, GOLD)
