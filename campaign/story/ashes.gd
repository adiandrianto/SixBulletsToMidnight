extends StoryTableau


func _draw() -> void:
	box(0, 0, 480, 145, Color("625252"))
	glow(199, 86, 249, 98, Color("eb8856"))
	shape([0, 63, 66, 21, 97, 42, 180, 18, 260, 58, 328, 40, 480, 52, 480, 145, 0, 145], Color("4d3535"))
	for x: int in [0, 93, 315, 391]:
		var y := 21 + x % 35
		box(x, y, 6, 116, NIGHT)
		box(x + 66, y + 12, 6, 110, NIGHT)
		stroke(x - 4, y + 7, x + 31, y - 14, NIGHT, 6)
		stroke(x + 45, y - 5, x + 79, y + 16, NIGHT, 5)
		box(x, y + 30, 71, 5, NIGHT)
		for i in 6:
			box(x + i * 12, 94 - i * 13 % 31, 10, 64, NIGHT)
	shape([0, 99, 99, 86, 176, 103, 281, 89, 370, 111, 480, 91, 480, 145, 0, 145], INK)
	# The light picks out the timbers at the mouth of the mine.
	glow(132, 84, 79, 56, Color(GOLD, reveal * 0.78))
	shape([101, 102, 108, 65, 151, 65, 160, 102], INK)
	stroke(101, 103, 108, 64, NIGHT, 6)
	stroke(158, 103, 151, 64, NIGHT, 6)
	box(99, 60, 62, 7, NIGHT)
	stroke(117, 93, 83, 114, Color(GOLD, reveal))
	stroke(143, 93, 132, 114, Color(GOLD, reveal))
	gambler(412, 43, 1.2, Color("af7754"), true)
	var flicker := sin(time * PI * 5) * 3 + sin(time * PI * 3) * 4
	glow(217, 89, 109 + flicker, 96, GOLD)
	box(173, 108, 164, 6, INK)
	box(180, 115, 148, 30, NIGHT)
	# Eli, huddled on the porch.
	shape([220, 145, 229, 113, 227, 96, 251, 91, 247, 72, 269, 63, 287, 96, 284, 108, 248, 108, 241, 145], INK)
	draw_circle(Vector2(253, 56), 15, INK)
	shape([237, 53, 234, 47, 247, 40, 264, 43, 272, 55, 264, 70, 256, 62, 244, 56, 237, 63], NIGHT)
	stroke(251, 77, 230, 91, INK, 7)
	draw_arc(Vector2(216, 87), 8, PI, TAU, 12, INK, 1.5)
	box(208, 86, 16, 20, INK)
	box(211, 89, 10, 14, CREAM)
	box(206, 105, 20, 3, INK)
	glow(216, 96, 23, 25, Color("fff595bb"))
	dust(69, 240, -2, CREAM)
