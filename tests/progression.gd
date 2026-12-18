extends SceneTree

const DEADEYE := preload("uid://bel46jn383dk8")  # res://data/bullets/attack++.tres

var failures := 0
func check(ok: bool, why: String) -> void:
	if not ok:
		printerr(why)
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0
	root.add_child(screen)
	var d := screen.duel
	check(d.pouch.size() == BountyRun.MIN_POUCH and d.ammo.hand.count(null) == 0, "opening deal")
	screen.show_debug()
	check(is_instance_valid(screen.dialog) and screen.dialog.body.get_child_count() > 10, "debug controls")
	screen.close_dialog()
	for i in 4:
		check(d.enemy == DuelCatalog.ENEMIES[i], "opponent order")
		screen.spin_seconds = 0
		d.enemy_hp = 1
		var finishing_hp := d.max_hp - 6
		d.hp = finishing_hp
		screen.debug.set_slot(d.ammo, 0, DEADEYE)
		d.ammo.eject(1)
		d.ammo.eject(2)
		d.debug_next_chamber = 0
		screen.fire.pressed.emit()
		check(d.state == Duel.State.VICTORY and d.hp == finishing_hp, "victory before enemy action")
		var rewards := screen.run.rewards
		check(rewards.size() == 3 and rewards[0] != rewards[1] and rewards[1] != rewards[2] and rewards[0] != rewards[2], "unique rewards")
		var count := d.pouch.size()
		screen.claim_reward(0 if i == 0 else -1)
		check(not screen.run.choose(0), "single reward")
		check(d.pouch.size() == count + (1 if i == 0 else 0), "pouch size")
		if i == 2:
			check(screen.run.remove_one(0) and not screen.run.remove_one(0), "single removal")
		screen.advance()
		if i < 3:
			check(d.state == Duel.State.PLAYER_PREPARATION and d.hp == mini(d.max_hp, finishing_hp + d.victory_recovery) and d.tp == d.starting_tp, "carry and reset")
	check(screen.dialog != null and screen.run.bounty > 0, "completed run")
	screen.initialize_run()
	check(d.pouch.size() == BountyRun.MIN_POUCH and d.enemy == DuelCatalog.ENEMIES[0], "new run")
	screen.queue_free()
	await process_frame
	print("Progression and launch scene failures: ", failures)
	quit(int(failures > 0))
