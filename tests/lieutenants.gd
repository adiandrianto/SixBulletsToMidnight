extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	exercise.call_deferred()

func win_hunt(manager: RunManager, contract: BountyData) -> EnemyDefinition:
	(manager.current as TownHub).contract_selected.emit(contract)
	var combat := manager.current as CombatScreen
	var fought := combat.duel.enemies[0].definition
	combat.combat_finished.emit(true, 30, combat.duel.pouch)
	combat.combat_finished.emit(true, 30, combat.duel.pouch)
	await process_frame
	(manager.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)
	return fought

# The pre-change draw: two distinct eligible lieutenants, unordered.
func legacy_pair(chapter: ChapterData, run_seed: int) -> Array[BountyData]:
	var picker := RandomNumberGenerator.new()
	picker.seed = run_seed
	var pool: Array[BountyData] = []
	var enemies: Array[EnemyDefinition] = []
	for contract in chapter.lieutenant_pool:
		if contract and contract != chapter.gang_leader and contract.enemy != chapter.gang_leader.enemy and contract.enemy not in enemies:
			pool.append(contract)
			enemies.append(contract.enemy)
	var chosen: Array[BountyData] = []
	while chosen.size() < 2 and not pool.is_empty():
		chosen.append(pool.pop_at(picker.randi_range(0, pool.size() - 1)))
	return chosen

func selection_and_order(chapter: ChapterData) -> void:
	var variant := chapter.veteran_variant
	check(variant != null and variant.max_hp_bonus_percent == 25 and variant.reward == Vector2i(8, 50) and variant.xp == 75, "Veteran variant configured: +25 percent HP, 8 Favors, $50, 75 XP")
	var ratings := {}
	for contract in chapter.lieutenant_pool:
		ratings[contract.id] = contract.threat_rating
		check(contract.veteran_amount_bonus.size() == contract.enemy.amounts.size(), "%s veteran bonus covers every action" % contract.id)
	check(ratings == {&"undertaker": 1, &"quickdraw": 2, &"snakebite": 2, &"sheriff": 3}, "Threat ratings: %s" % ratings)
	var tie_orders := {}
	var tiers := variant.difficulty_tiers
	for sample in 512:
		var chosen := RunManager.choose_lieutenants(chapter, sample)
		var legacy := legacy_pair(chapter, sample)
		check(chosen.size() == 2 and chosen[0] != chosen[1] and chosen.has(legacy[0]) and chosen.has(legacy[1]), "Seed %d keeps its drawn pair" % sample)
		check(RunManager.choose_lieutenants(chapter, sample) == chosen, "Seed %d orders deterministically" % sample)
		check(chosen[0].threat_rating <= chosen[1].threat_rating, "Seed %d: lower threat takes hunt 3" % sample)
		if chosen[0].threat_rating == chosen[1].threat_rating:
			tie_orders[chosen[0].id] = true
		# Milestone order: hunt 6 (Veteran) is never easier than hunt 3.
		var run := RunData.new()
		run.chapter = chapter
		run.lieutenants = chosen
		var first := run.encounter_enemy(chosen[0])
		var second := run.encounter_enemy(chosen[1])
		check(first == chosen[0].enemy and not run.is_veteran(chosen[0]), "Seed %d: first lieutenant keeps base stats" % sample)
		check(second.max_hp == roundi(chosen[1].enemy.max_hp * 1.25) and second.max_hp > chosen[1].enemy.max_hp, "Seed %d: Veteran HP %d is +25%% of %d" % [sample, second.max_hp, chosen[1].enemy.max_hp])
		check(tiers.find(run.encounter_difficulty(chosen[1])) > tiers.find(run.encounter_difficulty(chosen[0])), "Seed %d: label %s above %s" % [sample, run.encounter_difficulty(chosen[1]), run.encounter_difficulty(chosen[0])])
	check(tie_orders.size() == 2, "Equal ratings resolve both ways across seeds: %s" % str(tie_orders.keys()))
	# The Veteran enhances only the configured action and never mutates the base resource.
	for contract in chapter.lieutenant_pool:
		var base_hp := contract.enemy.max_hp
		var base_amounts := contract.enemy.amounts.duplicate()
		var veteran := variant.build_enemy(contract)
		check(veteran.title.begins_with("Veteran ") and veteran.get_id() == contract.enemy.get_id(), "%s Veteran keeps its enemy id" % contract.id)
		check(veteran.actions == contract.enemy.actions and veteran.hits == contract.enemy.hits, "%s Veteran keeps its action pattern" % contract.id)
		for slot in base_amounts.size():
			check(veteran.amounts[slot] == base_amounts[slot] + contract.veteran_amount_bonus[slot], "%s Veteran action %d amount" % [contract.id, slot])
		check(contract.enemy.max_hp == base_hp and contract.enemy.amounts == base_amounts, "%s base enemy unchanged" % contract.id)
	var undertaker := preload("uid://en6brihssus8") as BountyData  # res://run/contracts/undertaker.tres
	var heal_slot := undertaker.enemy.actions.find(EnemyDefinition.Action.HEAL)
	check(variant.build_enemy(undertaker).amounts[heal_slot] > undertaker.enemy.amounts[heal_slot], "Undertaker Veteran heals harder")

