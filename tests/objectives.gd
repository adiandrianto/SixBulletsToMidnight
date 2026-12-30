extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _initialize() -> void:
	exercise.call_deferred()

func exercise() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var count := 0
	for sample in 64:
		runs.rng.seed = sample
		runs.generate_offers()
		count += runs.data.offer_objectives.size()
	check(count in range(65, 128), "About half of regular offers have objectives")
	var offers := runs.data.offer_objectives.duplicate()
	runs.rng.seed = 63
	runs.generate_offers()
	check(runs.data.offer_objectives == offers, "Objective rolls are seeded")
	runs.current.chosen_contract = null
	runs.current.select_service(TownHub.Service.DOCTOR)
	runs.current.select_service(TownHub.Service.BOARD)
	check(runs.data.offer_objectives == offers, "Navigation preserves objective rolls")
	var probe := Duel.new()
	probe.max_trick = 0
	probe.revolver = probe.revolver.duplicate() as RevolverData
	probe.revolver.golden_indices = PackedInt32Array()
	var pouch: Array[BulletDefinition] = [DuelCatalog.BULLETS[0]]
	var enemy := runs.offered[0].enemy
	for restricted in [preload("uid://uasw8xxmevqr"), preload("uid://5dduu6y1lupf"), preload("uid://bs5q0piel2fcq")]:  # res://objectives/tricks.tres, res://objectives/golden.tres, res://objectives/block.tres
		check(not restricted.eligible(enemy, pouch, probe), "Incompatible loadout filtered")
	var passive := enemy.duplicate() as EnemyDefinition
	# The catalog's Heal 6 also attacks, so use a pure heal for this check.
	var heal := EnemyAction.new()
	heal.action_type = EnemyDefinition.Action.HEAL
	heal.amount = 6
	passive.actions.assign([EnemyActionSlot.new([heal])])
	check(not preload("uid://bs5q0piel2fcq").eligible(passive, runs.data.pouch, probe), "Enemy cannot trigger block objective")  # res://objectives/block.tres
	probe.free()
	var success := ObjectiveProgress.Status.COMPLETE
	for definition in runs.objectives:
		runs.start_run()
		var data := runs.data
		var offer := runs.offered[0]
		data.offer_objectives[offer.id] = definition
		runs.current.contract_selected.emit(offer)
		var screen := runs.current as CombatScreen
		var objective_slot := screen.get_node("%ObjectiveSlot")
		check(objective_slot.get_child_count() == 1, "One side job per contract")
		var card := objective_slot.get_child(0)
		check(card.get_node("Content/Title").text == definition.title, "Side job shows its name")
		check(card.get_node("Content/Description").text == definition.description, "Side job explains the condition")
		check(card.get_node("Content/Header/Reward").text == "+$%d" % definition.bonus_money, "Side job shows the bonus")
		screen.spin_seconds = 0
		var duel := screen.duel
		var tracker := data.active_objective
		duel.prepare_turn()
		match definition.metric:
			BountyObjectiveData.Metric.COMBOS:
				duel.combo_resolved.emit(preload("uid://smffciexp6j5"))  # res://data/combos/GGG.tres
				check(tracker.progress == 1, "Every combo counts toward the combo objective")
				for i in definition.target:
					duel.combo_resolved.emit(preload("uid://q54503neh1bf"))  # res://data/combos/AAA.tres
			BountyObjectiveData.Metric.DISTINCT_COMBOS:
				for i in 4:
					duel.combo_resolved.emit(preload("uid://smffciexp6j5"))  # res://data/combos/GGG.tres
				check(tracker.progress == 1, "Repeated combo type counts once")
				duel.combo_resolved.emit(preload("uid://q54503neh1bf"))  # res://data/combos/AAA.tres
				check(tracker.status == ObjectiveProgress.Status.ACTIVE, "Two combo types are not enough")
				duel.combo_resolved.emit(preload("uid://cdma1c2y2a0d3"))  # res://data/combos/FFF.tres
				duel.combo_resolved.emit(preload("res://data/combos/BB.tres"))
				check(tracker.status == ObjectiveProgress.Status.ACTIVE, "Four combo types are not enough")
				duel.combo_resolved.emit(preload("res://data/combos/FF.tres"))
				check(tracker.status == ObjectiveProgress.Status.COMPLETE, "Fifth distinct combo completes the objective")
			BountyObjectiveData.Metric.BLOCK:
				duel.block = 15
				duel.hurt(false, 2)
				duel.hurt(true, 8)
				check(tracker.progress == 8, "Only player mitigation counts")
				duel.hurt(true, 10)
			BountyObjectiveData.Metric.HP_LOSS:
				duel.block = 3
				duel.hurt(true, 3)
				check(tracker.status == ObjectiveProgress.Status.ACTIVE, "Block protects Untouchable")
				duel.hurt(true, 1)
			BountyObjectiveData.Metric.GOLDEN:
				var shot := ShotRecord.new()
				shot.golden = true
				duel.shot_resolved.emit(shot, null)
				shot.misfire = false
				for i in 3:
					duel.shot_resolved.emit(shot, null)
			BountyObjectiveData.Metric.TRICKS:
				var trick := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres
				duel.use_skill(trick)
				duel.cancel_target()
				check(tracker.progress == 0, "Canceled Trick ignored")
				for i in 5:
					duel.tp = duel.max_tp
					duel.use_skill(trick)
					duel.target(false, 0)
					duel.target(false, 1)
			BountyObjectiveData.Metric.TURNS:
				duel.turn = 6
				duel.begin_turn()
				check(tracker.status == ObjectiveProgress.Status.FAILED, "Turn six fails deadline")
				screen.restart()
				check(tracker.status == ObjectiveProgress.Status.ACTIVE, "Restart clears progress")
				duel.turn = 5
				duel.begin_turn()
		var status := card.get_node("Content/Footer/Status") as Label
		if tracker.status == ObjectiveProgress.Status.FAILED:
			check(status.text == "FAILED" and card.get_node("Content/Header/Reward").text == "$0", "Failed job clears the bonus")
		elif tracker.status == success:
			check(status.text == "COMPLETE", "Finished job shows completion")
		elif definition.metric == BountyObjectiveData.Metric.TURNS:
			check(status.text == "LAST TURN", "Deadline warns on the last turn")
		var money_before := data.money
		screen.combat_finished.emit(true, duel.hp, duel.pouch)
		screen.combat_finished.emit(true, duel.hp, duel.pouch)
		await process_frame
		var earned := definition.metric != BountyObjectiveData.Metric.HP_LOSS
		check((tracker.status == success) == earned, definition.title + " outcome")
		var prize := data.contract_reward(offer)
		check(data.money == money_before + prize + (definition.bonus_money if earned else 0), "Exactly one payout: bounty and objective Money")
		check(runs.current is RewardScreen and runs.current.get_node("%Summary").text.contains(definition.title), "Objective result displayed")
		runs.current.choice_requested.emit(-1)
		check(runs.current is TownHub and data.active_objective == null, "Objective cleared after encounter")
	runs.start_run()
	var contract := runs.offered[0]
	runs.data.offer_objectives[contract.id] = preload("uid://d3kjr8jelxerc")  # res://objectives/turns.tres
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame
	check(runs.current is RunResult and runs.data.money == 0, "Defeat pays nothing")
	game.free()
	fixture.clean()
	await process_frame
	print("Objective failures: ", failures)
	quit(int(failures > 0))
