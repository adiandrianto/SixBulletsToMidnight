extends Node

var failures := 0
var fixture := CampaignFixture.new()
var game: Node
var runs: RunManager

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func ride() -> void:
	if game:
		game.free()
	game = fixture.game()
	add_child(game)
	runs = game.get_node("RunManager")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()

func finish(contract: BountyData, won: bool) -> void:
	runs.data.offer_objectives.clear()
	runs.select_contract(contract, runs.current)
	var screen := runs.current as CombatScreen
	screen.combat_finished.emit(won, 15 if won else 0, screen.duel.pouch)
	screen.combat_finished.emit(won, 15 if won else 0, screen.duel.pouch)
	await get_tree().process_frame
	await get_tree().process_frame

func fields() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(fixture.path))

func write_fields(raw: Dictionary) -> void:
	var file := FileAccess.open(fixture.path, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()

func exercise() -> void:
	ride()
	check(runs.data.money == 0 and not fields().has("money"), "Fresh campaign starts at zero")
	var regular := runs.offered[0]
	# Content authors can give any contract a fixed payout, including zero.
	var profile := RewardProfile.new()
	profile.money = 110
	var original := regular.reward_profile
	regular.reward_profile = profile
	await finish(regular, true)
	regular.reward_profile = original
	check(runs.data.money == 110 and fields().campaign.checkpoint.money == 0, "One credit without changing the chapter entry")
	check(runs.current is RewardScreen and runs.current.get_node("%MoneyLabel").text.begins_with("+110"), "Receipt matches the payout")
	(runs.current as RewardScreen).choice_requested.emit(-1)
	while runs.data.regular_bounty_wins < runs.data.chapter.regular_limit:
		await finish(runs.offered[0], true)
		(runs.current as RewardScreen).choice_requested.emit(-1)
	for elite in runs.data.lieutenants:
		var balance := runs.data.money
		var payout := runs.data.contract_reward(elite)
		await finish(elite, true)
		check(payout > 0 and runs.data.money == balance + payout, "Elite victory credits run Money")
		(runs.current as RewardScreen).choice_requested.emit(-1)
	var before_boss := runs.data.money
	var boss := runs.data.chapter.gang_leader
	var reward := runs.data.contract_reward(boss)
	await finish(boss, true)
	check(runs.data.chapter.id == &"chapter_02" and runs.data.money == before_boss + reward, "Boss payout carries into Chapter 2")
	ride()
	check(runs.data.chapter.id == &"chapter_02" and runs.data.money == before_boss + reward, "Chapter checkpoint restores Money")
	await finish(runs.offered[0], false)
	check(runs.data.money == 0 and fields().campaign.checkpoint.is_empty() and not fields().campaign.chapter_checkpoint.is_empty(), "Defeat closes wallet, keeps the chapter checkpoint")
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	check(runs.data.chapter.id == &"chapter_02" and runs.data.money == before_boss + reward, "Retry restores the chapter checkpoint's Money")
	runs.earn_money(30)
	runs.start_run()
	check(runs.data.money == 0, "Restart discards unspent balance")

	var target := runs.offered[0]
	await finish(target, true)
	# Version 6 stored a pending reward instead of a separate chapter entry.
	var current := fields()
	current.campaign.erase("chapter_checkpoint")
	var receipt := runs.reward_pending(target, (runs.current as RewardScreen).choices, 0, 2, null, null)
	current.campaign.checkpoint = runs.run_snapshot(receipt, &"")
	var legacy: Dictionary = current.profile.duplicate(true)
	legacy.merge(current.campaign)
	legacy.save_version = 6
	legacy.money = 900
	legacy.expedition_id = 4
	legacy.expedition_serial = 4
	legacy.expedition_cash = 9
	var state: Dictionary = legacy.checkpoint
	state.erase("money")
	state.expedition_id = 4
	state.favors = 7
	state.favors_earned = 7
	state.money_earned = 2
	state.pending.money = 2
	state.pending.favor = 3
	write_fields(legacy)
	ride()
	check(runs.current is RewardScreen and runs.data.money == 160 and runs.data.money_earned == 90, "Migration includes only matched run balances")
	check(runs.current.get_node("%MoneyLabel").text.begins_with("+50"), "Legacy pending receipt converts without paying again")
	var migrated := fields()
	check(migrated.save_version == CampaignData.VERSION and not migrated.has("money") and not migrated.has("expedition_cash") and not migrated.campaign.checkpoint.has("favors"), "Migrated snapshot has only run Money")
	ride()
	check(runs.data.money == 160, "Migration is idempotent across restart")
	state.expedition_id = 3
	write_fields(legacy)
	ride()
	check(runs.data.money == 0 and runs.current is TownHub, "Orphaned balances cannot fund a new attempt")
	# The last chapter closes the same wallet on victory.
	var last := runs.campaign.chapters.back() as ChapterData
	runs.campaign.data.profile.unlocked_chapter_ids.append(last.id)
	runs.start_chapter(last)
	for elite in runs.data.lieutenants:
		runs.data.defeated_lieutenant_ids.append(elite.id)
	runs.earn_money(9)
	await finish(last.gang_leader, true)
	check(runs.data.status == RunData.Status.VICTORY and runs.data.money == 0 and runs.data.money_earned > 9 and fields().campaign.checkpoint.is_empty(), "Final victory retains earnings only in the result")
	game.free()
	for old_version in range(1, 7):
		write_fields({"save_version": old_version, "money": 900, "hunter_xp": 199})
		var storage := SaveManager.new(fixture.path)
		var career := storage.load_campaign()
		check(storage.migrated and career.profile.hunter_xp == 199 and career.campaign.checkpoint.is_empty(), "Legacy profile without active run preserves XP")
	write_fields({"save_version": CampaignData.VERSION + 1})
	var future := SaveManager.new(fixture.path)
	future.load_campaign()
	check(not future.writable and fields().save_version == CampaignData.VERSION + 1, "A newer save stays intact")
	fixture.clean()
	print("Economy failures: ", failures)
	get_tree().quit(int(failures > 0))
