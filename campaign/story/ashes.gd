extends StoryTableau


func _draw() -> void:
	var flicker := sin(time * PI * 5) + sin(time * PI * 3)
	glow(417, 83, 41 + flicker * 3, 39, Color(CREAM, 0.39 + flicker * 0.07))
	glow(71, 84, 56, 29, Color(CREAM, reveal * 0.27))
	stroke(48, 84, 83, 102, Color(CREAM, reveal * 0.6))
	stroke(70, 84, 120, 104, Color(CREAM, reveal * 0.6))
	dust(52, 240, -2, Color("b1a79a"))
