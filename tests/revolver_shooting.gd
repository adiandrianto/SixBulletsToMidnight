extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.1
	root.add_child(screen)
	var d := screen.duel
	d.enemy_hp = 1000
	d.debug_next_chamber = 0
	for index in 3:
		screen.debug.set_slot(d.ammo, index, DuelCatalog.BULLETS[0])
	var start_angle := screen.wheel.rotation
	d.spin()
	check(screen.revolver_style.texture == screen.revolver_idle_texture and screen.wheel.visible, "Normal revolver stays visible during chamber selection")
	for frame in 120:
		if screen.hand_animation.current_animation == &"cylinder_spin":
			break
		await process_frame
	check(screen.hand_animation.current_animation == &"cylinder_spin", "Spin starts the left-hand animation")
	await create_timer(0.04, true, false, true).timeout
	check(screen.wheel.rotation < start_angle and screen.spin_sfx.playing, "Cylinder and sound start with cylinder_spin")
	await screen.hand_animation.animation_finished
	await create_timer(0.25, true, false, true).timeout
	check(d.state == Duel.State.SPINNING and d.combos.recent.is_empty() and screen.revolver_panel.position.is_equal_approx(screen.revolver_rest_position), "Shooting waits during the 0.5 second pause")
	for frame in 120:
		if screen.revolver_panel.position.y > screen.revolver_rest_position.y:
			break
		await process_frame
	check(screen.revolver_panel.position.y > screen.revolver_rest_position.y and d.state == Duel.State.SPINNING and d.combos.recent.is_empty(), "Revolver drops before any shot is fired")
	check(screen.revolver_style.texture == screen.revolver_idle_texture, "Normal texture remains during the drop")
	for frame in 120:
		if screen.revolver_style.texture == screen.REVOLVER_SHOOT_TEXTURE:
			break
		await process_frame
	check(screen.revolver_style.texture == screen.REVOLVER_SHOOT_TEXTURE and screen.revolver_panel.position.y > screen.revolver_rest_position.y and d.combos.recent.is_empty(), "Shooting revolver rises before firing begins")
	check(not screen.spinning_hand.visible, "Left hand is hidden during the shooting view")
	for index in 3:
		await d.shot_resolved
		check(screen.revolver_panel.position.is_equal_approx(screen.revolver_rest_position), "Shots wait until the revolver reaches its resting position")
		check(screen.revolver_style.texture == screen.REVOLVER_FLASH_TEXTURE and not screen.wheel.visible, "Each shot flashes and hides the cylinder")
		await create_timer(0.05, true, false, true).timeout
		check(screen.revolver_style.texture == screen.REVOLVER_FLASH_TEXTURE, "Flash remains for the first half of its duration")
		await create_timer(0.09, true, false, true).timeout
		var expected := screen.revolver_idle_texture if index == 2 else screen.REVOLVER_SHOOT_TEXTURE
		check(screen.revolver_style.texture == expected, "Flash returns to shooting between shots and normal after the last shot")
	check(screen.wheel.visible, "Cylinder returns after the volley")
	check(screen.spinning_hand.visible and screen.spinning_hand.offset_transform_position == Vector2.ZERO, "Left hand returns to its resting pose after the volley")
	screen.restart()
	d.debug_next_chamber = 0
	screen.debug.set_slot(d.ammo, 0, DuelCatalog.BULLETS[0])
	d.spin()
	await d.shot_resolved
	screen.restart()
	await create_timer(0.2, true, false, true).timeout
	check(screen.revolver_style.texture == screen.revolver_idle_texture and not screen.revolver_firing, "Restart cancels a pending flash")
	d.spin()
	await screen.hand_animation.animation_finished
	await create_timer(0.8, true, false, true).timeout
	screen.restart()
	await create_timer(0.3, true, false, true).timeout
	check(screen.revolver_panel.position.is_equal_approx(screen.revolver_rest_position) and d.state == Duel.State.PLAYER_PREPARATION and d.combos.recent.is_empty(), "Restart during the drop restores the revolver and cancels pending shots")
	d.spin()
	await create_timer(0.1, true, false, true).timeout
	screen.restart()
	await create_timer(0.3, true, false, true).timeout
	check(is_zero_approx(screen.wheel.rotation) and not screen.spin_sfx.playing and not screen.hand_animation.is_playing() and screen.spinning_hand.offset_transform_position == Vector2.ZERO, "Restart during the hand animation cancels the delayed spin and resets the hand")
	screen.free()
	await create_timer(0.2, true, false, true).timeout
	print("Revolver shooting failures: ", failures)
	quit(1 if failures else 0)
