extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func prepare(screen: CombatScreen) -> void:
	var enemy := DuelCatalog.ENEMIES[0].duplicate() as EnemyDefinition
	enemy.opening_action = 0
	screen.launch(enemy, 20, 123)
	screen.debug.set_slot(screen.duel.ammo, 1, DuelCatalog.BULLETS[0])
	screen.duel.debug_next_chamber = 1
	for i in [2, 3]:
		screen.debug.set_slot(screen.duel.ammo, i, null)

func run() -> void:
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	root.add_child(screen)
	await create_timer(0.05, true, false, true).timeout
	# Shorten only the waits so this test can exercise complete turns quickly.
	screen.enemy_reload_delay = 0.15
	screen.spin_seconds = 0.02
	prepare(screen)
	var d := screen.duel
	var observed := {"enemy": 0, "reload": 0}
	d.state_changed.connect(func(state: Duel.State) -> void:
		if state == Duel.State.ENEMY_TURN:
			observed.enemy = Time.get_ticks_msec())
	d.automatic_reload.connect(func(_indices: Array[int]) -> void:
		observed.reload = Time.get_ticks_msec())
	check(not screen.turn_label.visible, "Turn banner is hidden during preparation")
	d.spin()
	while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
		await process_frame
	# The shared response window overlaps attack feedback instead of adding to it.
	await create_timer(screen.hit_feedback_duration(0) + 0.04, true, false, true).timeout
	check(d.state == Duel.State.TURN_END and d.hp == 15 and observed.enemy > 0, "Enemy responds immediately after shot feedback without an added pause")
	check(not screen.turn_label.visible and screen.fire.disabled, "Turn banner stays hidden during enemy actions")
	check(observed.reload == 0 and d.ammo.chambers[1].bullet == null and screen.fire.disabled, "Reload cannot overlap enemy hit feedback")
	await create_timer(0.1, true, false, true).timeout
	check(observed.reload == 0 and d.turn == 1, "Pause happens after enemy feedback and before reload or the next player turn")
	await create_timer(screen.enemy_attack_seconds + screen.enemy_reload_delay, true, false, true).timeout
	check(d.turn == 2 and d.state == Duel.State.PLAYER_PREPARATION, "Player preparation resumes after delayed reload")
	check(observed.reload - observed.enemy >= 350, "Reload follows enemy feedback plus the configured pause")
	# All three spent chambers animate back into place before input unlocks.
	for frame in 60:
		if not screen.fire.disabled:
			break
		await process_frame
	check(not screen.turn_label.visible and not screen.fire.disabled, "Controls return after reload with the banner hidden")

	prepare(screen)
	d.spin()
	while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
		await process_frame
	screen.restart()
	await create_timer(0.8, true, false, true).timeout
	check(d.turn == 1 and d.hp == 20 and d.state == Duel.State.PLAYER_PREPARATION, "Restart cancels pending retaliation and reload")

	prepare(screen)
	for index in 3:
		screen.debug.set_slot(d.ammo, index, DuelCatalog.BULLETS[0])
	d.debug_next_chamber = 0
	d.spin()
	while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
		await process_frame
	check(d.state == Duel.State.COMBO_RESOLUTION and d.best_match.shot.combo != null, "Animated triple applies combo rewards immediately with the final shot")
	var red_numbers := 0
	for number in screen.damage_numbers:
		if number.get_theme_color("font_color") == screen.damage_templates[2].get_theme_color("font_color"):
			red_numbers += 1
	check(red_numbers >= 1, "Triple bonus feedback appears only at resolution")
	check(screen.enemy_art.texture == screen.ENEMY_HURT_TEXTURE and Engine.time_scale == 0.0, "Triple hurt pose is visible during hitstop")
	await create_timer(0.08, true, false, true).timeout
	check(Engine.time_scale == 0.0 and screen.enemy_art.position != screen.enemy_rest_position, "Triple hit animation runs during hitstop")
	screen.restart()

	# Measure the actual last-shot-to-enemy gap for every bullet and an empty chamber.
	var timing := {"shot": 0, "enemy": 0}
	d.shot_resolved.connect(func(_shot: ShotRecord, _combo: ComboDefinition) -> void:
		timing.shot = Time.get_ticks_msec())
	d.state_changed.connect(func(state: Duel.State) -> void:
		if state == Duel.State.ENEMY_TURN:
			timing.enemy = Time.get_ticks_msec())
	for index in DuelCatalog.BULLETS.size() + 1:
		prepare(screen)
		var bullet: BulletDefinition = DuelCatalog.BULLETS[index] if index < DuelCatalog.BULLETS.size() else null
		# The Wild completes Miracle Cure. Other final shots have no combo.
		screen.debug.set_slot(d.ammo, 1, preload("res://data/bullets/recovery.tres") if bullet and bullet.category == BulletDefinition.Category.WILD else null)
		screen.debug.set_slot(d.ammo, 2, preload("res://data/bullets/guard.tres") if bullet and bullet.category == BulletDefinition.Category.RECOVERY else preload("res://data/bullets/recovery.tres"))
		screen.debug.set_slot(d.ammo, 3, bullet)
		timing.shot = 0
		timing.enemy = 0
		d.spin()
		while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
			await process_frame
		await create_timer(0.12, true, false, true).timeout
		var title := bullet.title if bullet else "Misfire"
		check(timing.enemy == 0 and d.state == Duel.State.COMBO_RESOLUTION, "%s waits before enemy action" % title)
		var pause := screen.hit_feedback_duration(0)
		if bullet and bullet.category == BulletDefinition.Category.WILD:
			pause = screen.hit_feedback_duration(2) + screen.combo_follow_up_seconds
		if bullet and bullet.category in [BulletDefinition.Category.BURN, BulletDefinition.Category.POISON]:
			pause = maxf(pause, screen.status_shot_hold_seconds)
		await create_timer(pause - 0.04, true, false, true).timeout
		var gap: int = timing.enemy - timing.shot
		check(timing.enemy > 0 and absf(gap / 1000.0 - pause) < 0.08, "%s uses the attack response window (got %d ms)" % [title, gap])

	# Only three Guards trigger Iron Fortress.
	var guard: BulletDefinition
	for bullet in DuelCatalog.BULLETS:
		if bullet.category == BulletDefinition.Category.GUARD:
			guard = bullet
			break
	for count in [2, 3]:
		prepare(screen)
		for index in 3:
			screen.debug.set_slot(d.ammo, index, guard if index >= 3 - count else null)
		d.debug_next_chamber = 0
		timing.enemy = 0
		d.spin()
		while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
			await process_frame
		# A combo on the final shot adds the post-combo pause before the enemy acts.
		var expected: float = screen.hit_feedback_duration(2) + screen.combo_follow_up_seconds if count == 3 else screen.hit_feedback_duration(0)
		await create_timer(expected - 0.1, true, false, true).timeout
		check(timing.enemy == 0, "Guard combo %d waits for its full response window" % count)
		await create_timer(0.16, true, false, true).timeout
		var gap: int = timing.enemy - timing.shot
		check(timing.enemy > 0 and absf(gap / 1000.0 - expected) < 0.06, "Guard combo %d matches attack-combo pacing (got %d ms)" % [count, gap])

	prepare(screen)
	screen.debug.set_slot(d.ammo, 1, guard)
	d.spin()
	while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
		await process_frame
	screen.restart()
	await create_timer(0.35, true, false, true).timeout
	check(d.turn == 1 and d.hp == 20 and d.state == Duel.State.PLAYER_PREPARATION, "Restart cancels the response window without damage feedback")

	prepare(screen)
	d.enemy_hp = 1
	d.spin()
	while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
		await process_frame
	check(d.state == Duel.State.VICTORY and not screen.turn_label.visible, "Lethal shots show victory without a turn banner or retaliation")
	await create_timer(0.6, true, false, true).timeout
	check(d.hp == 20 and d.turn == 1, "Victory never retaliates or starts another turn")
	screen.free()
	await create_timer(0.1, true, false, true).timeout
	print("Turn pacing failures: ", failures)
	quit(1 if failures else 0)
