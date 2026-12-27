extends Node

## Story Campaign: chapter progression, checkpoints, retry, replay, mode
## switching, Last Stand unlock and final victory.
## Scene-launched (tests/story_campaign.tscn) so autoloads exist.

const K := Collection.Kind
const Mode := CampaignData.GameMode

var fixture := CampaignFixture.new()
var failures := 0
var checks := 0
var last_volley := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	if BuildConfig.is_demo:
		await demo_flow()
	else:
		check(BuildConfig.max_chapter == 6 and SaveManager.new().path == "user://campaign.json", "Full campaign defaults")
		chapter_data()
		await story_flow()
		await reward_limits()
	fixture.clean()
	print("Story campaign: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

# --- Helpers -------------------------------------------------------------------------

func launch() -> RunManager:
	var game := fixture.game()
	get_tree().root.add_child(game)
	return game.get_node("RunManager")

func close(runs: RunManager) -> void:
	runs.get_parent().free()
	await get_tree().process_frame

func on_disk() -> CampaignData:
	return SaveManager.new(fixture.path).load_campaign()

func xp(runs: RunManager) -> int:
	return runs.campaign.data.profile.hunter_xp

func regular(runs: RunManager, index := 0) -> BountyData:
	var regulars := runs.data.chapter.contract_pool.filter(func(c: BountyData) -> bool: return c.contract_type == BountyData.ContractType.REGULAR)
	return regulars[index % regulars.size()]

func finish_story(runs: RunManager, expected: ChapterIntro) -> void:
	var screen := runs.current as ChapterIntroScreen
	if expected.kind == ChapterIntro.Kind.SHOWDOWN:
		check(runs.current is CombatScreen and not runs.current.can_process(), "Boss dialogue suspends the duel in place")
		screen = runs.current.get_node_or_null("ChapterIntroScreen") as ChapterIntroScreen
		check(screen != null and screen.can_process() and not screen.get_node("%Frame").visible and screen.get_node("%DialoguePanel").visible, "Only the dialogue panel covers combat")
	check(screen != null and screen.intro == expected, "Story plays in order: " + expected.resource_path)
	if screen:
		screen.skip_to_end()
		check(screen.clock.display_hour == expected.clock_hour, "Story clock matches the scene")
		screen.advance()


func fight(runs: RunManager, contract: BountyData, won: bool) -> CombatScreen:
	if contract != runs.data.chapter.gang_leader and contract not in runs.data.lieutenants:
		runs.data.current_offers.assign([contract])
	runs.data.offer_objectives.clear()
	var chapter := runs.data.chapter
	runs.current.contract_selected.emit(contract)
	if contract == chapter.gang_leader and chapter.before_boss:
		finish_story(runs, chapter.before_boss)
	var combat := runs.current as CombatScreen
	check(combat != null, "%s fight opens in %s" % [contract.id, runs.data.chapter.id])
	if combat:
		check(combat.can_process(), "Combat resumes after dialogue")
		last_volley = combat.duel.shots_this_turn()
		combat.combat_finished.emit(won, 9 if won else 0, combat.duel.pouch)
		await get_tree().process_frame
	return combat

func skip_reward(runs: RunManager) -> void:
	if runs.current is RewardScreen:
		(runs.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)

## Clears the chapter the honest way for its elites (each needs its regular wins),
## then beats the Gang Leader.
func clear_chapter(runs: RunManager) -> void:
	var run := runs.data
	var chapter := run.chapter
	check(not run.can_hunt(chapter.gang_leader), "%s boss is locked while elites stand" % chapter.id)
	for elite in run.lieutenants:
		run.regular_bounty_wins = maxi(run.regular_bounty_wins, elite.enemy.required_bounty_wins)
		check(run.can_hunt(elite), "%s elite %s opens at its threshold" % [chapter.id, elite.id])
		await fight(runs, elite, true)
		skip_reward(runs)
	check(run.can_hunt(chapter.gang_leader), "%s boss opens once every elite is down" % chapter.id)
	await fight(runs, chapter.gang_leader, true)
	if chapter.after_boss:
		finish_story(runs, chapter.after_boss)
	skip_reward(runs)
	await get_tree().process_frame
	if run.chapter != chapter:
		finish_story(runs, run.chapter.intro)

func enemy_actions(chapter: ChapterData) -> Array:
	var kinds := []
	var contracts: Array[BountyData] = chapter.contract_pool + chapter.lieutenant_pool
	if chapter.gang_leader:
		contracts.append(chapter.gang_leader)
	for contract in contracts:
		for slot in contract.enemy.actions:
			for option in slot.options:
				kinds.append(option.action_type)
	return kinds

# --- Suites ----------------------------------------------------------------------------

func chapter_data() -> void:
	var game := fixture.game()
	var chapters: Array[ChapterData] = (game.get_node("CampaignManager") as CampaignManager).chapters
	game.free()
	check(chapters.size() == 6, "Six chapters")
	var ids := chapters.map(func(c: ChapterData) -> String: return String(c.id))
	check(ids == ["chapter_01", "chapter_02", "chapter_03", "chapter_04", "chapter_05", "chapter_06"], "Chapter order")
	for i in chapters.size():
		var chapter := chapters[i]
		check(chapter.roster_problem().is_empty(), "%s roster: %s" % [chapter.id, chapter.roster_problem()])
		check(chapter.next_chapter_id == (StringName(ids[i + 1]) if i < 5 else &""), "%s leads to the next chapter" % chapter.id)
		check(not chapter.progression_focus.is_empty(), "%s states its focus" % chapter.id)
		check(chapter.regular_limit > 0 and not chapter.contract_pool.is_empty(), "%s keeps its regular bounties and limit" % chapter.id)
		var thresholds := chapter.lieutenant_pool.map(func(c: BountyData) -> int: return c.enemy.required_bounty_wins)
		var ordered := thresholds.duplicate()
		ordered.sort()
		check(thresholds == ordered and chapter.regular_limit == ordered.back(), "%s elite thresholds are cumulative" % chapter.id)
	var C := BulletDefinition.Rarity
	check(chapters.map(func(c: ChapterData) -> int: return c.max_ammunition_rarity) == [C.UNCOMMON, C.UNCOMMON, C.UNCOMMON, C.RARE, C.RARE, C.RARE], "Rarity ceilings by chapter")
	var status := [BulletDefinition.Category.POISON, BulletDefinition.Category.BURN]
	for i in 6:
		var blocked := status.all(func(cat: int) -> bool: return cat in chapters[i].restricted_ammunition_categories)
		check(blocked == (i < 2), "Poison and Burn ammunition %s in chapter %d" % ["held back" if i < 2 else "allowed", i + 1])
	check(chapters[1].rarity_multiplier(C.UNCOMMON) > chapters[0].rarity_multiplier(C.UNCOMMON), "Chapter 2 favours Uncommon rewards")
	# Enemy mechanics come from the existing chapter content, which is kept as is.
	# Report where it differs from the intended introduction order.
	var A := EnemyDefinition.Action
	check(A.POISON in enemy_actions(chapters[1]), "Chapter 2 has enemy Poison")
	if A.POISON in enemy_actions(chapters[0]):
		print("Content audit: Chapter 1 already has a Poison enemy (intended from Chapter 2).")
	var first_jam := chapters.find_custom(func(c: ChapterData) -> bool: return A.JAM in enemy_actions(c))
	if first_jam != 3:
		print("Content audit: enemy Jam first appears in chapter %d (intended: Chapter 4)." % (first_jam + 1))

func demo_flow() -> void:
	check(BuildConfig.max_chapter == 2 and SaveManager.new().path == "user://campaign_demo.json", "Demo defaults")
	fixture.intros = true
	var runs := launch()
	var career := runs.campaign
	check(career.chapters.size() == 2 and not career.find_chapter(&"chapter_03"), "Demo roster")
	check(not (runs.current as HuntersHideout).last_stand_button.visible, "Hide Last Stand")
	career.data.profile.unlock_flags.append("last_stand")
	check(runs.start_last_stand() == ERR_UNAUTHORIZED and runs.continue_last_stand() == ERR_UNAUTHORIZED, "Ignore stale Last Stand flag")
	career.data.profile.unlock_flags.erase("last_stand")
	check(DuelCatalog.ENEMIES.size() == 3 and not DuelCatalog.bullet_by_id("3"), "Filter Sheriff and Deadeye Round")
	check(not DuelCatalog.GREASE and not DuelCatalog.STEADY_HAND, "Filter later tricks")
	check(not TrinketManager.ITEMS.has(&"bandolier") and TrinketManager.ITEMS.has(&"medal"), "Demo trinkets")
	check(career.collection.problems().is_empty(), "Valid demo collection")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	finish_story(runs, runs.data.chapter.intro)
	await clear_chapter(runs)
	check(runs.data.chapter.id == &"chapter_02", "Advance to Chapter 2")
	runs.return_to_menu(runs.current)
	await close(runs)
	runs = launch()
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	check(runs.data.chapter.id == &"chapter_02", "Resume Chapter 2")
	await clear_chapter(runs)
	check(runs.current is RunResult and runs.current.get_node("%Subtitle").text == "DEMO COMPLETE", "Demo ending")
	var disk := on_disk()
	check(disk.profile.completed_chapter_ids.size() == 2 and not "chapter_03" in disk.profile.unlocked_chapter_ids, "No later unlock")
	check(disk.campaign.checkpoint.is_empty() and not runs.has_unfinished_campaign(), "Demo closes campaign")
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	check(runs.data.chapter.id == &"chapter_01", "Replay demo")
	await close(runs)

func story_flow() -> void:
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	var runs := launch()
	var career := runs.campaign
	var hideout := runs.current as HuntersHideout
	check(hideout.get_node("%StartHunt").text == "New Campaign" and not hideout.new_campaign_button.visible, "Fresh profile offers New Campaign only")
	(hideout.get_node("%StartHunt") as Button).pressed.emit()
	var run := runs.data
	var loadout := StartingLoadout.new(career.data.profile, career.current_rank(), career.data.campaign.starting_loadout)
	check(run.chapter.id == &"chapter_01" and run.money == 0 and run.hp == run.max_hp and run.pouch == loadout.pouch, "New Campaign: Chapter 1, 0 Money, starting loadout")
	check(career.data.campaign.chapter_checkpoint.get("chapter") == "chapter_01" and int(career.data.campaign.chapter_checkpoint.money) == 0, "Checkpoint at the start of Chapter 1")
	var combat := await fight(runs, regular(runs), true)
	check(last_volley == 3, "Chapter 1 fights use three-shot volleys")
	skip_reward(runs)
	check(xp(runs) == 10, "First win pays XP")
	runs.earn_money(7)
	var money := run.money
	# Main menu and back without losing anything.
	runs.return_to_menu(runs.current)
	hideout = runs.current as HuntersHideout
	check(hideout != null and runs.data == null and not on_disk().campaign.checkpoint.is_empty(), "Town returns to the Hideout with its checkpoint saved")
	check(hideout.get_node("%StartHunt").text == "Continue Campaign" and hideout.new_campaign_button.visible, "Hideout offers Continue and New Campaign")
	career.data.profile.unlock_flags.append("last_stand")
	check(runs.start_mode(Mode.LAST_STAND) == OK and runs.active_mode == Mode.LAST_STAND, "Switch to Last Stand")
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == money and runs.data.chapter.id == &"chapter_01", "Switching back keeps Campaign progress")
	career.data.profile.unlock_flags.erase("last_stand")
	runs.return_to_menu(runs.current)
	await close(runs)
	runs = launch()
	career = runs.campaign
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	check(runs.data.money == money and runs.data.contracts_completed == 1 and xp(runs) == 10, "Continue Campaign restores the save")
	# A new Campaign over an unfinished one needs confirmation.
	check(runs.new_campaign() == ERR_ALREADY_EXISTS and runs.data.money == money, "Unconfirmed New Campaign changes nothing")
	runs.return_to_menu(runs.current)
	hideout = runs.current as HuntersHideout
	hideout.new_campaign_button.pressed.emit()
	check(hideout.confirm_new_campaign.visible and runs.data == null, "New Campaign asks first")
	runs.play_story = true
	hideout.confirm_new_campaign.confirmed.emit()
	finish_story(runs, runs.data.chapter.intro)
	run = runs.data
	check(run and run.chapter.id == &"chapter_01" and run.money == 0 and run.contracts_completed == 0 and xp(runs) == 10, "Confirmed New Campaign starts over; Hunt XP kept")
	check(career.data.campaign.xp_claimed_encounters.is_empty(), "A new Campaign can pay encounter XP again")
	await fight(runs, regular(runs), true)
	skip_reward(runs)
	check(xp(runs) == 20, "Replayed encounter pays in a new Campaign")
	# Chapter 1 -> 2.
	await clear_chapter(runs)
	run = runs.data
	check(run.chapter.id == &"chapter_02" and runs.current is TownHub, "Chapter 2 follows Chapter 1")
	var entry := on_disk().campaign.chapter_checkpoint
	check(entry.get("chapter") == "chapter_02" and int(entry.money) == run.money and int(entry.hp) == run.hp, "Checkpoint at the start of Chapter 2")
	var entry_money := run.money
	var entry_hp := run.hp
	var entry_pouch := run.pouch.duplicate()
	var entry_trinkets := run.owned_trinkets.duplicate()
	var entry_completed := run.contracts_completed
	combat = await fight(runs, regular(runs), true)
	check(last_volley == 3, "Chapter 2 fights use three-shot volleys")
	skip_reward(runs)
	var xp_after_first := xp(runs)
	var unlocks_before := career.data.profile.unlocked_ammunition_ids.duplicate()
	run.pouch.append(DuelCatalog.BULLETS[0])
	runs.fit_bandolier()
	runs.earn_money(50)
	await fight(runs, regular(runs, 1), false)
	check(runs.current is RunResult and runs.current.get_node("%Retry").text == "Retry Chapter", "Defeat offers Retry Chapter")
	check(on_disk().campaign.checkpoint.is_empty() and on_disk().campaign.chapter_checkpoint.get("chapter") == "chapter_02", "Defeat keeps only the chapter checkpoint")
	var attempts := career.data.profile.total_attempts
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	run = runs.data
	check(run and run.chapter.id == &"chapter_02" and run.money == entry_money and run.hp == entry_hp, "Retry restores checkpoint Money and HP")
	check(run.pouch == entry_pouch and run.owned_trinkets == entry_trinkets and run.contracts_completed == entry_completed and run.hunt_stage == 1, "Retry restores inventory and progress")
	check(xp(runs) == xp_after_first and career.data.profile.unlocked_ammunition_ids == unlocks_before, "Hunt XP and unlocks remain after retry")
	check(career.data.profile.total_attempts == attempts + 1, "Retry counts as an attempt")
	await fight(runs, regular(runs), true)
	skip_reward(runs)
	check(xp(runs) == xp_after_first, "Replaying a checkpoint encounter pays no XP again")
	await fight(runs, regular(runs, 1), true)
	skip_reward(runs)
	check(xp(runs) == xp_after_first + 10, "A new encounter after the retry still pays")
	fixture.intros = true
	# Defeat, then relaunch: Continue retries from the chapter checkpoint.
	await fight(runs, regular(runs, 2), false)
	await close(runs)
	runs = launch()
	career = runs.campaign
	check(runs.current.get_node("%StartHunt").text == "Continue Campaign" and career.find_chapter(&"chapter_02").display_name in runs.current.get_node("%StartHunt").tooltip_text, "After a defeat the Hideout continues the chapter")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	run = runs.data
	check(run and run.chapter.id == &"chapter_02" and run.money == entry_money and run.hp == entry_hp, "Continue after defeat restores the chapter checkpoint")
	var completions := [0]
	runs.campaign.campaign_completed.connect(func(_run: RunData) -> void: completions[0] += 1)
	# Chapters 2 -> 6, Last Stand at Chapter 3.
	for number in range(2, 7):
		check(runs.data.chapter.id == StringName("chapter_%02d" % number), "Playing chapter %d" % number)
		check(("last_stand" in career.data.profile.unlock_flags) == (number > 3), "Last Stand %s before chapter %d" % ["unlocked" if number > 3 else "locked", number])
		await clear_chapter(runs)
		if number == 3:
			check("last_stand" in on_disk().profile.unlock_flags, "Completing Chapter 3 unlocks Last Stand permanently")
	check(completions[0] == 1, "One completion through the epilogue")
	var result := runs.current as RunResult
	check(result != null and result.get_node("%Subtitle").text == "CAMPAIGN COMPLETE" and result.get_node("%Retry").text == "Hunt Again", "Chapter 6 triggers Campaign victory")
	var disk := on_disk()
	check(disk.profile.campaign_victories == 1 and disk.campaign.checkpoint.is_empty() and disk.campaign.chapter_checkpoint.is_empty(), "Victory is recorded and the Campaign closes")
	check(not runs.has_unfinished_campaign() and disk.profile.completed_chapter_ids.size() == 6, "No unfinished Campaign after victory")
	var final_xp := xp(runs)
	(result.get_node("%Return") as Button).pressed.emit()
	check(runs.current.get_node("%StartHunt").text == "Replay Campaign" and not (runs.current as HuntersHideout).new_campaign_button.visible, "Hideout offers Replay Campaign")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	run = runs.data
	check(run.chapter.id == &"chapter_01" and run.money == 0 and xp(runs) == final_xp, "Replay starts at Chapter 1 with Hunt XP kept")
	check("last_stand" in career.data.profile.unlock_flags and career.data.profile.campaign_victories == 1, "Replay keeps Last Stand and the victory record")
	check(runs.start_mode(Mode.LAST_STAND) == OK, "Last Stand available during a replay")
	await close(runs)

