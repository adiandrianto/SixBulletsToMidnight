extends StoryTableau


func _draw() -> void:
	box(0, 0, 480, 145, Color("493134"))
	for row in 10:
		for col in 14:
			box(col * 39 - (row % 2) * 19, row * 16, 38, 15, Color("342327"))
	var flicker := sin(time * PI * 4) + sin(time * PI * 7)
	glow(228, 75, 209 + 6 * flicker, 158, Color("f79542"))
	draw_circle(Vector2(225, 84), 62, NIGHT)
	draw_circle(Vector2(225, 84), 51, Color("a43b20"))
	box(172, 76, 105, 50, Color("b44621"))
	for i in 12:
		var x := 175 + i * 9
		var tip := 61 + sin(i * 48 + time * PI * 3) * 15
		shape([x - 5, 104, x + 3, tip, x + 6, tip + 15, x + 13, 104], GOLD)
	glow(221, 94, 85, 69, CREAM)
	for x in [51, 65, 139, 329, 419]:
		stroke(x, 0, x, 29 + x % 19, INK, 2)
		draw_arc(Vector2(x - 4, 29 + x % 19), 4, 0, PI, 12, INK, 2)
	gambler(98, 51, 1.35, GOLD)
	# The smith's brow, beard and rolled sleeve catch the fire.
	shape([
		480, 145, 480, 48, 408, 26, 396, 3, 379, -2, 351, 0,
		329, 12, 324, 27, 327, 31, 315, 44, 322, 45, 319, 66,
		329, 78, 353, 64, 356, 77, 326, 90, 293, 69, 277, 76,
		322, 118, 387, 106, 397, 145
	], INK)
	shape([325, 24, 330, 31, 317, 43, 327, 45, 322, 51, 320, 46, 314, 44], GOLD)
	shape([321, 53, 338, 45, 331, 71, 321, 76], Color("a84c22"))
	shape([357, 77, 404, 58, 383, 83, 388, 102, 364, 112], Color("644330"))
	stroke(330, 32, 337, 31, CREAM)
	shape([
		128, 101, 270, 101, 270, 115, 249, 118, 242, 131, 261, 145,
		169, 145, 186, 130, 180, 118, 151, 115
	], INK)
	stroke(129, 101, 270, 101, GOLD, 2)
	if reveal < 0.5:
		box(201, 77, 5, 24, INK)
		box(195, 83, 17, 5, INK)
		box(202, 78, 3, 23, CREAM)
		box(196, 84, 15, 3, CREAM)
	shape([246, 62, 287, 57, 299, 72, 278, 85, 260, 81], NIGHT)
	stroke(247, 62, 287, 57, GOLD, 2)
	if reveal > 0:
		var metal := CREAM.lerp(GOLD, reveal)
		stroke(247, 63, 241, 63 + 37 * minf(1, reveal * 3), Color(metal, 1 - reveal), 3)
		glow(241, 97, 47, 35, Color(metal, reveal))
		box(228, 91, 25, 10, Color(INK, reveal))
		box(231, 94, 19, 6, Color(metal, reveal))
	dust(30, 102, 4, GOLD)
