extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	exercise.call_deferred()

func hunt(manager: RunManager, contract: BountyData, won := true) -> void:
	manager.data.current_offers.assign([contract])
	manager.data.offer_objectives.clear()
	(manager.current as TownHub).contract_selected.emit(contract)
	var combat := manager.current as CombatScreen
	combat.combat_finished.emit(won, 30 if won else 0, combat.duel.pouch)
	combat.combat_finished.emit(won, 30 if won else 0, combat.duel.pouch)
	await process_frame

func exercise() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var campaign := manager.campaign
	var run := manager.data
	var chapter := run.chapter
	check(run.favors == 0 and campaign.data.money == 0, "Fresh campaign and run start empty")
	var easy := preload("uid://rpc313uuxtxd")  # res://run/contracts/drifter.tres
	var medium := preload("uid://b6bg3e8xyl8fs")  # res://run/contracts/gambler.tres
	var hard := preload("uid://bloty4clcrkvy")  # res://run/contracts/duelist.tres
	var expected := Vector3i.ZERO
	for row in [[easy, Vector3i(3, 10, 20)], [medium, Vector3i(5, 15, 30)], [hard, Vector3i(7, 25, 40)]]:
		var xp := campaign.data.hunter_xp
		await hunt(manager, row[0])
		expected += row[1]
		check(run.favors == expected.x and run.expedition_cash == expected.y and campaign.data.money == 0 and campaign.data.hunter_xp == xp + row[1].z, "%s tier pays once into expedition cash: %d F, $%d, %d XP" % [row[0].difficulty, row[1].x, row[1].y, row[1].z])
		var reward := manager.current as RewardScreen
		check(reward.get_node("%Summary").text.contains("+%d Favors" % row[1].x) and reward.get_node("%Summary").text.contains("+$%d" % row[1].y), "Reward screen shows both currencies")
		var options := reward.get_node("%Cards").get_child_count()
		var pouch := run.pouch.size()
		reward.choice_requested.emit(0)
		check(options > 0 and run.pouch.size() == pouch + 1 and run.favors == expected.x and run.expedition_cash == expected.y, "Ammunition reward stays free")
	var saved := SaveManager.new(fixture.path).load_campaign()
	check(saved.expedition_cash == expected.y and saved.expedition_id == run.expedition_id and saved.money == 0, "Earned cash recorded in the ledger immediately")
	# Lieutenant hunt.
	var lieutenant := run.lieutenants[0]
	await hunt(manager, lieutenant)
	expected += Vector3i(6, 30, 0)
	check(run.favors == expected.x and run.expedition_cash == expected.y, "Lieutenant pays 6 Favors and $30 cash")
	(manager.current as RewardScreen).choice_requested.emit(-1)
	# Defeat pays nothing; unspent cash returns to savings; Favors expire.
	await hunt(manager, easy, false)
	check(manager.current is RunResult and campaign.data.money == expected.y and campaign.data.expedition_id == 0, "Defeat returns the cash to savings")
	var summary: String = (manager.current as RunResult).get_node("%Summary").text
	check(summary.contains("$%d earned" % expected.y) and summary.contains("$%d cash back" % expected.y) and summary.contains("%d Favors (expired)" % expected.x), "Result shows earnings, cash returned and expired Favors: %s" % summary)
	check(run.favors == 0, "Favors reset after the run")
	manager.start_run()
	check(manager.data.favors == 0 and campaign.data.money == expected.y, "Favors reset, money persists across restart")
	# Money survives relaunch from disk.
	game.free()
	game = fixture.hunt()
	root.add_child(game)
	manager = game.get_node("RunManager")
	campaign = manager.campaign
	run = manager.data
	check(campaign.data.money == expected.y and run.favors == 0, "Money persists after relaunch")
	check((manager.current as TownHub).hud.get_node("%MoneyLabel").text == "$0", "Town HUD shows expedition cash, not savings")
	# Early showdown with both lieutenants: rewards only after full victory.
	var board := (manager.current as TownHub).services.get_child(0) as BountyBoard
	board.leader_button.pressed.emit()
	board.confirm.confirmed.emit()
	var combat := manager.current as CombatScreen
	check(combat.duel.enemies.size() == 3, "Showdown roster of three")
	var money := campaign.data.money
	combat.duel.enemies[0].hp = 0
	check(campaign.data.money == money, "No reward before the whole showdown is won")
	combat.combat_finished.emit(true, 20, combat.duel.pouch)
	combat.combat_finished.emit(true, 20, combat.duel.pouch)
	await process_frame
	# Riding out at hour 0 also pays the midnight clock's bonus for all six hours.
	var early := run.chapter.midnight_clock.early_bonus_per_hour() * run.total_hunt_stages
	check(run.early_bonus_paid == early and early.x > 0, "Hour-0 showdown pays the full early bonus: %s" % early)
	check(campaign.data.money == money + 300 + 150 * 2 + early.x and run.favors == 0, "Showdown deposits $300 + $150 per lieutenant + early bonus into savings, no Favors, once")
	check(run.xp_breakdown == {"Gang leader": 150, "Showdown lieutenant": 100, "Before midnight": early.y}, "Showdown XP: %s" % run.xp_breakdown)
	money = campaign.data.money
	manager.start_run()
	board = (manager.current as TownHub).services.get_child(0) as BountyBoard
	board.leader_button.pressed.emit()
	board.confirm.confirmed.emit()
	combat = manager.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame
	check(manager.current is RunResult and campaign.data.money == money, "Showdown defeat pays nothing, money kept")
	game.free()
	fixture.clean()
	await process_frame
	print("Economy failures: ", failures)
	quit(int(failures > 0))