func reward_limits() -> void:
	var save := CampaignData.new()
	save.profile.hunter_xp = 3000
	save.profile.hunter_rank = 6
	for bullet in DuelCatalog.BULLETS:
		save.profile.unlocked_ammunition_ids.append(str(bullet.id))
	SaveManager.new(fixture.path).save_campaign(save)
	var runs := launch()
	runs.new_campaign(true)
	var run := runs.data
	check("3" in run.eligible_ammunition_ids and "11" in run.eligible_ammunition_ids, "Rare and status rounds are permanently unlocked")
	var chapter := run.chapter
	# Elites, the boss and the Gunsmith may offer Uncommon rounds; regular bounties stay Common.
	var allowed := func(b: BulletDefinition) -> bool: return b.rarity <= BulletDefinition.Rarity.UNCOMMON and b.category not in [BulletDefinition.Category.POISON, BulletDefinition.Category.BURN]
	check(runs.campaign.collection.campaign_ammunition(chapter, run.eligible_ammunition_ids).all(allowed), "Chapter 1 reward pool respects its limits")
	for i in 30:
		for bullet in AmmunitionRewards.draw(runs.rng, null, runs.campaign.collection.campaign_ammunition(chapter, run.eligible_ammunition_ids), 3, chapter):
			check(allowed.call(bullet) and bullet.rarity == BulletDefinition.Rarity.COMMON, "Chapter 1 reward offer is Common and non-status")
		runs.refresh_shop_stock()
		for offer in run.shop_stock:
			check(allowed.call(offer.bullet), "Chapter 1 Gunsmith offer is never Rare or status")
	var ch4 := runs.campaign.find_chapter(&"chapter_04")
	check(runs.campaign.collection.campaign_ammunition(ch4, run.eligible_ammunition_ids).any(func(b: BulletDefinition) -> bool: return b.rarity == BulletDefinition.Rarity.RARE), "Chapter 4 offers Rare rounds")
	await close(runs)
