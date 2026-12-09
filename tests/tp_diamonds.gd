extends Node

const COMBAT_SCREEN := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn


func _ready() -> void:
	var screen := COMBAT_SCREEN.instantiate() as CombatScreen
	add_child(screen)
	screen.duel.revolver = screen.duel.revolver.duplicate()
	screen.duel.revolver.max_tp = 5
	screen.duel.tp = 3
	screen.refresh_tp_bars()
	assert(screen.tp_bars.get_child_count() == 5)
	for index in 5:
		var unit := screen.tp_bars.get_child(index) as TPDiamond
		assert(unit.scene_file_path == "res://prefabs/tp_diamond.tscn")
		assert(unit.filled == (index < 3))
		assert(unit.fill_layer.color == (unit.filled_color if unit.filled else unit.empty_color))
		assert(unit.highlight.visible == unit.filled)
		assert(unit.animation_player.has_animation(&"change"))
	assert(screen.tp_bars.tooltip_text == "3/5 TP")

	screen.duel.revolver.max_tp = 4
	screen.duel.tp = 0
	screen.refresh_tp_bars()
	assert(screen.tp_bars.get_child_count() == 4)
	for unit in screen.tp_bars.get_children():
		assert(not unit.get("filled"))

	screen.duel.tp = 4
	screen.refresh_tp_bars()
	for unit in screen.tp_bars.get_children():
		assert(unit.get("filled"))

	screen.duel.revolver.max_tp = 6
	screen.refresh_tp_bars()
	assert(screen.tp_bars.get_child_count() == 6)
	assert(screen.tp_bars.get_child(5).scene_file_path == "res://prefabs/tp_diamond.tscn")
	print("TP diamond slots passed")
	get_tree().quit()
