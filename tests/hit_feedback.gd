extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var screen := preload("uid://ooj15esij3i").create(root, false)  # res://tests/combat_fixture.gd
	# Allow initial rendering to settle before measuring short real-time clips.
	for frame in 10:
		await process_frame
	var d := screen.duel
	# A randomized opening guard would absorb the test hit.
	d.enemy_block = 0
	check(not screen.enemy_hit_material.shader.get_shader_uniform_list().is_empty(), "Enemy flash shader compiles")
	var rest := screen.enemy_art.position
	d.hurt(false, 1)
	check(screen.enemy_art.texture == screen.ENEMY_HURT_TEXTURE, "Enemy damage shows hurt pose")
	var number: Label = screen.damage_numbers.back()
	check(number.text == "1" and number.get_theme_font("font") == screen.damage_templates[0].get_theme_font("font"), "Damage number uses actual damage and PressStart2P")
	check(number.get_theme_font_size("font_size") == 8 and number.get_theme_color("font_color") == Color.WHITE, "Normal damage is small and white")
	check(screen.enemy_hit_material.get_shader_parameter("flash_amount") == 1.0, "Enemy flashes white immediately on impact")
	check(Engine.time_scale < 0.1, "Enemy damage starts hitstop")
	await create_timer(0.07, true, false, true).timeout
	check(Engine.time_scale == 1.0, "Hitstop ends in real time")
	check(screen.enemy_art.position != rest, "Enemy shakes during impact")
	await create_timer(0.25, true, false, true).timeout
	check(screen.enemy_art.position == rest, "Enemy returns exactly to rest")
	check(screen.enemy_art.texture == screen.ENEMY_HURT_TEXTURE, "Hurt pose holds after shake ends")
	await screen.wait_for_hit_feedback()
	check(screen.enemy_art.texture == screen.enemy_idle_texture, "Hurt pose returns to idle")
	check(screen.enemy_hit_material.get_shader_parameter("flash_amount") == 0.0, "Enemy flash returns to normal")
	# A new impact must appear in the same call, even during another hit animation.
	d.hurt(false, 2)
	await create_timer(0.03, true, false, true).timeout
	var previous_number_count := screen.damage_numbers.size()
	d.hurt(false, 3)
	check(screen.damage_numbers.size() == previous_number_count + 1 and screen.damage_numbers.back().text == "3", "Overlapping enemy damage displays immediately without queuing")
	check(screen.pending_hit_feedback.is_empty(), "Enemy impacts never wait in the player feedback queue")
	check(screen.enemy_art.texture == screen.ENEMY_HURT_TEXTURE and screen.enemy_hit_material.get_shader_parameter("flash_amount") == 1.0, "Each new impact immediately refreshes the hurt pose and flash")
	await screen.wait_for_hit_feedback()
	d.state = Duel.State.ENEMY_TURN
	d.block = 5
	d.hurt(true, 5)
	check(screen.enemy_art.texture == screen.ENEMY_SHOOT_TEXTURE, "Blocked enemy attack still shows shooting pose")
	check(screen.modulate == screen.screen_rest_modulate, "Blocked attack does not apply damage tint")
	await create_timer(0.3, true, false, true).timeout
	check(screen.enemy_art.texture == screen.ENEMY_SHOOT_TEXTURE, "Attack remains visible after impact")
	await screen.wait_for_hit_feedback()
	check(screen.enemy_art.texture == screen.enemy_idle_texture, "Shooting pose returns to idle")

	var durations: Array[int] = []
	for pattern_size in [2, 3]:
		var combo := ComboDefinition.new()
		combo.pattern.resize(pattern_size)
		d.best_match.combo = combo
		d.state = Duel.State.COMBO_RESOLUTION
		d.hurt(false, 1)
		number = screen.damage_numbers.back()
		check(number.get_theme_font_size("font_size") == (11 if pattern_size == 2 else 15), "Combo damage size increases by tier")
		check(number.get_theme_color("font_color") == (Color("ffdc55") if pattern_size == 2 else Color("ff514d")), "Pair damage is yellow and triple damage is red")
		durations.append(screen.hit_stop_until - Time.get_ticks_usec())
		# Retaliation is synchronous in the rules; presentation must show both hits.
		d.hurt(true, 1)
		check(screen.pending_hit_feedback.size() == 1, "Retaliation waits for combo feedback")
		await create_timer(0.07, true, false, true).timeout
		check(screen.position != screen.screen_rest_position, "Enemy combo also shakes the screen")
		check(Engine.time_scale == 0.0, "Combo hitstop fully freezes game time")
		var stop_seconds := 0.4 if pattern_size == 2 else 1.0
		await create_timer(stop_seconds - 0.14, true, false, true).timeout
		check(Engine.time_scale == 0.0 and screen.pending_hit_feedback.size() == 1, "Combo freeze lasts for its requested duration before retaliation")
		await create_timer(0.12, true, false, true).timeout
		check(Engine.time_scale == 1.0, "Combo restores game time after its requested duration")
		check(not screen.blood.splats.is_empty() and screen.modulate == screen.screen_rest_modulate, "Player damage splatters blood instead of tinting the screen")
		check(screen.position != screen.screen_rest_position, "Player damage shakes the screen")
		await create_timer(0.3, true, false, true).timeout
		check(screen.modulate == screen.screen_rest_modulate and screen.position == screen.screen_rest_position, "Player feedback returns to rest")
	check(absi(durations[0] - 400000) < 20000 and absi(durations[1] - 1000000) < 20000, "Pairs freeze for 0.4 seconds and triples for 1.0 second")

	# Exercise the real event order: hurt fires before record_candidate.
	# Drive shots manually without starting the delayed cylinder animation.
	d.shot_selected.disconnect(screen.volley.animate_spin)
	screen.restart()
	d.enemy_block = 0
	for index in 3:
		screen.debug.set_slot(d.ammo, index, DuelCatalog.BULLETS[0])
	d.debug_next_chamber = 0
	d.spin()
	d.begin_shot_sequence()
	for index in 3:
		d.fire_next_shot()
		number = screen.damage_numbers.back()
		# Double Tap resolves on the second shot, Critical Shot on the third.
		var tier := index
		check(number.get_theme_color("font_color") == screen.damage_templates[tier].get_theme_color("font_color"), "Attack sequence uses the matching feedback color")
		check(number.get_theme_font_size("font_size") == screen.damage_templates[tier].get_theme_font_size("font_size"), "Immediate combo bonus uses its matching feedback size")
		check(screen.pending_shot_damage.is_empty(), "Shot damage is presented exactly once after combo matching")
		await create_timer(maxf(0.35, CombatMotion.length(screen.HIT_STOP_CLIPS[index]) + 0.05), true, false, true).timeout
	screen.restart()
	# Guard, Recovery, Attack ends with ordinary shot feedback.
	d.enemy_block = 0
	var rounds := [preload("res://data/bullets/guard.tres"), preload("res://data/bullets/recovery.tres"), preload("res://data/bullets/attack.tres")]
	for index in 3:
		screen.debug.set_slot(d.ammo, index, rounds[index])
	d.debug_next_chamber = 0
	d.spin()
	d.begin_shot_sequence()
	for index in 3:
		d.fire_next_shot()
		if index == 2:
			check(d.best_match.combo == null, "Guard, Recovery, Attack has no combo")
			number = screen.damage_numbers.back()
			check(number.get_theme_color("font_color") == screen.damage_templates[0].get_theme_color("font_color"), "Ordinary shot uses base damage feedback")
		await create_timer(1.05 if index == 2 else 0.35, true, false, true).timeout
	screen.restart()

	screen.start_hit_stop(0.13)
	await create_timer(0.03, true, false, true).timeout
	screen.start_hit_stop(0.02)
	await create_timer(0.04, true, false, true).timeout
	check(Engine.time_scale < 0.1, "Short overlapping hit cannot cancel longer hitstop")
	await create_timer(0.1, true, false, true).timeout
	check(Engine.time_scale == 1.0, "Overlapping hitstop restores time")
	d.hurt(false, 1)
	screen.restart()
	check(screen.damage_numbers.is_empty(), "Restart removes floating damage numbers")
	check(Engine.time_scale == 1.0 and screen.pending_hit_feedback.is_empty() and screen.enemy_art.position == rest, "Restart clears feedback and restores time")
	screen.spin_seconds = 0
	d.hurt(false, 1)
	check(not screen.hit_feedback_tween and Engine.time_scale == 1.0, "Instant simulation skips feedback")
	screen.spin_seconds = 0.8
	d.hurt(false, 1)
	screen.free()
	check(Engine.time_scale == 1.0, "Leaving combat restores time")
	await process_frame
	print("Hit feedback failures: ", failures)
	quit(1 if failures else 0)
