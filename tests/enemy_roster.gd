extends SceneTree

const DEADEYE := preload("uid://bel46jn383dk8")  # res://data/bullets/attack++.tres

const ENEMIES_TO_CHECK := [&"quickdraw", &"snakebite", &"undertaker", &"duelist", &"berserker"]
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
	var all_contracts: Array[BountyData] = []
	for chapter in manager.campaign.chapters:
		for contract in chapter.contract_pool + chapter.lieutenant_pool:
			if contract not in all_contracts:
				all_contracts.append(contract)
	for id: StringName in ENEMIES_TO_CHECK:
		check(all_contracts.any(func(contract: BountyData): return contract.id == id), "Reachable contract: " + id)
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
	for contract in all_contracts:
		if contract.id not in ENEMIES_TO_CHECK:
			continue
		tested += 1
		for i in contract.enemy.actions.size():
			var definition := contract.enemy.duplicate() as EnemyDefinition
			var move := contract.enemy.move_at(i)
			definition.actions = [EnemyActionSlot.new([move])]
			screen.launch(definition, 100, 42)
			var displayed := screen.intent.items[&"primary"].data
			var expected := [EnemyIntentData.category_for(move.action_type, move.hits), move.amount, move.hits]
			check(displayed.category == expected[0] and displayed.amount == expected[1] and displayed.hits == expected[2], "%s turn %d intent category/value/hits" % [contract.id, i + 1])
			if contract.id == &"berserker" and i == 2:
				d.enemy_hp = contract.enemy.max_hp / 2
				check(d.intent_amount == move.amount, "No bonus at half health")
				d.hurt(false, 1)
				screen.refresh()
				check(screen.intent.items[&"primary"].data.amount == move.amount + contract.enemy.low_health_attack_bonus, "Active attack modifier displayed")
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
			elif not (contract.id == &"quickdraw" and i == 0):  # Its Burn may already have ticked.
				check(d.hp == hp_before, "Offense waits for full volley")
			d.resolve_enemy_turn(true)
			if contract.id == &"quickdraw" and i == 0:
				# Burn 3 lands, then ticks once if the next turn has already begun: 3 damage, 1 stack left.
				check((d.hp == hp_before and d.player_status.burn == 3) or (d.hp == hp_before - 3 and d.player_status.burn == 1), "Quickdraw opens with Burn 3")
			if contract.id == &"snakebite" and i == 0:
				check(d.player_status.poison == 3, "Snakebite applies poison after volley")
			if contract.id == &"undertaker" and i == 1:
				check(d.enemy_hp == 40, "Healing respects maximum")
			if contract.id == &"berserker" and i == 2:
				check(d.hp == hp_before - (move.amount + contract.enemy.low_health_attack_bonus), "Modified damage matches intent")
				d.enemy_hp = contract.enemy.max_hp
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
