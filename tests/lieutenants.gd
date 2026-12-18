extends Node

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _ready() -> void:
	exercise.call_deferred()

func win_hunt(manager: RunManager, contract: BountyData) -> EnemyDefinition:
	(manager.current as TownHub).contract_selected.emit(contract)
	var combat := manager.current as CombatScreen
	var fought := combat.duel.enemies[0].definition
	combat.combat_finished.emit(true, 30, combat.duel.pouch)
	combat.combat_finished.emit(true, 30, combat.duel.pouch)
	await get_tree().process_frame
	# Every win, the boss's included, ends on a reward screen.
	if manager.current is RewardScreen:
		(manager.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)
		await get_tree().process_frame
	return fought

func selection_and_order(chapter: ChapterData) -> void:
	var variant := chapter.veteran_variant
	check(chapter.lieutenant_pool[0].id == &"sheriff" and chapter.lieutenant_pool[1].id == &"saboteur", "Chapter 4 elites are assigned by ID")
	# The Veteran enhances only the configured action and never mutates the base resource.
	for contract in chapter.lieutenant_pool:
		var base_hp := contract.enemy.max_hp
		var base_amounts := range(contract.enemy.actions.size()).map(func(slot: int): return contract.enemy.amount_at(slot))
		var veteran := variant.build_enemy(contract)
		check(veteran.title.begins_with("Veteran ") and veteran.get_id() == contract.enemy.get_id(), "%s Veteran keeps its enemy id" % contract.id)
		check(veteran.actions.size() == contract.enemy.actions.size(), "%s Veteran keeps its action pattern" % contract.id)
		for slot in base_amounts.size():
			check(veteran.amount_at(slot) == base_amounts[slot] + contract.veteran_amount_bonus[slot], "%s Veteran action %d amount" % [contract.id, slot])
		check(contract.enemy.max_hp == base_hp and range(contract.enemy.actions.size()).map(func(slot: int): return contract.enemy.amount_at(slot)) == base_amounts, "%s base enemy unchanged" % contract.id)
	var undertaker := preload("uid://en6brihssus8") as BountyData  # res://run/contracts/undertaker.tres
	var heal_slot := undertaker.enemy.actions.find_custom(func(slot: EnemyActionSlot): return slot.options[0].action_type == EnemyDefinition.Action.HEAL)
	check(variant.build_enemy(undertaker).amount_at(heal_slot) > undertaker.enemy.amount_at(heal_slot), "Undertaker Veteran heals harder")

func board(manager: RunManager) -> BountyBoard:
	var town := manager.current as TownHub
	town.select_service(TownHub.Service.BOARD)
	return town.services.get_child(0) as BountyBoard

