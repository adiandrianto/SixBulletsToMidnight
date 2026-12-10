extends SceneTree

var fixture := CampaignFixture.new()
var failures := 0
var promotions: Array[StringName] = []

func _initialize() -> void:
	exercise.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func encounter(runs: RunManager, contract: BountyData, won: bool, objective: BountyObjectiveData = null) -> void:
	runs.data.current_offers.assign([contract])
	runs.data.offer_objectives.clear()
	if objective:
		runs.data.offer_objectives[contract.id] = objective
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(won, 8 if won else 0, combat.duel.pouch)
	combat.combat_finished.emit(won, 8 if won else 0, combat.duel.pouch)
	await process_frame

func exercise() -> void:
	var game := fixture.game()
	var disk := SaveManager.new(fixture.path)
	var saved := CampaignData.new()
	saved.profile.hunter_xp = 170
	saved.profile.hunter_rank = 6
	check(disk.save_campaign(saved) == OK, "Seed career")
	root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var career := runs.campaign
	var thresholds := [0, 200, 500, 1000, 1800, 3000]
	for i in thresholds.size():
		var threshold: int = thresholds[i]
		check(career.rank_number(threshold) == i + 1, "Threshold %d" % threshold)
		if i > 0:
			check(career.rank_number(threshold - 1) == i, "Below threshold %d" % threshold)
	check(career.current_rank().id == &"greenhorn" and disk.load_campaign().profile.hunter_rank == 1, "Derive and repair saved rank")
	career.rank_changed.connect(func(before: HunterRankData, after: HunterRankData) -> void:
		check(career.ranks.find(after) == career.ranks.find(before) + 1, "Ordered rank transitions")
		promotions.append(after.id))
	runs.start_run()
	runs.start_run()
	check(career.data.profile.hunter_xp == 170, "Starting and abandoning award nothing")
	var easy := preload("uid://rpc313uuxtxd")  # res://run/contracts/drifter.tres
	await encounter(runs, easy, true, preload("uid://d3kjr8jelxerc"))  # res://objectives/turns.tres
	check(career.data.profile.hunter_xp == 200 and promotions == [&"deputy"], "Easy and successful objective reach Deputy exactly once")
	career.reward_encounter(runs.data, easy, true)
	check(disk.load_campaign().profile.hunter_xp == 200 and disk.load_campaign().profile.hunter_rank == 2, "Encounter persisted before reward choice and duplicate ignored")
	runs.current.choice_requested.emit(AmmunitionRewards.SKIP)
	for contract: BountyData in [easy, preload("uid://b6bg3e8xyl8fs"), preload("uid://bloty4clcrkvy"), runs.data.lieutenants[0]]:  # res://run/contracts/gambler.tres, res://run/contracts/duelist.tres
		await encounter(runs, contract, true, preload("uid://x1oao5h58t4a"))  # res://objectives/combos.tres
		runs.current.choice_requested.emit(AmmunitionRewards.SKIP)
	check(career.data.profile.hunter_xp == 340 and runs.data.xp_breakdown == {"Easy bounty":40,"Medium bounty":30,"Hard bounty":40,"Lieutenant":50,"Optional objectives":10}, "Repeated bounty, difficulty tiers, failed objectives and lieutenant override")
	await encounter(runs, easy, false, preload("uid://d3kjr8jelxerc"))  # res://objectives/turns.tres
	check(disk.load_campaign().profile.hunter_xp == 340 and runs.current.get_node("%Experience").text.ends_with("+170"), "Defeat keeps earned XP and itemizes only this run")
	check(runs.current.get_node("%Banner").visible and "Deputy" in runs.current.get_node("%Banner").get_node("%Promotion").text, "Promotion appears on defeat")
	runs.current.get_node("%Retry").pressed.emit()
	check(runs.data.xp_breakdown.is_empty() and runs.data.ranks_gained.is_empty(), "Retry resets summary")
	career.gang_leader_xp = 3000
	runs.data.hunt_stage = runs.data.total_hunt_stages + 1
	runs.data.defeated_lieutenant_ids.assign(runs.data.lieutenants.map(func(l: BountyData) -> StringName: return l.id))
	await encounter(runs, runs.data.chapter.gang_leader, true)
	check(promotions == [&"deputy", &"gunslinger", &"veteran", &"marshal", &"legend"], "Every skipped threshold emitted once")
	check(runs.data.xp_breakdown == {"Gang leader":3000} and career.data.profile.hunter_xp == 3340, "Configurable boss replaces difficulty XP")
	runs.current.get_node("%Return").pressed.emit()
	var hud: RankProgressBar = runs.current.get_node("%Career")
	check("Max rank" in hud.get_node("%ProgressText").text and hud.get_node("%Progress").ratio == 1.0 and career.next_rank() == null, "Full max-rank HUD")
	game.free()
	game = fixture.hunt()
	root.add_child(game)
	runs = game.get_node("RunManager")
	check(runs.campaign.current_rank().id == &"legend" and runs.campaign.data.profile.hunter_xp == 3340, "Max rank survives relaunch")
	runs.data.hunt_stage = runs.data.total_hunt_stages + 1
	runs.data.defeated_lieutenant_ids.assign(runs.data.lieutenants.map(func(l: BountyData) -> StringName: return l.id))
	await encounter(runs, runs.data.chapter.gang_leader, true)
	check(runs.campaign.data.profile.hunter_xp == 3490 and not runs.current.get_node("%Banner").visible, "Default boss XP continues at max without another promotion")
	game.free()
	await process_frame
	fixture.clean()
	print("Hunter XP failures: ", failures)
	quit(int(failures > 0))
