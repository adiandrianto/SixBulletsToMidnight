extends Node

## Last Stand endless mode. Scene-launched (tests/last_stand.tscn) so autoloads exist.

const E := LastStandConfig.Encounter
const Mode := CampaignData.GameMode
const CONFIG := preload("res://run/last_stand/last_stand_config.tres")
const PROGRESSION := preload("res://campaign/hunt_progression.tres")

var fixture := CampaignFixture.new()
var failures := 0
var checks := 0
var last_volley := 0
var fought: Array[String] = []
var offered_rounds := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	config_and_scaling()
	if BuildConfig.allows_last_stand():
		await unlock_requirement()
		await cycles_rewards_and_resume()
	else:
		await disabled_access()
	fixture.clean()
	print("Last Stand: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

# --- Helpers ---------------------------------------------------------------------------

func seed_save(setup: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	for file in DirAccess.get_files_at(fixture.directory):
		DirAccess.remove_absolute(fixture.directory.path_join(file))
	var saved := CampaignData.new()
	setup.call(saved.profile)
	check(SaveManager.new(fixture.path).save_campaign(saved) == OK, "Seed save")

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

## Fights the next encounter of the cycle and returns its type.
func play_step(runs: RunManager, won := true) -> E:
	var run := runs.data
	runs.play_story = true
	var stand := run.stand
	var step := stand.next_step(run)
	var contract: BountyData
	match step:
		E.REGULAR:
			check(runs.offered.size() >= 2, "Regular step offers a choice (%d)" % runs.offered.size())
			var town := runs.current as TownHub
			var board := town.services.get_child(0) as BountyBoard
			board.preview(run.lieutenants[0])
			if run.defeated_lieutenant_ids.is_empty():
				check(board.card.get_node("%Status").text == "Encounter %d" % (stand.elite_position(0) + 1), "Elite preview shows its scheduled encounter")
			for elite in run.lieutenants:
				check(not run.can_hunt(elite), "Elites wait for their place in the cycle")
			check(not run.can_hunt(run.chapter.gang_leader), "The Boss waits for the end of the cycle")
			contract = runs.offered[0]
		E.ELITE:
			check(runs.offered.is_empty(), "Elite step is mandatory: no regular offers")
			contract = run.lieutenants[run.defeated_lieutenant_ids.size()]
			check(run.can_hunt(contract), "The due Elite can be hunted")
			check(not run.chapter.contract_pool.any(func(c: BountyData) -> bool: return run.can_hunt(c)), "No regular bounty while an Elite is due")
			check(not run.can_hunt(run.chapter.gang_leader) and run.lieutenants.all(func(c: BountyData) -> bool: return c == contract or not run.can_hunt(c)), "Only the due Elite")
		E.BOSS:
			check(runs.offered.is_empty(), "Boss step is mandatory")
			contract = run.chapter.gang_leader
			check(run.can_hunt(contract), "The Boss can be hunted")
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	check(combat != null, "Fight opens for %s" % contract.id)
	if not combat:
		return step
	last_volley = combat.duel.shots_this_turn()
	fought.append(String(contract.enemy.get_id()))
	combat.combat_finished.emit(won, 20 if won else 0, combat.duel.pouch)
	await get_tree().process_frame
	return step

func claim(runs: RunManager, pick := 0) -> Array[BulletDefinition]:
	var options: Array[BulletDefinition] = []
	var screen := runs.current as RewardScreen
	check(screen != null, "Reward screen after a Last Stand victory")
	if screen:
		var cards := screen.get_node("%Cards")
		for card in cards.get_children():
			options.append(card.bullet)
		offered_rounds += options.size()
		screen.choice_requested.emit(pick if options.size() > pick else AmmunitionRewards.SKIP)
	return options

# --- Suites -----------------------------------------------------------------------------

func config_and_scaling() -> void:
	check(CONFIG.problems().is_empty(), "Config is valid: %s" % "; ".join(CONFIG.problems()))
	check(CONFIG.cycle == [E.REGULAR, E.REGULAR, E.REGULAR, E.ELITE, E.REGULAR, E.REGULAR, E.REGULAR, E.ELITE, E.BOSS], "Initial cycle")
	check(CONFIG.elite_thresholds() == PackedInt32Array([3, 6]) and CONFIG.regular_count() == 6, "Elites after 3 and 6 regulars")
	for cycle in range(1, 8):
		check(is_equal_approx(PROGRESSION.last_stand_multiplier(cycle), [1.0, 1.25, 1.5, 1.75, 2.0, 2.0, 2.0][cycle - 1]), "XP multiplier for cycle %d" % cycle)
	check(PROGRESSION.last_stand_victory_xp(EnemyDefinition.Tier.BOSS, 2) == 63 and PROGRESSION.last_stand_victory_xp(EnemyDefinition.Tier.NORMAL, 9) == 20, "Cycle XP")
	var slot := LastStandState.new()
	var stand := LastStandRun.new(CONFIG, slot)
	var ch5: ChapterData = CONFIG.chapters[4]
	var jammer := ch5.contract_pool.filter(func(c: BountyData) -> bool: return LastStandRun.uses_jam(c.enemy))
	var base: EnemyDefinition = (jammer[0] as BountyData).enemy if not jammer.is_empty() else ch5.gang_leader.enemy
	var hp := base.max_hp
	var amounts := []
	for i in base.actions.size():
		amounts.append(base.amount_at(i))
	stand.cycle = 1
	var first := stand.scaled_enemy(base)
	check(first.max_hp == hp and first.action_amount_bonuses.all(func(b: int) -> bool: return b == 0), "Cycle 1 is unscaled")
	stand.cycle = 3
	var third := stand.scaled_enemy(base)
	check(third.max_hp == roundi(hp * 1.2) and third.get_id() == base.get_id(), "Cycle 3 HP +20%, same enemy ID")
	stand.cycle = 20
	var late := stand.scaled_enemy(base)
	check(late.max_hp == roundi(hp * CONFIG.hp_multiplier_cap), "HP growth is capped (no damage sponges)")
	for i in base.actions.size():
		var types := base.actions[i].options.map(func(o: EnemyAction) -> int: return o.action_type)
		var bonus := late.action_amount_bonuses[i]
		if EnemyAction.Type.JAM in types or EnemyAction.Type.HEAL in types:
			check(bonus == 0, "Jam and Heal amounts never scale (slot %d)" % i)
		elif types.all(func(t: int) -> bool: return t in [EnemyAction.Type.ATTACK, EnemyAction.Type.COUNTER]):
			check(bonus == CONFIG.attack_bonus_cap, "Attack bonus capped (slot %d)" % i)
	check(base.max_hp == hp and base.action_amount_bonuses.is_empty() and range(base.actions.size()).all(func(i: int) -> bool: return base.amount_at(i) == amounts[i]), "Base enemy resource unchanged")
	# Gradual introduction.
	stand.cycle = 1
	var early := stand.base_contracts(E.REGULAR).map(func(c: BountyData) -> String: return c.id)
	stand.cycle = 3
	var full := stand.base_contracts(E.REGULAR).map(func(c: BountyData) -> String: return c.id)
	check(early.size() < full.size() and early.all(func(id: String) -> bool: return id in full), "Later cycles add enemies from later chapters")
	# Repetition and Jam chains in regular offers.
	stand.cycle = 3
	var pool: Array[BountyData] = []
	pool.assign(stand.base_contracts(E.REGULAR))
	var plain := pool.filter(func(c: BountyData) -> bool: return not LastStandRun.uses_jam(c.enemy))
	var jam_pool := pool.filter(func(c: BountyData) -> bool: return LastStandRun.uses_jam(c.enemy))
	stand.recent = PackedStringArray([String(plain[0].enemy.get_id()), String(plain[1].enemy.get_id())])
	var offers := stand.filter_offers(pool)
	check(not offers.any(func(c: BountyData) -> bool: return String(c.enemy.get_id()) in stand.recent), "Recent enemies are not offered again")
	if not jam_pool.is_empty():
		stand.recent = PackedStringArray([String(jam_pool[0].enemy.get_id())])
		check(not stand.filter_offers(pool).any(func(c: BountyData) -> bool: return LastStandRun.uses_jam(c.enemy)), "No Jam bounty straight after a Jam encounter")
	stand.recent = PackedStringArray()
	check(not stand.base_contracts(E.BOSS).any(func(c: BountyData) -> bool: return c.enemy.next_phase != null), "Multi-phase bosses left out")
	for i in 30:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		stand.cycle = 3
		stand.plan_cycle(rng)
		var milestones := stand.base_contracts(E.ELITE) + stand.base_contracts(E.BOSS)
		var jams := 0
		for id in Array(stand.elite_ids) + [stand.boss_id]:
			for c in milestones:
				if String(c.id) == id and LastStandRun.uses_jam(c.enemy):
					jams += 1
					break
		check(jams <= CONFIG.max_jam_milestones_per_cycle and stand.elite_ids.size() == 2 and not stand.boss_id.is_empty(), "Cycle plan: two Elites, a Boss, at most one Jam milestone")

func disabled_access() -> void:
	seed_save(func(p: HunterProfile) -> void:
		p.completed_chapter_ids.append("chapter_03")
		p.unlock_flags.append("last_stand"))
	var saved := on_disk()
	saved.last_stand = LastStandState.new()
	saved.last_stand.money = 37
	check(SaveManager.new(fixture.path).save_campaign(saved) == OK, "Seed suspended run")
	var runs := launch()
	var hideout := runs.current as HuntersHideout
	check(not hideout.last_stand_button.visible and hideout.last_stand_button.disabled, "Hidden even after unlock")
	check(runs.start_mode(Mode.LAST_STAND) == ERR_UNAUTHORIZED, "Cannot start Last Stand")
	check(runs.load_mode(Mode.LAST_STAND) == ERR_UNAUTHORIZED, "Cannot resume Last Stand")
	hideout.last_stand_button.pressed.emit()
	check(runs.current == hideout and runs.data == null, "Menu signal cannot bypass the switch")
	check(runs.new_campaign() == OK, "Campaign is still available")
	var slot := on_disk().last_stand
	check(slot != null and slot.money == 37, "Campaign preserves suspended Last Stand")
	await close(runs)


func unlock_requirement() -> void:
	seed_save(func(_p: HunterProfile) -> void: pass)
	var runs := launch()
	check(runs.start_last_stand() == ERR_UNAUTHORIZED and (runs.current as HuntersHideout).last_stand_button.disabled, "Last Stand locked before Chapter 3")
	await close(runs)
	seed_save(func(p: HunterProfile) -> void:
		p.unlocked_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03", "chapter_04"])
		p.completed_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03"]))
	runs = launch()
	var hideout := runs.current as HuntersHideout
	check("last_stand" in runs.campaign.data.profile.unlock_flags and hideout.last_stand_button.visible and hideout.last_stand_button.text == "Last Stand", "Completing Chapter 3 unlocks Last Stand")
	await close(runs)

func cycles_rewards_and_resume() -> void:
	seed_save(func(p: HunterProfile) -> void:
		p.hunter_xp = 140
		p.unlock_flags.append("last_stand")
		p.completed_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03"]))
	var runs := launch()
	var career := runs.campaign
	# A Campaign in progress, with Money and a trinket.
	check(runs.new_campaign() == OK, "Campaign starts")
	runs.earn_money(33)
	runs.data.owned_trinkets.append(&"flask")
	runs.checkpoint()
	var campaign_before := on_disk().campaign
	runs.return_to_menu(runs.current)
	(runs.current as HuntersHideout).last_stand_button.pressed.emit()
	var run := runs.data
	var stand := run.stand
	var loadout := StartingLoadout.new(career.data.profile, career.current_rank(), career.data.campaign.starting_loadout)
	check(runs.active_mode == Mode.LAST_STAND and run.money == 0 and run.hp == run.max_hp and run.pouch == loadout.pouch and run.owned_trinkets.is_empty(), "Fresh start: 0 Money, full HP, starting loadout, no Campaign inventory")
	check(on_disk().campaign.checkpoint == campaign_before.checkpoint and on_disk().campaign.chapter_checkpoint == campaign_before.chapter_checkpoint, "Last Stand leaves Campaign checkpoints alone")
	check(Array(run.eligible_ammunition_ids).all(func(id: String) -> bool: return id in career.data.profile.unlocked_ammunition_ids), "Only unlocked ammunition is eligible")
	check(run.chapter.town_name.ends_with("Cycle 1") and stand.cycle == 1, "Cycle 1")
	var xp_start := xp(runs)
	var expected_xp := 0
	var trinkets_before := 0
	# Two complete cycles.
	for cycle in [1, 2]:
		var base_hp := {}
		for contract in run.lieutenants + [run.chapter.gang_leader]:
			base_hp[contract.id] = contract.enemy.base_definition.max_hp
		for elite in run.lieutenants:
			check(elite.enemy.max_hp == roundi(base_hp[elite.id] * CONFIG.hp_multiplier(cycle)), "Cycle %d elite HP scaled" % cycle)
		for i in CONFIG.cycle.size():
			var before_xp := xp(runs)
			var before_money := run.money
			var due := stand.next_step(run)
			var payout := run.contract_reward(run.chapter.gang_leader if due == E.BOSS else (run.lieutenants[run.defeated_lieutenant_ids.size()] if due == E.ELITE else runs.offered[0]))
			trinkets_before = run.owned_trinkets.size()
			var step := await play_step(runs)
			check(step == CONFIG.cycle[i], "Cycle %d step %d is %s" % [cycle, i + 1, E.keys()[CONFIG.cycle[i]]])
			check(last_volley == 3, "Three-shot volleys")
			var tier := EnemyDefinition.Tier.BOSS if step == E.BOSS else (EnemyDefinition.Tier.ELITE if step == E.ELITE else EnemyDefinition.Tier.NORMAL)
			var gained := PROGRESSION.last_stand_victory_xp(tier, cycle)
			expected_xp += gained
			check(xp(runs) - before_xp == gained, "Cycle %d %s pays %d XP" % [cycle, E.keys()[step], gained])
			check(run.money >= before_money + payout, "Victory pays Money")
			if step != E.REGULAR:
				check(run.owned_trinkets.size() == trinkets_before + 1, "%s pays a trinket" % E.keys()[step])
				check(String(run.owned_trinkets.back()) in career.data.profile.unlocked_trinket_ids, "Only unlocked trinkets are awarded")
			var options := claim(runs)
			check(options.all(func(b: BulletDefinition) -> bool: return str(b.id) in career.data.profile.unlocked_ammunition_ids), "Only unlocked rounds are offered")
			if i == 4:
				# Doctor and Gunsmith between encounters.
				var town := runs.current as TownHub
				for service in [TownHub.Service.DOCTOR, TownHub.Service.GUNSMITH]:
					town.select_service(service)
					check(town.services.get_child_count() == 1, "Town service %d opens" % service)
				for offer in run.shop_stock:
					check(str(offer.bullet.id) in career.data.profile.unlocked_ammunition_ids, "Gunsmith sells unlocked rounds")
				town.select_service(TownHub.Service.BOARD)
		check(stand.cycle == cycle + 1 and runs.current is TownHub and run.chapter.town_name.ends_with("Cycle %d" % (cycle + 1)), "Boss reward leads to cycle %d" % (cycle + 1))
	check(offered_rounds >= 30, "Rewards offered rounds (%d)" % offered_rounds)
	for i in range(1, fought.size()):
		check(fought[i] != fought[i - 1], "No enemy twice in a row (%s)" % fought[i])
	var stats := stand.summary()
	check(stats.encounters_cleared == 18 and stats.elites_defeated == 4 and stats.bosses_defeated == 2 and stats.cycles_completed == 2, "Statistics after two cycles: %s" % stats)
	check(xp(runs) - xp_start == expected_xp and stats.hunt_xp_earned == expected_xp, "Hunt XP earned tracked")
	check("wild_card" in career.data.profile.unlocked_trick_ids, "Rank unlock earned in Last Stand")
	# Suspend in town, switch modes, resume.
	await play_step(runs)
	claim(runs)
	var snapshot := {"money": run.money, "hp": run.hp, "pouch": run.pouch.size(), "trinkets": run.owned_trinkets.duplicate(),
		"wins": run.regular_bounty_wins, "offers": runs.offered.map(func(c: BountyData) -> String: return c.id), "cycle": stand.cycle,
		"elites": stand.elite_ids, "boss": stand.boss_id, "stats": stand.summary(), "xp": xp(runs)}
	runs.return_to_menu(runs.current)
	check(runs.current is HuntersHideout and (runs.current as HuntersHideout).last_stand_button.text == "Resume Last Stand" and "Cycle 3" in (runs.current as HuntersHideout).last_stand_button.tooltip_text, "Suspended Last Stand offers Continue")
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == 33 and &"flask" in runs.data.owned_trinkets, "Campaign resumes with its own Money and inventory")
	await close(runs)
	runs = launch()
	career = runs.campaign
	(runs.current as HuntersHideout).last_stand_button.pressed.emit()
	run = runs.data
	stand = run.stand
	check(run and stand and stand.cycle == snapshot.cycle and run.money == snapshot.money and run.hp == snapshot.hp and run.pouch.size() == snapshot.pouch and run.owned_trinkets == snapshot.trinkets, "Resume restores cycle, Money, HP and inventory")
	check(run.regular_bounty_wins == snapshot.wins and runs.offered.map(func(c: BountyData) -> String: return c.id) == snapshot.offers and stand.elite_ids == snapshot.elites and stand.boss_id == snapshot.boss, "Resume restores the cycle plan and offers")
	check(stand.summary() == snapshot.stats and xp(runs) == snapshot.xp, "Resume keeps statistics and pays nothing")
	# Suspend in a fight, and with a reward pending: each victory pays once.
	var offer: BountyData = runs.offered[0]
	runs.current.contract_selected.emit(offer)
	await close(runs)
	runs = launch()
	(runs.current as HuntersHideout).last_stand_button.pressed.emit()
	check(runs.current is CombatScreen and runs.data.active_contract.id == offer.id and xp(runs) == snapshot.xp, "Resume returns to the interrupted fight")
	(runs.current as CombatScreen).combat_finished.emit(true, 15, (runs.current as CombatScreen).duel.pouch)
	await get_tree().process_frame
	var paid := xp(runs)
	check(paid == snapshot.xp + PROGRESSION.last_stand_victory_xp(EnemyDefinition.Tier.NORMAL, 3), "Resumed fight pays cycle 3 XP")
	await close(runs)
	runs = launch()
	(runs.current as HuntersHideout).last_stand_button.pressed.emit()
	check(runs.current is RewardScreen and xp(runs) == paid, "Pending reward resumes without paying again")
	claim(runs)
	check(xp(runs) == paid and runs.data.stand.stat("encounters_cleared") == 20, "Claiming the resumed reward pays nothing more")
	# Defeat ends the run for good.
	run = runs.data
	var cleared := run.stand.stat("encounters_cleared")
	var unlocks := runs.campaign.data.profile.unlocked_trick_ids.duplicate()
	var xp_before_defeat := xp(runs)
	await play_step(runs, false)
	var result := runs.current as RunResult
	check(result != null and result.get_node("%Subtitle").text == "- LAST STAND OVER -" and result.get_node("%Retry").text == "Hunt Again", "Defeat shows the Last Stand summary")
	var disk := on_disk()
	check(disk.last_stand == null and runs.load_mode(Mode.LAST_STAND) == ERR_DOES_NOT_EXIST, "Defeat ends the run: no retry")
	check(disk.profile.last_stand_runs == 1 and disk.profile.last_stand_personal_best == cleared and disk.profile.last_stand_best_cycle == 3, "Personal bests saved")
	check(int(disk.profile.last_stand_last_run.encounters_cleared) == cleared and int(disk.profile.last_stand_last_run.bosses_defeated) == 2 and int(disk.profile.last_stand_last_run.hunt_xp_earned) > 0, "Run statistics saved")
	check(disk.profile.hunter_xp == xp_before_defeat and disk.profile.unlocked_trick_ids == unlocks, "Hunt XP and unlocks kept")
	check(disk.campaign.checkpoint == campaign_before.checkpoint, "Campaign untouched by the Last Stand")
	(result.get_node("%Retry") as Button).pressed.emit()
	run = runs.data
	check(run and run.stand and run.stand.cycle == 1 and run.money == 0 and run.owned_trinkets.is_empty() and run.stand.stat("encounters_cleared") == 0, "New Last Stand starts clean")
	await close(runs)
