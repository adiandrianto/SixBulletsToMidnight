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
	screen.turn_banner_seconds = 0.15
	screen.spin_seconds = 0.02
	screen.enemy_reload_delay = 0.0
	var enemy := DuelCatalog.ENEMIES[0].duplicate() as EnemyDefinition
	enemy.opening_action = 0
	screen.configure_encounter(enemy, 40, 40, DuelCatalog.starting_pouch(), 123)
	root.add_child(screen)
	var d := screen.duel
	check(screen.turn_label.visible and screen.turn_label.get_child(0).text == "PLAYER TURN", "Opening player banner appears")
	check(d.state == Duel.State.TURN_START and screen.fire.disabled and not d.spin(), "Player cannot act before the opening banner ends")
	for frame in 120:
		if d.state == Duel.State.PLAYER_PREPARATION and not screen.fire.disabled:
			break
		await process_frame
	check(not screen.turn_label.visible and d.state == Duel.State.PLAYER_PREPARATION and not screen.fire.disabled, "Player turn starts after banner disappears")
	d.debug_next_chamber = 1
	for i in [2, 3]:
		screen.debug.set_slot(d.ammo, i, null)
	screen.debug.set_slot(d.ammo, 1, DuelCatalog.BULLETS[0])
	d.spin()
	while d.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
		await process_frame
	for frame in 120:
		if screen.turn_label.visible:
			break
		await process_frame
	check(screen.turn_label.visible and screen.turn_label.get_child(0).text == "ENEMY TURN", "Enemy banner appears before retaliation")
	check(d.hp == d.max_hp and d.state == Duel.State.COMBO_RESOLUTION, "Enemy action waits for its banner")
	for frame in 120:
		if d.state == Duel.State.TURN_END:
			break
		await process_frame
	check(not screen.turn_label.visible and d.hp < d.max_hp, "Enemy acts after its banner disappears")
	for frame in 120:
		if d.state == Duel.State.TURN_START:
			break
		await process_frame
	check(screen.turn_label.visible and screen.turn_label.get_child(0).text == "PLAYER TURN" and d.state == Duel.State.TURN_START, "Next player turn also waits for a banner")
	screen.restart()
	await create_timer(0.3, true, false, true).timeout
	check(d.turn == 1 and d.hp == d.max_hp and not screen.turn_label.visible and d.state == Duel.State.PLAYER_PREPARATION, "Restart cancels the old banner and starts a fresh turn")
	screen.free()
	print("Turn banner failures: ", failures)
	quit(1 if failures else 0)
