extends SceneTree

const DEADEYE := preload("uid://bel46jn383dk8")  # res://data/bullets/attack++.tres

const CHAPTER := preload("uid://cxx0jvg3xf7ix")  # res://campaign/chapters/chapter_01.tres
const C := EnemyIntentData.Category
const PATTERNS := {
	&"quickdraw": [[C.MULTI_ATTACK, 4, 2], [C.ATTACK, 9, 1], [C.BLOCK, 5, 1]],
	&"snakebite": [[C.POISON, 3, 1], [C.ATTACK, 6, 1], [C.ATTACK, 8, 1]],
	&"undertaker": [[C.ATTACK, 7, 1], [C.HEAL, 6, 1], [C.BLOCK, 8, 1]],
	&"duelist": [[C.COUNTER, 4, 1], [C.ATTACK, 10, 1], [C.ATTACK, 6, 1]],
	&"berserker": [[C.ATTACK, 8, 1], [C.BLOCK, 6, 1], [C.ATTACK, 12, 1]],
}
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1

func _initialize() -> void:
	exercise.call_deferred()

func exercise() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var seen := {}
	for seed_value in 256:
		manager.data.hunt_stage = 1 + seed_value % 6
		manager.rng.seed = seed_value
		# Each run seed picks its own two lieutenants; all must be reachable across seeds.
		manager.data.lieutenants = RunManager.choose_lieutenants(manager.data.chapter, seed_value)
		manager.generate_offers()
		var dedicated := manager.data.hunt_stage in manager.data.chapter.lieutenant_hunt_stages
		check(manager.offered.size() == (1 if dedicated else 3), "Three chapter offers, or one dedicated lieutenant")
		for offer in manager.offered:
			seen[offer.id] = true
	for id: StringName in PATTERNS:
		check(seen.has(id), "Reachable contract: " + id)
	game.free()
	fixture.clean()
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0
	screen.spin_seconds = 0
	root.add_child(screen)
	var d := screen.duel
	d.shot_selected.disconnect(screen.animate_spin)
	d.max_hp = 100
	var tested := 0
	for contract in CHAPTER.contract_pool + CHAPTER.lieutenant_pool:
		if not PATTERNS.has(contract.id):
			continue
		tested += 1
		screen.launch(contract.enemy, 100, 42)
		for i in 4:
			var displayed := screen.intent.items[&"primary"].data
			var expected: Array = PATTERNS[contract.id][i % 3]
			check(displayed.category == expected[0] and displayed.amount == expected[1] and displayed.hits == expected[2], "%s turn %d intent category/value/hits" % [contract.id, i + 1])
			if contract.id == &"berserker" and i == 2:
				d.enemy_hp = 25
				check(d.intent_amount == 12, "No bonus at half health")
				d.hurt(false, 1)
				screen.refresh()
				check(screen.intent.items[&"primary"].data.amount == 16, "Active attack modifier displayed")
			if contract.id == &"undertaker" and i == 1:
				d.enemy_hp -= 2
			for slot in 3:
				d.ammo.eject(slot)
			if contract.id == &"duelist" and i == 0:
				screen.debug.set_slot(d.ammo, 1, DuelCatalog.BULLETS[0])
			d.debug_next_chamber = 0
			var hp_before := d.hp
			d.spin()
			d.begin_shot_sequence()
			for shot in 3:
				d.fire_next_shot()
			d.finish_shot_sequence(true)
			if contract.id == &"duelist" and i == 0:
				check(d.hp == hp_before - 4 and d.enemy_hp == 45, "Duelist shields and retaliates once")
			else:
				check(d.hp == hp_before, "Offense waits for full volley")
			d.resolve_enemy_turn(true)
			if contract.id == &"quickdraw" and i == 0:
				check(d.hp == hp_before - 8, "Quickdraw double attack")
			if contract.id == &"snakebite" and i == 0:
				check(d.player_status.poison == 3, "Snakebite applies poison after volley")
			if contract.id == &"undertaker" and i == 1:
				check(d.enemy_hp == 40, "Healing respects maximum")
			if contract.id == &"berserker" and i == 2:
				check(d.hp == hp_before - 16, "Modified damage matches intent")
				d.enemy_hp = 50
			d.complete_turn()
		d.enemy_hp = 1
		screen.debug.set_slot(d.ammo, 0, DEADEYE)
		d.debug_next_chamber = 0
		d.spin()
		d.resolve_spin()
		check(d.state == Duel.State.VICTORY, "Combat completion for " + contract.display_name)
	check(tested == 5, "All five enemies in chapter pool")
	screen.free()
	print("Enemy roster failures: ", failures)
	quit(int(failures > 0))
