extends Node

const COMBAT_SCREEN := preload("uid://7vp1qae610lr")

func _ready() -> void:
	# The standalone diamond still supports both fill states.
	var diamond := preload("res://prefabs/tp_diamond.tscn").instantiate() as TPDiamond
	add_child(diamond)
	for filled in [false, true]:
		diamond.filled = filled
		assert(diamond.fill_layer.color == (diamond.filled_color if filled else diamond.empty_color))
		assert(diamond.animation_player.has_animation(&"change"))
	diamond.free()

	var screen := COMBAT_SCREEN.instantiate() as CombatScreen
	screen.turn_banner_seconds = 0.0
	add_child(screen)
	screen.launch(preload("res://data/enemies/chapter 1/rustler.tres"), 25, 21)
	screen.duel.trinkets.equipped.clear()
	screen.refresh_trinket_slots()
	assert(not screen.get_node("%TrinketContainer").is_visible_in_tree())
	screen.duel.trinkets.equipped.append(&"flask")
	screen.refresh_trinket_slots()
	assert(screen.trinket_slots.size() == screen.duel.max_trinket)
	for i in screen.trinket_slots.size():
		assert(screen.trinket_slots[i].is_visible_in_tree())
		assert((screen.trinket_slots[i].artwork.texture != null) == (i == 0))
	screen.duel.revolver = screen.duel.revolver.duplicate()
	for points in [Vector2i(3, 5), Vector2i(0, 4), Vector2i(4, 4), Vector2i(4, 6)]:
		screen.duel.revolver.max_tp = points.y
		screen.duel.tp = points.x
		screen.refresh_tp_bars()
		assert(screen.tp_bars.text == "%d/%d TP" % [points.x, points.y])
		assert(screen.tp_bars.is_visible_in_tree())

	screen.duel.tricks.assign([
		preload("res://data/tricks/switcheroo.tres"),
		preload("res://data/tricks/quick_load.tres"),
		preload("res://data/tricks/speed_loader.tres"),
		preload("res://data/tricks/chamber_reroll.tres"),
		preload("res://data/tricks/steady_hand.tres"),
	])
	screen.refresh()
	for i in 4:
		await get_tree().process_frame
	assert(screen.tricks.size() == 5)
	for trick in screen.tricks:
		assert(trick.global_position.y == screen.tricks[0].global_position.y)
		assert(screen.trick_slots.get_global_rect().encloses(trick.get_global_rect()))
	var slots := screen.trinket_container.get_global_rect()
	assert(slots.end.y < screen.fire.global_position.y)
	assert(slots.position.x > screen.get_viewport_rect().size.x / 2)
	assert(screen.intent.items[&"primary"].action.is_visible_in_tree())
	var slide := screen.hand_animation.get_animation(&"ui/attack_ui")
	screen.set_attack_presentation(true)
	screen.hand_animation.seek(slide.length, true)
	assert(not screen.trinket_container.get_global_rect().intersects(screen.get_viewport_rect()))
	screen.set_attack_presentation(false, true)
	assert(screen.trinket_container.get_global_rect().is_equal_approx(slots))
	screen.queue_free()
	await get_tree().process_frame
	print("TP and combat HUD layout passed")
	get_tree().quit()
