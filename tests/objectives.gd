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
	runs.current.navigation.current_tab = TownHub.Service.DOCTOR
	runs.current.navigation.current_tab = TownHub.Service.BOARD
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
	passive.actions.assign([EnemyActionSlot.new([preload("res://data/enemy_actions/heal_6.tres")])])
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
		check(objective_slot.get_child_count() == 1 and objective_slot.get_child(0).text.contains(definition.title), "Contract objective appears in its slot without LeftPanel")
		screen.spin_seconds = 0
		var duel := screen.duel
		var tracker := data.active_objective
		duel.prepare_turn()
		match definition.metric:
			BountyObjectiveData.Metric.COMBOS:
				duel.combo_resolved.emit(preload("uid://cslgilitgkaax"))  # res://data/combos/GG.tres
				check(tracker.progress == 1, "Every combo counts toward the combo objective")
				for i in definition.target:
					duel.combo_resolved.emit(preload("uid://dqqokh0ilws3j"))  # res://data/combos/AA.tres
			BountyObjectiveData.Metric.DISTINCT_COMBOS:
				for i in 4:
					duel.combo_resolved.emit(preload("uid://cslgilitgkaax"))  # res://data/combos/GG.tres
				check(tracker.progress == 1, "Repeated combo type counts once")
				duel.combo_resolved.emit(preload("uid://dqqokh0ilws3j"))  # res://data/combos/AA.tres
				check(tracker.status == ObjectiveProgress.Status.ACTIVE, "Two combo types are not enough")
				duel.combo_resolved.emit(preload("uid://bnbqrnpjy6ewe"))  # res://data/combos/FF.tres
				check(tracker.status == ObjectiveProgress.Status.COMPLETE, "Third distinct combo completes the objective")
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
		var favors_before := data.favors
		var money_before := data.expedition_cash
		screen.combat_finished.emit(true, duel.hp, duel.pouch)
		screen.combat_finished.emit(true, duel.hp, duel.pouch)
		await process_frame
		var earned := definition.metric != BountyObjectiveData.Metric.HP_LOSS
		check((tracker.status == success) == earned, definition.title + " outcome")
		var prize := runs.economy.reward_for(offer, data.chapter)
		check(data.favors == favors_before + prize.x and data.expedition_cash == money_before + prize.y + (definition.bonus_money if earned else 0), "Exactly one payout: Favors to the run, bounty and objective money to expedition cash")
		check(runs.current is RewardScreen and runs.current.get_node("%Summary").text.contains(definition.title), "Objective result displayed")
		runs.current.choice_requested.emit(-1)
		check(runs.current is TownHub and data.active_objective == null, "Objective cleared after encounter")
	runs.start_run()
	var money_after := runs.campaign.data.money
	var contract := runs.offered[0]
	runs.data.offer_objectives[contract.id] = preload("uid://d3kjr8jelxerc")  # res://objectives/turns.tres
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame
	check(runs.current is RunResult and runs.data.favors == 0 and runs.campaign.data.money == money_after, "Defeat pays nothing")
	game.free()
	fixture.clean()
	await process_frame
	print("Objective failures: ", failures)
	quit(int(failures > 0))
