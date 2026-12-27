extends Node

## One profile through the whole game: Campaign Chapters 1-6 with spending,
## elites, bosses, unlocks, a mode switch, a checkpoint retry and a replay; then
## several Last Stand cycles, suspend/resume, death and a fresh run. Also checks
## that XP and rewards are never paid twice and enemy resources never change.
## Scene-launched (tests/end_to_end.tscn) so autoloads exist.

const E := LastStandConfig.Encounter
const K := Collection.Kind
const Mode := CampaignData.GameMode
const PROGRESSION := preload("res://campaign/hunt_progression.tres")
const STAND := preload("res://run/last_stand/last_stand_config.tres")

var fixture := CampaignFixture.new()
var failures := 0
var checks := 0
var runs: RunManager
## Every Hunt XP gain announced, to compare against the profile total.
var ledger := 0
var enemy_snapshot := {}

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	launch()
	snapshot_enemies()
	await campaign_journey()
	await last_stand_journey()
	check(ledger == profile().hunter_xp, "Every XP point was announced once (ledger %d, profile %d)" % [ledger, profile().hunter_xp])
	check(enemies_unchanged(), "Enemy and contract resources are unchanged after the whole journey")
	await close()
	fixture.clean()
	print("End to end: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

# --- Helpers -----------------------------------------------------------------------------

func launch() -> void:
	var game := fixture.game()
	get_tree().root.add_child(game)
	runs = game.get_node("RunManager")
	runs.campaign.hunt_xp_changed.connect(func(_total: int, gained: int, _source: String) -> void: ledger += gained)

func close() -> void:
	runs.get_parent().free()
	await get_tree().process_frame

func relaunch() -> void:
	await close()
	launch()

func profile() -> HunterProfile:
	return runs.campaign.data.profile

func on_disk() -> CampaignData:
	return SaveManager.new(fixture.path).load_campaign()

func hideout() -> HuntersHideout:
	return runs.current as HuntersHideout

func town() -> TownHub:
	return runs.current as TownHub

func fight(contract: BountyData, won: bool, claim := true) -> void:
	var run := runs.data
	if contract != run.chapter.gang_leader and contract not in run.lieutenants:
		run.current_offers.assign([contract])
	run.offer_objectives.clear()
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	check(combat != null, "Fight opens: %s" % contract.id)
	if not combat:
		return
	combat.combat_finished.emit(won, 12 if won else 0, combat.duel.pouch)
	combat.combat_finished.emit(won, 12 if won else 0, combat.duel.pouch)
	await get_tree().process_frame
	if won and claim and runs.current is RewardScreen:
		take_reward()

## Claims the first offered round, checking it joins the pouch exactly once.
func take_reward() -> void:
	var screen := runs.current as RewardScreen
	var cards := screen.get_node("%Cards").get_children()
	var before := runs.data.pouch.size()
	if cards.is_empty():
		screen.choice_requested.emit(AmmunitionRewards.SKIP)
		return
	var bullet: BulletDefinition = cards[0].bullet
	if runs.data.stand:
		check(str(bullet.id) in profile().unlocked_ammunition_ids, "Last Stand offers unlocked rounds only (%s)" % bullet.title)
	else:
		check(runs.data.chapter.allows_ammunition(bullet), "%s reward respects chapter limits (%s)" % [runs.data.chapter.id, bullet.title])
	screen.choice_requested.emit(0)
	screen.choice_requested.emit(0)
	check(runs.data.pouch.size() == before + 1, "Reward joins the pouch once")

func regular() -> BountyData:
	if runs.data.current_offers.is_empty():
		runs.generate_offers()
	return runs.data.current_offers[0] if not runs.data.current_offers.is_empty() else runs.data.chapter.contract_pool[0]

## Beats the chapter's elites at their thresholds and then the boss.
func clear_chapter(honest := false) -> void:
	var run := runs.data
	var chapter := run.chapter
	for elite in run.lieutenants:
		if elite.id in run.defeated_lieutenant_ids:
			continue
		if honest:
			while run.regular_bounty_wins < elite.enemy.required_bounty_wins:
				check(not run.can_hunt(elite), "%s elite locked before its bounties" % elite.id)
				await fight(regular(), true)
		else:
			run.regular_bounty_wins = maxi(run.regular_bounty_wins, elite.enemy.required_bounty_wins)
		check(run.can_hunt(elite), "%s elite unlocks after %d bounties" % [elite.id, elite.enemy.required_bounty_wins])
		check(not run.can_hunt(chapter.gang_leader), "%s boss locked while an elite stands" % chapter.id)
		await fight(elite, true)
	check(run.can_hunt(chapter.gang_leader), "%s boss unlocked" % chapter.id)
	await fight(chapter.gang_leader, true)

func snapshot_enemies() -> void:
	for chapter in runs.campaign.chapters:
		var contracts: Array[BountyData] = chapter.contract_pool + chapter.lieutenant_pool
		contracts.append(chapter.gang_leader)
		for contract in contracts:
			var enemy := contract.enemy
			var amounts := []
			for i in enemy.actions.size():
				amounts.append(enemy.amount_at(i))
			enemy_snapshot[enemy] = [enemy.max_hp, enemy.required_bounty_wins, amounts, enemy.action_amount_bonuses.duplicate(), contract.first_stage, contract.last_stage]

func enemies_unchanged() -> bool:
	for chapter in runs.campaign.chapters:
		var contracts: Array[BountyData] = chapter.contract_pool + chapter.lieutenant_pool
		contracts.append(chapter.gang_leader)
		for contract in contracts:
			var enemy := contract.enemy
			var amounts := []
			for i in enemy.actions.size():
				amounts.append(enemy.amount_at(i))
			if enemy_snapshot.get(enemy) != [enemy.max_hp, enemy.required_bounty_wins, amounts, enemy.action_amount_bonuses, contract.first_stage, contract.last_stage]:
				printerr("Changed: %s" % enemy.title)
				return false
	return true

# --- Campaign ----------------------------------------------------------------------------

func campaign_journey() -> void:
	check(hideout().get_node("%StartHunt").text == "New Campaign" and hideout().last_stand_button.disabled, "Fresh menu")
	(hideout().get_node("%StartHunt") as Button).pressed.emit()
	var run := runs.data
	check(run.chapter.id == &"chapter_01" and run.money == 0 and run.hp == run.max_hp, "Chapter 1 with 0 Money and full HP")
	# Chapter 1 played honestly: regular bounties unlock the elite.
	var xp_before := profile().hunter_xp
	await clear_chapter(true)
	run = runs.data
	check(run.chapter.id == &"chapter_02" and run.money > 0, "Chapter 1 cleared with Money earned ($%d)" % run.money)
	check(profile().hunter_xp > xp_before and on_disk().profile.hunter_xp == profile().hunter_xp, "Permanent Hunt XP earned and saved")
	check(&"chapter_01" in profile().first_clear_bonus_chapter_ids, "First-clear bonus recorded")
	check("11" in profile().unlocked_ammunition_ids and "14" in profile().unlocked_ammunition_ids and "fang" in profile().unlocked_trinket_ids, "Clearing Chapter 1 unlocks the status group")
	check(profile().hunter_xp == 145 and profile().hunter_rank == 1, "Chapter 1 pays 145 XP: 2 regulars, elite, boss, first clear")
	# Spend Money at the Gunsmith and the Doctor.
	var shop_town := town()
	shop_town.select_service(TownHub.Service.GUNSMITH)
	var shop := shop_town.services.get_child(0) as Gunsmith
	var offer: AmmunitionOffer
	for candidate in run.shop_stock:
		if not candidate.sold and candidate.price <= run.money and (not offer or candidate.price < offer.price):
			offer = candidate
	check(offer != null, "Something affordable at the Gunsmith")
	if offer:
		var money := run.money
		var pouch := run.pouch.size()
		check(runs.try_buy_ammunition(offer, shop) and not runs.try_buy_ammunition(offer, shop), "Gunsmith sale happens once")
		check(run.money == money - offer.price and run.pouch.size() == pouch + 1, "Gunsmith spends Money")
	run.hp = run.max_hp - 10
	shop_town.select_service(TownHub.Service.DOCTOR)
	var treatment: TreatmentData = Doctor.TREATMENTS[0]
	if run.money < treatment.price:
		runs.earn_money(treatment.price)
	var cash := run.money
	check(runs.try_buy_treatment(treatment, shop_town) and run.hp > run.max_hp - 10 and run.money == cash - treatment.price, "Doctor heals for Money")
	shop_town.select_service(TownHub.Service.BOARD)
	await clear_chapter()
	check("wild_card" in profile().unlocked_trick_ids, "Chapter 1 unlock: Wild Chamber")
	await clear_chapter()
	check(runs.data.chapter.id == &"chapter_04" and "last_stand" in profile().unlock_flags and "last_stand" in on_disk().profile.unlock_flags, "Completing Chapter 3 unlocks Last Stand")
	# Switch modes from the Chapter 4 town and back.
	run = runs.data
	await fight(regular(), true)
	var campaign_state := [run.money, run.hp, run.pouch.size(), run.contracts_completed, profile().hunter_xp]
	runs.return_to_menu(town())
	check(not hideout().last_stand_button.disabled, "Last Stand enabled in the menu")
	hideout().last_stand_button.pressed.emit()
	check(runs.active_mode == Mode.LAST_STAND and runs.data.money == 0, "Last Stand starts separately")
	await fight(regular(), true)
	runs.return_to_menu(town())
	(hideout().get_node("%StartHunt") as Button).pressed.emit()
	run = runs.data
	check(run.chapter.id == &"chapter_04" and [run.money, run.hp, run.pouch.size(), run.contracts_completed] == campaign_state.slice(0, 4), "Campaign preserved across the mode switch")
	# Retry from the checkpoint: no repeated XP or unlocks.
	await fight(regular(), true)
	var xp_paid := profile().hunter_xp
	var unlocks := [profile().unlocked_ammunition_ids.duplicate(), profile().unlocked_trinket_ids.duplicate(), profile().unlocked_trick_ids.duplicate(), profile().unlocked_revolver_ids.duplicate()]
	var bonuses := profile().first_clear_bonus_chapter_ids.duplicate()
	var entry := on_disk().campaign.chapter_checkpoint
	await fight(regular(), false)
	check(runs.current is RunResult, "Defeat in Chapter 4")
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	run = runs.data
	check(run.chapter.id == &"chapter_04" and run.contracts_completed == entry.completed_ids.size() and run.money == int(entry.money) and profile().hunter_xp == xp_paid, "Retry restores the Chapter 4 checkpoint, XP kept")
	await fight(regular(), true)
	await fight(regular(), true)
	check(profile().hunter_xp == xp_paid, "Replayed checkpoint encounters pay no XP")
	# A retry rolls new rewards, so it may discover something new, but never repeats one.
	var now := [profile().unlocked_ammunition_ids, profile().unlocked_trinket_ids, profile().unlocked_trick_ids, profile().unlocked_revolver_ids]
	for i in now.size():
		var unique := {}
		for id: String in now[i]:
			unique[id] = true
		check(unique.size() == now[i].size() and unique.has_all(Array(unlocks[i])), "No duplicate permanent rewards on retry (%d)" % i)
	check(now[2] == unlocks[2] and profile().first_clear_bonus_chapter_ids == bonuses, "Tricks and first-clear bonuses are not paid again")
	# Restart the application mid-chapter.
	await relaunch()
	(hideout().get_node("%StartHunt") as Button).pressed.emit()
	check(runs.data.chapter.id == &"chapter_04" and profile().hunter_xp == xp_paid, "Restart continues the Campaign")
	await clear_chapter()
	await clear_chapter()
	await clear_chapter()
	var result := runs.current as RunResult
	check(result and result.get_node("%Subtitle").text == "CAMPAIGN COMPLETE", "Chapter 6 completes the Campaign")
	check(profile().campaign_victories == 1 and profile().completed_chapter_ids.size() == 6 and profile().first_clear_bonus_chapter_ids.size() == 6, "Victory and six first clears recorded once")
	var claimed := runs.campaign.data.campaign.xp_claimed_encounters
	check(claimed.is_empty(), "Claims reset for the next Campaign")
	# Replay keeps the profile.
	var xp_after := profile().hunter_xp
	var rank := profile().hunter_rank
	(result.get_node("%Retry") as Button).pressed.emit()
	run = runs.data
	check(run.chapter.id == &"chapter_01" and run.money == 0 and run.owned_trinkets.is_empty() and profile().hunter_xp == xp_after and profile().hunter_rank == rank, "Replay from Chapter 1 keeps Hunt XP and rank")
	await clear_chapter()
	check(profile().first_clear_bonus_chapter_ids.count(&"chapter_01") == 1 and profile().hunter_xp == xp_after + PROGRESSION.victory_xp(EnemyDefinition.Tier.ELITE) + PROGRESSION.victory_xp(EnemyDefinition.Tier.BOSS), "Replay pays encounter XP but no second first-clear bonus")
	runs.return_to_menu(town())

# --- Last Stand -------------------------------------------------------------------------

func stand_step(won := true) -> E:
	var run := runs.data
	var step := run.stand.next_step(run)
	var contract: BountyData
	match step:
		E.REGULAR: contract = runs.offered[0]
		E.ELITE: contract = run.lieutenants[run.defeated_lieutenant_ids.size()]
		E.BOSS: contract = run.chapter.gang_leader
	var before := profile().hunter_xp
	var cycle := run.stand.cycle
	await fight(contract, won)
	if won:
		var tier := EnemyDefinition.Tier.BOSS if step == E.BOSS else (EnemyDefinition.Tier.ELITE if step == E.ELITE else EnemyDefinition.Tier.NORMAL)
		check(profile().hunter_xp - before == PROGRESSION.last_stand_victory_xp(tier, cycle), "Cycle %d %s XP" % [cycle, E.keys()[step]])
	return step

func last_stand_journey() -> void:
	var start_xp := profile().hunter_xp
	hideout().last_stand_button.pressed.emit()
	# The earlier short Last Stand is still suspended: resume it, then die to end it.
	check(runs.data.stand.stat("encounters_cleared") == 1, "Earlier Last Stand resumes")
	await stand_step(false)
	check(on_disk().last_stand == null and profile().last_stand_runs == 1, "Death ends that run")
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	var run := runs.data
	var loadout := StartingLoadout.new(profile(), runs.campaign.current_rank(), runs.campaign.data.campaign.starting_loadout)
	check(run.money == 0 and run.pouch == loadout.pouch and run.owned_trinkets.is_empty() and run.hp == run.max_hp, "Fresh Last Stand: 0 Money, starting loadout")
	check(Array(run.eligible_ammunition_ids).all(func(id: String) -> bool: return id in profile().unlocked_ammunition_ids), "Only unlocked ammunition eligible")
	# Three full cycles with scaling checks.
	for cycle in [1, 2, 3]:
		for elite in run.lieutenants + [run.chapter.gang_leader]:
			check(elite.enemy.max_hp == roundi(elite.enemy.base_definition.max_hp * STAND.hp_multiplier(cycle)), "Cycle %d HP scaling (%s)" % [cycle, elite.id])
		for i in STAND.cycle.size():
			var trinkets := run.owned_trinkets.size()
			var step := await stand_step()
			if step != E.REGULAR and run.owned_trinkets.size() > trinkets:
				check(String(run.owned_trinkets.back()) in profile().unlocked_trinket_ids, "Trinket reward is unlocked")
			if cycle == 2 and i == 4:
				# Suspend in town and restart the application.
				var state := [run.money, run.hp, run.pouch.size(), run.stand.cycle, run.regular_bounty_wins, profile().hunter_xp]
				runs.return_to_menu(town())
				await relaunch()
				hideout().last_stand_button.pressed.emit()
				run = runs.data
				check([run.money, run.hp, run.pouch.size(), run.stand.cycle, run.regular_bounty_wins, profile().hunter_xp] == state, "Suspend and restart resume the Last Stand exactly")
		check(run.stand.cycle == cycle + 1, "Cycle %d complete" % cycle)
	var stats := run.stand.summary()
	check(stats.encounters_cleared == 27 and stats.bosses_defeated == 3 and stats.elites_defeated == 6, "Statistics after three cycles: %s" % stats)
	# Die and end the run.
	var xp := profile().hunter_xp
	var rank := profile().hunter_rank
	var unlocks := profile().unlocked_ammunition_ids.duplicate()
	await stand_step(false)
	var disk := on_disk()
	check(disk.last_stand == null and runs.load_mode(Mode.LAST_STAND) == ERR_DOES_NOT_EXIST, "Death ends the run permanently")
	check(disk.profile.hunter_xp == xp and disk.profile.hunter_rank == rank and disk.profile.unlocked_ammunition_ids == unlocks, "Hunt XP, rank and unlocks kept")
	check(disk.profile.last_stand_personal_best == 27 and disk.profile.last_stand_best_cycle == 4 and disk.profile.last_stand_runs == 2, "Personal best saved")
	check(xp - start_xp > 0 and int(disk.profile.last_stand_last_run.hunt_xp_earned) > 0, "Last Stand Hunt XP recorded")
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	run = runs.data
	check(run.stand.cycle == 1 and run.money == 0 and run.stand.stat("encounters_cleared") == 0 and run.owned_trinkets.is_empty(), "Another fresh run")
	await relaunch()
	check(profile().last_stand_personal_best == 27 and hideout().last_stand_button.text == "Resume Last Stand", "Everything survives a restart")
