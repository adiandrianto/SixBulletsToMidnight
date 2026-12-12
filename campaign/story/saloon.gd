extends StoryTableau


func _draw() -> void:
	box(0, 0, 480, 145, Color("402a26"))
	for x in range(0, 480, 21):
		box(x, 0, 2, 100, NIGHT)
	for y in [35, 76]:
		for i in 25:
			var x := i * 19
			var h := 10 + i * 17 % 12
			box(x, y - h, 9, h, NIGHT)
			box(x + 3, y - h - 7, 3, 8, NIGHT)
			box(x + 1, y - 9, 7, 5, Color("634633"))
		box(0, y, 480, 5, INK)
	var swing := sin(time * PI / 2) * 9
	var lamp := 233 + swing
	glow(lamp, 63, 174, 127, Color("ffb651"))
	shape([lamp - 19, 30, lamp + 19, 30, 334 + swing * 3, 105, 133 + swing * 3, 105], Color("ffdf8d3a"))
	stroke(233, 0, lamp, 19, INK, 2)
	shape([lamp - 25, 28, lamp - 9, 14, lamp + 9, 14, lamp + 25, 28], INK)
	box(lamp - 18, 28, 36, 4, CREAM)
	glow(lamp, 32, 42, 30, Color("ffea9ae0"))
	gambler(99, 54, 1.45, GOLD)
	shape([
		480, 117, 425, 64, 374, 45, 377, 24, 365, 10, 339, 8,
		322, 19, 324, 31, 316, 43, 322, 44, 324, 58, 341, 59,
		334, 70, 299, 79, 284, 106, 456, 120
	], INK)
	shape([343, 61, 367, 49, 355, 96, 334, 71], Color("c69965"))
	shape([334, 64, 344, 68, 353, 63, 353, 74, 344, 71, 334, 75], INK)
	shape([322, 20, 340, 13, 365, 12, 336, 8], Color("79503a"))
	stroke(323, 31, 317, 43, GOLD)
	stroke(324, 33, 331, 32, CREAM)
	box(0, 103, 480, 42, INK)
	glow(239 + swing * 3, 112, 172, 23, Color("b96c36"))
	stroke(138, 103, 334, 103, GOLD)
	for i in 3:
		box(171 + i * 5, 98 - i * 2, 22, 6, Color("674230"))
	for i in 22:
		var x := 185 + sin(time * PI / 2 + i * 0.3) * 5
		draw_circle(Vector2(x, 94 - i * 3), 2 + i * 0.18, Color(1, 0.94, 0.8, 0.07))
	if reveal > 0:
		draw_set_transform(Vector2(318 - 79 * reveal, 93 + 17 * reveal), -0.21 * reveal)
		box(-12, -17, 24, 34, Color(CREAM, reveal))
		var stain := Color(RED, reveal)
		draw_circle(Vector2(-7, -12), 2.3, stain, false, 1)
		stroke(-7, -12, -4, -9, stain)
		draw_circle(Vector2(-3, -3), 4, stain)
		draw_circle(Vector2(3, -3), 4, stain)
		shape([-7, -2, 7, -2, 0, 7], stain)
		draw_circle(Vector2(8, 12), 3, Color(Color("8e231b"), reveal))
		draw_set_transform(Vector2.ZERO)
