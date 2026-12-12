extends StoryTableau


func _draw() -> void:
	box(0, 0, 480, 270, Color("403d48"))
	moon(331, 80, 51)
	for i in 7:
		var x := fposmod(i * 87 + time * 50, 600) - 110
		var y := 62 + i * 8
		shape([x, y, x + 38, y - 3, x + 57, y - 3, x + 68, y - 7, x + 97, y - 2, x + 132, y], Color("514951aa"))
	shape([
		0, 114, 65, 97, 88, 105, 135, 90, 262, 118, 364, 109,
		420, 87, 480, 97, 480, 270, 0, 270
	], Color("36313a"))
	glow(217, 130, 221, 79, Color("c1b59499"))
	# Stepped mission facade and open belfry.
	box(141, 79, 45, 96, NIGHT)
	shape([132, 58, 148, 50, 163, 32, 181, 52, 192, 58], INK)
	box(141, 58, 10, 28, INK)
	box(176, 58, 10, 28, INK)
	box(161, 24, 3, 19, INK)
	box(155, 29, 15, 3, INK)
	draw_set_transform(Vector2(163, 57), sin(time * PI) * 0.36)
	shape([-3, 0, -7, 5, -8, 13, -11, 16, 11, 16, 8, 13, 7, 5, 3, 0], INK)
	draw_circle(Vector2(0, 17), 2, GOLD)
	draw_set_transform(Vector2.ZERO)
	shape([
		100, 176, 100, 125, 136, 114, 190, 106, 190, 94, 210, 94,
		223, 77, 236, 94, 254, 94, 254, 102, 331, 119, 331, 176
	], INK)
	for x in [122, 156, 222, 281, 305]:
		var tint := Color("b5e471") if x == 222 else Color("665344")
		draw_circle(Vector2(x, 122), 6, tint)
		box(x - 6, 122, 12, 19, tint)
	glow(222, 130, 45, 47, Color("adff6577"))
	var shadow := Color(INK, reveal)
	draw_circle(Vector2(222, 127), 3, shadow)
	box(218, 130, 8, 11, shadow)
	shape([0, 143, 86, 151, 162, 155, 243, 163, 357, 143, 480, 133, 480, 270, 0, 270], INK)
	for x in [46, 78, 365, 404, 427]:
		box(x, 119 + x % 13, 4, 39, INK)
		box(x - 7, 126 + x % 13, 18, 3, INK)