func board(manager: RunManager) -> BountyBoard:
	var town := manager.current as TownHub
	town.navigation.current_tab = TownHub.Service.BOARD
	return town.services.get_child(0) as BountyBoard

func exercise() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var run := manager.data
	var chapter := run.chapter
	selection_and_order(chapter)
	# Seeded selection of two distinct chapter lieutenants.
	check(run.lieutenants.size() == 2 and run.lieutenants[0] != run.lieutenants[1], "Two distinct lieutenants")
	for lieutenant in run.lieutenants:
		check(lieutenant in chapter.lieutenant_pool and lieutenant != chapter.gang_leader, "Lieutenants are chapter-eligible")
	check(RunManager.choose_lieutenants(chapter, run.run_seed) == run.lieutenants, "Selection follows the run seed")
	var pairs := {}
	for sample in 64:
		pairs[str(RunManager.choose_lieutenants(chapter, sample))] = true
	check(pairs.size() > 1, "Different seeds choose different lieutenants")
	check(manager.offered.size() == 3, "Hunt 1 offers regular bounties")
	for offer in manager.offered:
		check(offer not in chapter.lieutenant_pool and offer != chapter.gang_leader, "Regular hunt excludes lieutenants and the leader")
	# Gang Leader available immediately; early showdown needs confirmation.
	var b := board(manager)
	check(not b.leader_button.disabled and b.leader_button.text.contains(chapter.gang_leader.display_name), "Gang Leader available at hunt 1")
	for lieutenant in run.lieutenants:
		check(b.leader_button.text.contains(lieutenant.display_name), "Board lists the showdown roster")
	check(b.get_node("%Leader").text.contains("0 of 6"), "Board shows preparation progress")
	b.leader_button.pressed.emit()
	check(b.confirm.visible and manager.current is TownHub, "Early showdown asks for confirmation")
	b.confirm.canceled.emit()
	check(manager.current is TownHub, "Cancel keeps preparing")
	# Hunts 1-2 regular, hunt 3 lieutenant A, hunts 4-5 regular, hunt 6 lieutenant B.
	var ids_before := run.lieutenants.duplicate()
	for stage in range(1, 7):
		check(run.hunt_stage == stage, "Hunt %d reached" % stage)
		var expected: BountyData = null
		if stage == 3:
			expected = run.lieutenants[0]
		elif stage == 6:
			expected = run.lieutenants[1]
		if expected:
			check(manager.offered == [expected], "Hunt %d is dedicated to its lieutenant" % stage)
		else:
			check(manager.offered.size() == 3, "Hunt %d offers regular bounties" % stage)
			for offer in manager.offered:
				check(offer not in chapter.lieutenant_pool, "Hunt %d has no lieutenant" % stage)
		# Town navigation never reassigns lieutenants or rebuilds the Veteran.
		var veteran_before := run.encounter_enemy(run.lieutenants[1])
		var town := manager.current as TownHub
		for tab in [1, 2, 3, 0]:
			town.navigation.current_tab = tab
		check(run.lieutenants == ids_before and run.encounter_enemy(run.lieutenants[1]) == veteran_before, "Hunt %d navigation keeps the assignment" % stage)
		if expected:
			var card := board(manager).get_node("%Cards").get_child(0) as BountyCard
			var shown := run.encounter_enemy(expected)
			check(card.name_label.text == shown.title and card.health_point_label.text == "HP %d" % shown.max_hp and card.difficulty_label.text.strip_edges() == run.encounter_difficulty(expected), "Hunt %d card shows the real encounter" % stage)
			check(card.reward_label.text == ("8F · $50" if stage == 6 else "6F · $30"), "Hunt %d card reward %s" % [stage, card.reward_label.text])
		var favors_before := run.favors
		var money_before := run.expedition_cash
		var xp_before := manager.campaign.data.hunter_xp
		var fought := await win_hunt(manager, manager.offered[0])
		if stage == 3:
			check(fought == expected.enemy, "Hunt 3 fights the standard lieutenant")
			check(run.favors - favors_before == 6 and run.expedition_cash - money_before == 30 and manager.campaign.data.hunter_xp - xp_before == 50, "Hunt 3 pays 6 Favors, $30, 50 XP")
		elif stage == 6:
			check(fought != expected.enemy and fought.max_hp == roundi(expected.enemy.max_hp * 1.25) and fought.title == "Veteran " + expected.enemy.title, "Hunt 6 fights the Veteran")
			check(run.favors - favors_before == 8 and run.expedition_cash - money_before == 50 and manager.campaign.data.hunter_xp - xp_before == 75, "Hunt 6 pays 8 Favors, $50, 75 XP")
		if stage == 3:
			check(run.surviving_lieutenants() == [run.lieutenants[1]] and run.showdown_roster().size() == 2, "Lieutenant A leaves the showdown")
	check(run.lieutenants == ids_before and run.surviving_lieutenants().is_empty(), "Both lieutenants removed after hunts 3 and 6")
	check(run.xp_breakdown.get("Lieutenant", 0) == 50 and run.xp_breakdown.get("Veteran lieutenant", 0) == 75, "XP itemized per lieutenant: %s" % run.xp_breakdown)
	# Runs are not written to disk; the assignment is rebuilt from the seed.
	check(RunManager.choose_lieutenants(chapter, run.run_seed) == run.lieutenants, "Assignment reproducible from the run seed")
	check(SaveManager.new(fixture.path).load_campaign().money == manager.campaign.data.money, "Campaign saves during the run leave lieutenants intact")
	# Preparation complete: no further contracts, town purchases still possible.
	check(run.preparation_complete and manager.offered.is_empty(), "No preparation contracts after six hunts")
	var regular: BountyData = chapter.contract_pool[0]
	(manager.current as TownHub).contract_selected.emit(regular)
	check(manager.current is TownHub, "Preparation contracts rejected after six hunts")
	(manager.current as TownHub).navigation.current_tab = TownHub.Service.DOCTOR
	check(manager.current is TownHub, "Town services stay open")
	b = board(manager)
	check(b.get_node("%Available").text.contains("Preparation is over"), "Board announces completion")
	b.leader_button.pressed.emit()
	var combat := manager.current as CombatScreen
	check(combat != null and combat.duel.enemies.size() == 1, "Showdown without survivors is the Gang Leader alone, no confirmation")
	check(combat.duel.boss_modifiers == chapter.midnight_clock.hours, "At midnight the Gang Leader carries all six hours")
	check(combat.duel.enemy_hp == chapter.gang_leader.enemy.max_hp, "Gang Leader keeps base stats")
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame
	check(manager.current is RunResult and run.status == RunData.Status.DEFEAT, "Showdown defeat ends the run")
	# Early showdown with both lieutenants; boss-first elimination does not win.
	manager.start_run()
	run = manager.data
	b = board(manager)
	b.leader_button.pressed.emit()
	b.confirm.confirmed.emit()
	combat = manager.current as CombatScreen
	var d := combat.duel
	check(d.enemies.size() == 3 and d.enemies[0].definition == chapter.gang_leader.enemy and d.enemies[1].definition == run.lieutenants[0].enemy and d.enemies[2].definition == run.lieutenants[1].enemy, "Early showdown: Gang Leader and both lieutenants")
	check(d.boss_modifiers.is_empty() and d.enemies[0].hp == chapter.gang_leader.enemy.max_hp and d.enemies[0].block == 0, "No passive modifiers or stat changes")
	check(d.enemies[2].definition == run.lieutenants[1].enemy and d.enemies[2].hp == run.lieutenants[1].enemy.max_hp, "Early showdown fields the later lieutenant at base stats")
	combat.spin_seconds = 0
	d.prepare_turn()
	d.enemies[0].hp = 1
	d.debug_next_chamber = 0
	var debug := DuelDebugPanel.new()
	for i in 3:
		debug.set_slot(d.ammo, i, DuelCatalog.BULLETS[0] if i == 0 else null)
	d.spin()
	check(not d.enemies[0].alive and d.state != Duel.State.VICTORY and manager.current == combat, "Defeating the leader first does not end the showdown")
	var xp := manager.campaign.data.hunter_xp
	for foe in d.enemies:
		foe.hp = 0
	combat.combat_finished.emit(true, 20, d.pouch)
	combat.combat_finished.emit(true, 20, d.pouch)
	await process_frame
	check(manager.current is RunResult and run.status == RunData.Status.VICTORY, "Showdown victory ends the run")
	check(run.xp_breakdown.get("Gang leader", 0) == 150 and run.xp_breakdown.get("Showdown lieutenant", 0) == 100, "Showdown XP once per member: %s" % run.xp_breakdown)
	check(manager.campaign.data.hunter_xp == xp + 250, "XP granted once")
	# Showdown after hunt 3: the surviving (later) lieutenant joins at base stats
	# and pays the standard showdown reward, not the Veteran reward.
	manager.start_run()
	run = manager.data
	for stage in range(1, 4):
		await win_hunt(manager, manager.offered[0])
	check(run.surviving_lieutenants() == [run.lieutenants[1]], "Later lieutenant survives hunt 3")
	b = board(manager)
	b.leader_button.pressed.emit()
	b.confirm.confirmed.emit()
	combat = manager.current as CombatScreen
	d = combat.duel
	var survivor := run.lieutenants[1]
	check(d.enemies.size() == 2 and d.enemies[1].definition == survivor.enemy and d.enemies[1].hp == survivor.enemy.max_hp, "Survivor joins the showdown at base stats")
	# Savings gain the showdown deposit plus the cash returned at settlement.
	var money := manager.campaign.data.money + run.expedition_cash
	var favors := run.favors
	xp = manager.campaign.data.hunter_xp
	for foe in d.enemies:
		foe.hp = 0
	combat.combat_finished.emit(true, 20, d.pouch)
	await process_frame
	check(manager.campaign.data.money == money + 300 + 150 and run.favors == 0 and manager.campaign.data.hunter_xp == xp + 150 + 50, "Survivor pays standard showdown rewards")
	game.free()
	fixture.clean()
	await process_frame
	print("Lieutenant failures: ", failures)
	quit(int(failures > 0))
