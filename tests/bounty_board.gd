extends SceneTree

const DEADEYE := preload("uid://bel46jn383dk8")  # res://data/bullets/attack++.tres

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _initialize() -> void:
	exercise_run.call_deferred()

func exercise_run() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var data := manager.data
	manager.rng.seed = 91
	manager.generate_offers()
	var seeded := manager.offered.duplicate()
	manager.rng.seed = 91
	manager.generate_offers()
	check(manager.offered == seeded, "seeded offers")
	# Savings plus expedition cash: regular pay goes to cash, the showdown to savings.
	var money := manager.campaign.data.money + manager.data.expedition_cash
	var favors := 0
	var expected_pouch := data.pouch.duplicate()
	for stage in range(1, 8):
		var town := manager.current as TownHub
		var board := town.services.get_child(0) as BountyBoard
		var offers := manager.offered.duplicate()
		var state := manager.rng.state
		for tab in [1, 2, 3, 0]:
			town.navigation.current_tab = tab
		check(manager.offered == offers and manager.rng.state == state, "navigation preserves offers")
		board = town.services.get_child(0) as BountyBoard
		if stage == 1:
			board.display(data, offers, data.chapter.gang_leader)
			check(board.get_node("%LeaderSlot").get_child_count() == 1, "refresh replaces leader")
			check(board.get_node("%Cards").get_child_count() == offers.size(), "refresh replaces offers")
			var prefab := preload("uid://ctec7cyga7aum").instantiate() as BountyCard  # res://run/bounty_card.tscn
			prefab.display(offers[0], 2)
			root.add_child(prefab)
			check(prefab.name_label.text == offers[0].display_name and prefab.accept_button.disabled, "prefab configured before ready")
			var selections: Array[BountyData] = []
			prefab.selected.connect(func(contract: BountyData) -> void: selections.append(contract))
			prefab.accept_button.pressed.emit()
			check(selections.is_empty(), "locked card cannot select")
			prefab.display(offers[1])
			prefab.accept_button.pressed.emit()
			check(selections == [offers[1]], "reused card selects current contract once")
			prefab.free()
		await process_frame
		await process_frame
		var minimum: Vector2 = town.get_node("Layout").get_combined_minimum_size()
		check(minimum.x <= 470 and minimum.y <= 264, "board fits viewport %s" % minimum)
		var leader := board.leader_button
		check(not leader.disabled, "showdown available throughout preparation")
		check(leader.text.contains(data.chapter.gang_leader.display_name), "leader summary data")
		if stage <= 6:
			if stage in data.chapter.lieutenant_hunt_stages:
				check(offers == [data.lieutenant_for_stage(stage)], "dedicated lieutenant hunt")
			else:
				check(offers.size() == 3 and offers[0] != offers[1] and offers[1] != offers[2] and offers[0] != offers[2], "distinct offers including repeated stages")
			var cards: HBoxContainer = board.get_node("%Cards")
			check(cards.get_child_count() == offers.size(), "one prefab per offer")
			var previous_right := 0.0
			for index in cards.get_child_count():
				var card := cards.get_child(index) as BountyCard
				check(card.bounty == offers[index] and card.name_label.text == data.encounter_enemy(offers[index]).title, "card shows its contract")
				var prize := data.contract_reward(offers[index])
				check(card.reward_label.text == "%dF · $%d" % [prize.x, prize.y], "card shows both currencies")
				check(card.position.x >= previous_right, "cards line up horizontally without overlap")
				previous_right = card.position.x + card.size.x
				check(board.get_global_rect().encloses(card.get_global_rect()), "all three cards fit without scrolling")
				check(town.get_global_rect().encloses(card.get_global_rect()), "cards stay inside viewport")
				check(card.get_global_rect().encloses(card.accept_button.get_global_rect()), "accept button fits card")
			leader.pressed.emit()
			check(manager.current == town and board.confirm.visible, "early showdown waits for confirmation")
			board.confirm.canceled.emit()
			(cards.get_child(0) as BountyCard).accept_button.pressed.emit()
		else:
			check(offers.is_empty(), "boss follows preparation")
			leader.pressed.emit()
		var combat := manager.current as CombatScreen
		var contract := data.active_contract
		var progress := data.active_objective
		check(combat.duel.pouch == expected_pouch, "pouch carry")
		combat.spin_seconds = 0
		combat.duel.prepare_turn()
		combat.duel.enemy_hp = 1
		combat.duel.hp = 20
		combat.debug.set_slot(combat.duel.ammo, 0, DEADEYE)
		combat.debug.set_slot(combat.duel.ammo, 1, DEADEYE)
		combat.duel.ammo.eject(2)
		combat.duel.debug_next_chamber = 0
		combat.fire.pressed.emit()
		combat.refresh()
		await process_frame
		var payout := manager.economy.reward_for(contract, data.chapter) if contract == data.chapter.gang_leader else data.contract_reward(contract)
		favors += payout.x
		money += payout.y
		if progress and progress.status == ObjectiveProgress.Status.COMPLETE:
			money += progress.objective.bonus_money
		check(data.favors == (favors if stage < 7 else 0) and manager.campaign.data.money + data.expedition_cash == money and data.hunt_stage == mini(stage + 1, 7), "single payout and stage advance")
		if stage <= 6:
			var reward := manager.current as RewardScreen
			var count := data.pouch.size()
			reward.choice_requested.emit(3)
			check(manager.current == reward, "invalid choice")
			if stage == 1:
				var button := reward.get_node("%Cards").get_child(0) as Button
				for bullet in DuelCatalog.BULLETS:
					if button.text.begins_with(bullet.title):
						expected_pouch.append(bullet)
				button.pressed.emit()
			else:
				reward.choice_requested.emit(-1)
			reward.choice_requested.emit(0)
			check(data.pouch == expected_pouch and data.pouch.size() == count + (1 if stage == 1 else 0), "single choice or skip")
	check(manager.current is RunResult and data.status == RunData.Status.VICTORY, "boss completion")
	(manager.current.get_node("%Retry") as Button).pressed.emit()
	check(manager.data != data and manager.data.hunt_stage == 1 and manager.data.favors == 0 and manager.campaign.data.money + manager.data.expedition_cash == money, "fresh retry resets Favors and keeps money")
	data = manager.data
	var chapter := data.chapter.duplicate() as ChapterData
	chapter.contract_pool.assign([chapter.contract_pool[0], chapter.contract_pool[0]])
	data.chapter = chapter
	manager.generate_offers()
	check(manager.offered.size() == 1, "small pool has no duplicate")
	data.defeated_enemies.append(manager.offered[0].enemy.get_id())
	manager.generate_offers()
	check(manager.offered.size() == 1, "small pool permits past enemies")
	var town := manager.current as TownHub
	town.contract_selected.emit(manager.offered[0])
	var combat := manager.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame
	check(manager.current is RunResult and data.hunt_stage == 1, "defeat does not advance")
	var profile := RewardProfile.new()
	profile.rarity_weights = [0.0, 0.0, 1.0]
	var reward_rng := RandomNumberGenerator.new()
	reward_rng.seed = 42
	var options := AmmunitionRewards.draw(reward_rng, profile)
	for bullet in options:
		check(bullet.rarity == BulletDefinition.Rarity.RARE, "rarity profile")
	profile.category_weights = {BulletDefinition.Category.ATTACK: 0.0}
	for bullet in AmmunitionRewards.draw(reward_rng, profile):
		check(bullet.category != BulletDefinition.Category.ATTACK, "category profile")
	game.free()
	fixture.clean()
	await process_frame
	print("Bounty board failures: ", failures)
	quit(int(failures > 0))
