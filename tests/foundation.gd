extends SceneTree

func _initialize() -> void:
	var duel := Duel.new()
	for i in 12:
		duel.pouch.append(preload("uid://cp2yt4niei8so") if i % 2 else preload("uid://dgpjgsuru7s6h"))  # res://data/bullets/attack.tres, res://data/bullets/guard.tres
	duel.start(preload("uid://dyj3bjf1q5m24"), 40, 17)  # res://data/enemies/chapter 1/drifter.tres
	var valid := duel.tp == 3 and duel.ammo.loaded_count() == 6 and duel.ammo.draw_pile.size() == 3
	valid = valid and duel.spin() and not duel.spin()
	duel.resolve_spin()
	valid = valid and duel.turn == 2 and duel.tp == 4 and duel.ammo.loaded_count() == 6
	duel.free()
	print("Foundation check ", valid)
	quit(0 if valid else 1)
