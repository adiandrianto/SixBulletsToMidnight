extends Node
func _ready():
	var screen = load("res://ui/combat_screen.tscn").instantiate()
	add_child(screen)
	var group = load("res://ui/enemy_view.tscn").instantiate()
	screen.enemy_roster.add_child(group)
	var failed = false
	for w in [480,640]:
		screen.size.x = w
		for multi in [false,true]:
			screen.enemy_status.visible = not multi
			screen.enemy_roster.visible = multi
			var panel = group if multi else screen.enemy_status
			var label = group.get_node("%Title") if multi else screen.get_node("%EnemyName")
			var bar = group.get_node("%Bar") if multi else screen.get_node("%EnemyBar")
			var base = Vector2.ZERO
			for title in ["Jack","Jack Callahan, The Cardsharp","Jack"]:
				label.text = title
				for i in 6:
					await get_tree().process_frame
				var sizes = Vector2(panel.size.x,bar.size.x)
				print("CHECK ",screen.size.x," group=",multi," ",label.text," label=",label.size.x," panel/bar=",sizes)
				if base == Vector2.ZERO:
					base = sizes
				elif title == "Jack":
					failed = failed or sizes != base
				else:
					failed = failed or sizes.x <= base.x or sizes.x-base.x != sizes.y-base.y or label.size.x < label.get_minimum_size().x
	get_tree().quit(int(failed))
