extends StoryTableau


func _draw() -> void:
	box(0, 0, 480, 270, Color("464451"))
	moon(318, 57, 30)
	shape([0, 69, 86, 56, 179, 87, 236, 69, 331, 90, 422, 63, 480, 72, 480, 270, 0, 270], NIGHT)
	box(0, 96, 480, 174, Color("38343a"))
	glow(310, 118, 162, 88, Color("c8ba9b91"))
	for i in 70:
		var x := 313 + sin(i * 76.1) * (18 + i)
		var y := 96 + i * 1.35
		var width := 9 + 7 * sin(time * PI + i)
		box(x - width, y, width * 2, 1, Color("ffebb17a"))
	# The Gambler reflected in the creek.
	draw_set_transform(Vector2(147, 116), PI + sin(time * PI / 3) * 0.02)
	shape([-68, -13, -32, -11, -24, -34, 24, -30, 32, -8, 61, -4, 50, 1, -54, -3], INK)
	shape([-20, -3, -21, 18, -50, 24, -58, 34, 66, 34, 23, 12, 18, -4], INK)
	draw_set_transform(Vector2.ZERO)
	for i in 17:
		box(76 + sin(i * 91) * 34, 99 + 4 * i, 109 + sin(i * 5) * 24, 1 + sin(time * PI + i), Color("51474a"))
	shape([0, 97, 33, 107, 104, 165, 215, 186, 375, 162, 480, 103, 480, 270, 0, 270], INK)
	for i in 48:
		var x := i * 2.1
		stroke(x, 118 + x * 0.54, x + sin(i * 5) * 15, 80 + x * 0.54 + i % 17, INK, 2)
		stroke(480 - x, 114 + x * 0.59, 485 - x + sin(i * 3) * 19, 69 + x * 0.72 + i % 25, INK, 2)
	if reveal > 0:
		glow(248, 143, 59, 32, Color(GOLD, 0.68 * reveal))
		var star := PackedVector2Array()
		for i in 10:
			var direction := Vector2.from_angle(i * PI / 5 - 1.32)
			star.append(Vector2(248, 144) + direction * Vector2(23, 16) * (1.0 if i % 2 == 0 else 0.46))
		draw_colored_polygon(star, Color(GOLD, reveal))
		draw_circle(Vector2(248, 144), 5, Color(Color("985c2c"), reveal), false, 1)
		for i in 3:
			var phase := fposmod(time / 4 + i / 3.0, 1)
			draw_set_transform(Vector2(248, 145), 0, Vector2(1, 0.34))
			draw_arc(Vector2.ZERO, 20 + phase * 49, 0, TAU, 44, Color(CREAM, (1 - phase) * reveal * 0.6), 1)
		draw_set_transform(Vector2.ZERO)