func exercise() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	get_tree().root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	check(manager.current is HuntersHideout and manager.data == null, "Fresh launch opens the Hideout")
	var fight_counts := [4, 6, 6, 7, 9, 5]
	for i in fight_counts.size():
		var configured := manager.campaign.chapters[i]
		check(configured.roster_problem().is_empty(), "%s: %s" % [configured.id, configured.roster_problem()])
		check(configured.gang_leader.enemy.tier == EnemyDefinition.Tier.BOSS, "Boss tier")
		for normal in configured.contract_pool:
			check(normal.enemy.tier == EnemyDefinition.Tier.NORMAL, "Normal tier")
		for elite in configured.lieutenant_pool:
			check(elite.enemy.tier == EnemyDefinition.Tier.ELITE, "Elite tier")
		check(manager.campaign.chapters[i].total_hunt_stages + 1 == fight_counts[i], "Chapter fight count")
	var fifth := manager.campaign.chapters[4]
	check(fifth.lieutenant_pool.back().id == &"bounty_killer" and fifth.regular_limit == 5, "Folder-only elite has its own unlock")
	var second_chapter := manager.campaign.chapters[1]
	check(second_chapter.gang_leader == preload("res://data/bosses/sister_mercy/sister_mercy_contract.tres"), "Chapter 2 boss uses its assigned contract")
	check(preload("res://run/contracts/hangman.tres") in second_chapter.lieutenant_pool, "Folder enemy uses its assigned contract")
	var invalid := ChapterData.new()
	invalid.assigned_contracts.assign([fifth.gang_leader, second_chapter.gang_leader])
	check(invalid.roster_problem().contains("Multiple bosses") and invalid.roster_problem().contains("1 to 3 Elites"), "Invalid roster diagnosed")
	var chapter := manager.campaign.chapters[3]
	selection_and_order(chapter)
	manager.campaign.data.profile.unlocked_chapter_ids.append(chapter.id)
	manager.start_chapter(chapter)
	var run := manager.data
	await get_tree().process_frame
	await get_tree().process_frame
	var minimum: Vector2 = board(manager).get_combined_minimum_size()
	check(minimum.x <= 470 and minimum.y <= 264, "Chapter board fits viewport %s" % minimum)
	var first := run.lieutenants[0]
	var second := run.lieutenants[1]
	board(manager).preview(chapter.gang_leader)
	check(not run.can_hunt(first) and not run.can_hunt(second) and board(manager).lock_reason(chapter.gang_leader) in board(manager).card.status_label.text, "Start locked")
	for i in 4:
		await win_hunt(manager, manager.offered[0])
		check(run.regular_bounty_wins == i + 1, "Cumulative regular wins")
		check(run.can_hunt(first) == (i >= 1), "First threshold")
		check(run.can_hunt(second) == (i == 3), "Second threshold")
	check(manager.offered.is_empty(), "All leads collected")
	board(manager).preview(second)
	var veteran_card := board(manager).card
	check(veteran_card.name_label.text == run.encounter_enemy(second).title and veteran_card.reward_money_label.text == str(run.contract_reward(second)), "Veteran preview matches encounter")
	check(board(manager).elite_progress(first).ends_with("2/2"), "Star progress caps at the unlock threshold")
	manager.select_contract(second, manager.current)
	var fight := manager.current as CombatScreen
	fight.combat_finished.emit(true, 20, fight.duel.pouch)
	await get_tree().process_frame
	var xp := manager.campaign.data.profile.hunter_xp
	var count := run.pouch.size()
	# Simulate a pre-tier save where the defeated second elite was Snakebite.
	var options := (manager.current as RewardScreen)._options.map(func(b: BulletDefinition): return str(b.id))
	var saved := manager.run_snapshot({"options": options, "objective": "", "objective_status": 0,
		"recovered": 0, "money": 0, "item": ""}, &"")
	manager.campaign.data.campaign.chapter_checkpoint.clear()
	manager.campaign.data.campaign.checkpoint = saved
	saved.erase("assigned_elites")
	saved.lieutenants = ["undertaker", "snakebite"]
	saved.defeated_lieutenant_ids = ["snakebite"]
	saved.pending.contract = "snakebite"
	manager.campaign.data.emit_changed()
	game.free()
	game = fixture.game()
	get_tree().root.add_child(game)
	manager = game.get_node("RunManager")
	check(manager.current is HuntersHideout and manager.data == null, "Reload opens the Hideout")
	check(manager.current.get_node("%StartHunt").text == "Continue Campaign", "Hideout offers the saved chapter")
	(manager.current.get_node("%StartHunt") as Button).pressed.emit()
	run = manager.data
	check(manager.current is RewardScreen and manager.campaign.data.profile.hunter_xp == xp, "Reward resumes without paying XP twice")
	(manager.current as RewardScreen).choice_requested.emit(0)
	check(run.pouch.size() == count + 1, "Restored reward can be claimed")
	check(not run.can_hunt(second) and not run.can_hunt(chapter.gang_leader), "Reverse order, boss stays locked")
	# Explicitly build a legacy town save. Current campaigns only save at chapter start.
	manager.campaign.data.campaign.checkpoint = manager.run_snapshot({}, &"")
	manager.campaign.data.emit_changed()
	game.free()
	game = fixture.game()
	get_tree().root.add_child(game)
	manager = game.get_node("RunManager")
	check(manager.current is HuntersHideout and manager.data == null, "Reload opens the Hideout")
	check(manager.current.get_node("%StartHunt").text == "Continue Campaign", "Hideout offers the saved chapter")
	(manager.current.get_node("%StartHunt") as Button).pressed.emit()
	run = manager.data
	check(run.regular_bounty_wins == 4 and not run.can_hunt(second) and run.can_hunt(first), "Checkpoint restores board")
	manager.select_contract(second, manager.current)
	check(manager.current is TownHub, "Defeated lieutenant rejected")
	await win_hunt(manager, first)
	check(run.regular_bounty_wins == 4 and run.can_hunt(chapter.gang_leader), "Boss available")
	for service in [TownHub.Service.DOCTOR, TownHub.Service.GUNSMITH]:
		manager.current.select_service(service)
		check(manager.current.services.get_child_count() == 1, "Town services open")
	for index in range(3, 6):
		chapter = manager.campaign.chapters[index]
		if index > 3:
			await get_tree().process_frame
			await get_tree().process_frame
			minimum = board(manager).get_combined_minimum_size()
			check(minimum.x <= 470 and minimum.y <= 264, "Chapter %d fits viewport %s" % [index + 1, minimum])
			check(run.chapter == chapter and run.regular_bounty_wins == 0 and run.defeated_lieutenant_ids.is_empty(), "New chapter")
			for i in chapter.regular_limit:
				await win_hunt(manager, manager.offered[0])
			for lieutenant in run.lieutenants:
				await win_hunt(manager, lieutenant)
		run.owned_trinkets.assign([&"flask"])
		run.equipped_trinkets.assign([&"flask"])
		manager.select_contract(chapter.gang_leader, manager.current)
		var combat := manager.current as CombatScreen
		var max_hp := run.max_hp
		combat.combat_finished.emit(true, 20, combat.duel.pouch)
		await get_tree().process_frame
		check(run.hp == mini(23, max_hp) + (run.max_hp - max_hp), "Flask heals 3 after chapter %d boss" % [index + 1])
		if index < 5:
			check(run.max_hp == max_hp + RewardRules.BOSS_MAX_HP, "Chapter %d boss raises max HP by %d" % [index + 1, RewardRules.BOSS_MAX_HP])
			check(manager.current is RewardScreen, "Chapter %d boss opens its reward" % [index + 1])
			if manager.current is RewardScreen:
				(manager.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)
				await get_tree().process_frame
	check(run.status == RunData.Status.VICTORY and manager.current is RunResult, "Final victory")
	manager.start_chapter(manager.campaign.chapters[3])
	manager.select_contract(manager.offered[0], manager.current)
	var loss := manager.current as CombatScreen
	loss.combat_finished.emit(false, 0, loss.duel.pouch)
	await get_tree().process_frame
	check(manager.data.regular_bounty_wins == 0 and manager.data.status == RunData.Status.DEFEAT, "Loss gives no progress")
	game.free()
	fixture.clean()
	print("Lieutenant failures: %d" % failures)
	get_tree().quit(1 if failures else 0)
