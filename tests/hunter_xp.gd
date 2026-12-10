extends Node

## Hunt XP and Hunt Rank: shared Campaign / Last Stand progression.
## Scene-launched (tests/hunter_xp.tscn) so autoloads exist.

const PROGRESSION := preload("res://campaign/hunt_progression.tres")
const CHAPTER_1 := preload("res://campaign/chapters/chapter_01.tres")

var fixture := CampaignFixture.new()
var failures := 0
var checks := 0
var xp_events: Array = []
var promotions: Array = []

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	data_rules()
	await rank_never_decreases()
	await campaign_rewards()
	await rank_never_gates_campaign()
	await last_stand_rewards()
	await legacy_saves()
	fixture.clean()
	print("Hunter XP: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

# --- Helpers -------------------------------------------------------------------------

func launch() -> RunManager:
	var game := fixture.game()
	get_tree().root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	xp_events.clear()
	promotions.clear()
	runs.campaign.hunt_xp_changed.connect(func(total: int, gained: int, source: String) -> void:
		xp_events.append([total, gained, source]))
	runs.campaign.hunt_rank_increased.connect(func(before: HunterRankData, after: HunterRankData) -> void:
		promotions.append([before.id if before else &"", after.id]))
	return runs

func close(runs: RunManager) -> void:
	runs.get_parent().free()
	await get_tree().process_frame

func seed_save(profile_setup: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	for file in DirAccess.get_files_at(fixture.directory):
		DirAccess.remove_absolute(fixture.directory.path_join(file))
	var saved := CampaignData.new()
	profile_setup.call(saved.profile)
	check(SaveManager.new(fixture.path).save_campaign(saved) == OK, "Seed save")

func on_disk() -> CampaignData:
	return SaveManager.new(fixture.path).load_campaign()

func fight(runs: RunManager, contract: BountyData, won: bool) -> void:
	if contract != runs.data.chapter.gang_leader and contract not in runs.data.lieutenants:
		runs.data.current_offers.assign([contract])
	runs.data.offer_objectives.clear()
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	check(combat != null, "%s fight opens" % contract.id)
	if not combat:
		return
	# A double resolution must still pay once.
	combat.combat_finished.emit(won, 8 if won else 0, combat.duel.pouch)
	combat.combat_finished.emit(won, 8 if won else 0, combat.duel.pouch)
	await get_tree().process_frame

func skip_reward(runs: RunManager) -> void:
	if runs.current is RewardScreen:
		(runs.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)

func xp(runs: RunManager) -> int:
	return runs.campaign.data.profile.hunter_xp

func regular_contract(runs: RunManager) -> BountyData:
	for contract in runs.data.chapter.contract_pool:
		if contract.contract_type == BountyData.ContractType.REGULAR and contract not in runs.data.lieutenants:
			return contract
	return null

# --- Rules -----------------------------------------------------------------------------

func data_rules() -> void:
	check(PROGRESSION.problem().is_empty(), "Shipped progression is valid: %s" % PROGRESSION.problem())
	var ranks := PROGRESSION.sorted_ranks()
	var expected := [[&"drifter", "Drifter", 0], [&"bounty_hunter", "Bounty Hunter", 150], [&"gunslinger", "Gunslinger", 400],
		[&"deadeye", "Deadeye", 800], [&"legend", "Legend", 1500], [&"deathless", "Deathless", 2500]]
	check(ranks.size() == expected.size(), "Six Hunt Ranks")
	for i in mini(ranks.size(), expected.size()):
		check(ranks[i].id == expected[i][0] and ranks[i].display_name == expected[i][1] and ranks[i].xp_threshold == expected[i][2], "Rank %d is %s at %d" % [i + 1, expected[i][1], expected[i][2]])
		check(PROGRESSION.rank_number(expected[i][2]) == i + 1, "Exactly at %d" % expected[i][2])
		if i > 0:
			check(PROGRESSION.rank_number(expected[i][2] - 1) == i, "Just below %d" % expected[i][2])
	check(PROGRESSION.rank_number(GameLimits.MAX_SAFE_INT) == 6, "Max XP is Deathless")
	var T := EnemyDefinition.Tier
	check(PROGRESSION.victory_xp(T.NORMAL) == 10 and PROGRESSION.victory_xp(T.ELITE) == 25 and PROGRESSION.victory_xp(T.BOSS) == 50, "Victory XP 10 / 25 / 50")
	check(PROGRESSION.chapter_first_clear_xp == 50 and PROGRESSION.defeat_xp == 0, "First clear 50, defeat 0")
	# Data-driven: a tuned copy changes results without touching code.
	var tuned := PROGRESSION.duplicate() as HuntProgressionData
	tuned.elite_victory_xp = 40
	tuned.last_stand_difficulty_multipliers = PackedFloat32Array([1.0, 1.5, 2.0])
	check(tuned.victory_xp(T.ELITE) == 40 and PROGRESSION.victory_xp(T.ELITE) == 25, "Tuned rewards are independent")
	check(tuned.last_stand_victory_xp(T.NORMAL, 1) == 10 and tuned.last_stand_victory_xp(T.BOSS, 2) == 75 and tuned.last_stand_victory_xp(T.ELITE, 3) == 80, "Difficulty multipliers")
	check(tuned.last_stand_victory_xp(T.BOSS, 9) == 100, "Difficulties past the table reuse its last multiplier")
	tuned.last_stand_difficulty_multipliers = PackedFloat32Array()
	check(tuned.last_stand_victory_xp(T.BOSS, 4) == 50, "Empty multiplier table means x1")
	var broken := PROGRESSION.duplicate() as HuntProgressionData
	broken.ranks = [ranks[1]] as Array[HunterRankData]
	check(not broken.problem().is_empty(), "A table that does not start at 0 XP is rejected")
	# Ranks are prestige: no combat stats.
	for property in HunterRankData.new().get_property_list():
		var name := String(property.name).to_lower()
		check(not (name.contains("hp") or name.contains("health") or name.contains("damage") or name.contains("defense") or name.contains("block") or name.contains("armor")), "Hunt Rank has no stat bonus field: %s" % name)

func rank_never_decreases() -> void:
	seed_save(func(profile: HunterProfile) -> void:
		profile.hunter_xp = 170
		profile.hunter_rank = 4)
	var runs := launch()
	check(runs.campaign.current_rank().id == &"deadeye" and on_disk().profile.hunter_rank == 4, "A rank already reached is kept after a threshold rebalance")
	check(runs.campaign.next_rank().id == &"legend", "Next rank follows the kept rank")
	await close(runs)
	seed_save(func(profile: HunterProfile) -> void:
		profile.hunter_xp = 820
		profile.hunter_rank = 1)
	runs = launch()
	check(runs.campaign.current_rank().id == &"deadeye" and on_disk().profile.hunter_rank == 4, "A stale low rank is raised to the XP-derived rank")
	await close(runs)

func campaign_rewards() -> void:
	seed_save(func(profile: HunterProfile) -> void:
		profile.hunter_xp = 140)
	var runs := launch()
	var career := runs.campaign
	check(career.current_rank().id == &"drifter", "Start as Drifter")
	runs.start_run(CHAPTER_1.id)
	check(xp(runs) == 140 and xp_events.is_empty(), "Starting a run pays nothing")
	var regular := regular_contract(runs)
	await fight(runs, regular, true)
	check(xp(runs) == 150, "Regular victory pays 10 once despite a double resolution")
	check(xp_events == [[150, 10, "Regular victory"]], "XP signal carries total, gain and source")
	check(promotions == [[&"drifter", &"bounty_hunter"]], "Reaching 150 promotes to Bounty Hunter once")
	check(runs.current is RewardScreen and on_disk().profile.hunter_xp == 150, "XP is saved with the reward checkpoint")
	career.reward_encounter(runs.data, regular, false)
	check(xp(runs) == 150 and xp_events.size() == 1, "A resolved victory cannot be paid again")
	# Reload while the reward screen is pending: the victory stays paid once.
	await close(runs)
	runs = launch()
	career = runs.campaign
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	check(runs.current is RewardScreen and xp(runs) == 150 and xp_events.is_empty(), "Resuming a reward screen pays nothing")
	skip_reward(runs)
	check(xp(runs) == 150, "Claiming a replayed reward screen pays nothing")
	var elite: BountyData = runs.data.lieutenants[0]
	runs.data.regular_bounty_wins = maxi(runs.data.regular_bounty_wins, elite.enemy.required_bounty_wins)
	await fight(runs, elite, true)
	check(xp(runs) == 175 and xp_events.back() == [175, 25, "Elite victory"], "Elite victory pays 25")
	skip_reward(runs)
	# One large reward crossing several thresholds emits every rank once, in order.
	career.progression = PROGRESSION.duplicate() as HuntProgressionData
	career.progression.boss_victory_xp = 700
	promotions.clear()
	runs.data.defeated_lieutenant_ids.assign(runs.data.lieutenants.map(func(l: BountyData) -> StringName: return l.id))
	runs.data.hunt_stage = runs.data.total_hunt_stages + 1
	await fight(runs, CHAPTER_1.gang_leader, true)
	check(xp(runs) == 925, "Boss victory then first-clear bonus: 175 + 700 + 50")
	check(promotions == [[&"bounty_hunter", &"gunslinger"], [&"gunslinger", &"deadeye"]], "Multiple rank increases from one reward, in order")
	check(xp_events.slice(-2) == [[875, 700, "Boss victory"], [925, 50, "First clear: %s" % CHAPTER_1.display_name]], "Boss and first-clear XP signals")
	check(CHAPTER_1.id in career.data.profile.first_clear_bonus_chapter_ids, "First clear recorded on the profile")
	check(runs.data.xp_breakdown.get("First clear: %s" % CHAPTER_1.display_name) == 50, "First clear itemized in the run")
	check(runs.current is TownHub and runs.data.chapter.id != CHAPTER_1.id, "Run continues into the next chapter")
	check(on_disk().profile.hunter_xp == 925 and CHAPTER_1.id in on_disk().profile.first_clear_bonus_chapter_ids, "Boss XP and bonus saved with the next chapter's checkpoint")
	career.progression = PROGRESSION
	# Replay the completed chapter: encounter XP yes, first-clear bonus no.
	runs.start_chapter(CHAPTER_1)
	check(xp(runs) == 925, "Abandoning a run pays defeat XP 0")
	await fight(runs, regular_contract(runs), true)
	skip_reward(runs)
	check(xp(runs) == 935, "Replay pays encounter XP")
	runs.data.defeated_lieutenant_ids.assign(runs.data.lieutenants.map(func(l: BountyData) -> StringName: return l.id))
	runs.data.hunt_stage = runs.data.total_hunt_stages + 1
	await fight(runs, CHAPTER_1.gang_leader, true)
	check(xp(runs) == 985, "Replayed boss pays 50 and no second first-clear bonus")
	check(not runs.data.xp_breakdown.has("First clear: %s" % CHAPTER_1.display_name), "No first-clear line on replay")
	# Defeat pays nothing.
	var before := xp(runs)
	await fight(runs, regular_contract(runs), false)
	check(runs.current is RunResult and xp(runs) == before and on_disk().profile.hunter_xp == before, "Defeat pays 0 XP")
	await close(runs)
	runs = launch()
	check(xp(runs) == before and runs.campaign.current_rank().id == &"deadeye", "XP and rank survive relaunch")
	await close(runs)

func rank_never_gates_campaign() -> void:
	seed_save(func(_profile: HunterProfile) -> void: pass)
	var runs := launch()
	var career := runs.campaign
	career.progression = PROGRESSION.duplicate() as HuntProgressionData
	career.progression.chapter_first_clear_xp = 0
	for chapter in career.chapters:
		check("rank" not in chapter.get_property_list().map(func(p: Dictionary) -> String: return String(p.name).to_lower()).reduce(func(acc: String, n: String) -> String: return acc + " " + n, ""), "%s has no rank requirement" % chapter.id)
		check(career.data.profile.hunter_rank == 1 and chapter.id in career.data.profile.unlocked_chapter_ids, "%s unlocked at Drifter" % chapter.id)
		check(runs.start_chapter(chapter), "%s starts at Drifter" % chapter.id)
		career.complete_chapter(chapter, runs.data)
	check(career.data.profile.hunter_xp == 0, "Clearing chapters needed no XP")
	runs.abandon_run(false)
	career.progression = PROGRESSION
	await close(runs)

func last_stand_rewards() -> void:
	seed_save(func(profile: HunterProfile) -> void:
		profile.hunter_xp = 100
		profile.unlock_flags.append("last_stand"))
	var runs := launch()
	var career := runs.campaign
	career.progression = PROGRESSION.duplicate() as HuntProgressionData
	career.progression.last_stand_difficulty_multipliers = PackedFloat32Array([1.0, 2.0])
	check(runs.start_mode(CampaignData.GameMode.LAST_STAND) == OK, "Last Stand starts")
	check(runs.win_last_stand_encounter(EnemyDefinition.Tier.NORMAL) == 10 and xp(runs) == 110, "Last Stand difficulty 1 pays base XP")
	runs.last_stand.difficulty = 2
	check(runs.win_last_stand_encounter(EnemyDefinition.Tier.ELITE) == 50 and xp(runs) == 160, "Difficulty 2 doubles Elite XP")
	check(promotions == [[&"drifter", &"bounty_hunter"]], "Last Stand XP raises the shared Hunt Rank")
	check(xp_events.back() == [160, 50, "Last Stand elite victory"], "Last Stand XP signal")
	check(career.reward_last_stand_encounter(runs.last_stand, EnemyDefinition.Tier.BOSS) == -1 and xp(runs) == 160, "A paid Last Stand victory cannot be paid again")
	var disk := on_disk()
	check(disk.profile.hunter_xp == 160 and disk.last_stand.xp_encounters == 2 and disk.last_stand.encounters_completed == 2 and disk.last_stand.hunt_xp_earned == 60, "Last Stand claim and profile XP saved together")
	await close(runs)
	runs = launch()
	check(runs.load_mode(CampaignData.GameMode.LAST_STAND) == OK, "Last Stand resumes")
	check(runs.campaign.reward_last_stand_encounter(runs.last_stand, EnemyDefinition.Tier.BOSS) == -1 and xp(runs) == 160, "Loading a Last Stand save pays nothing")
	# Campaign XP and Last Stand XP share one total.
	runs.campaign.data.profile.unlocked_chapter_ids.append(CHAPTER_1.id)
	runs.start_run(CHAPTER_1.id)
	await fight(runs, regular_contract(runs), true)
	check(xp(runs) == 170, "Campaign adds to the same Hunt XP")
	await close(runs)

func legacy_saves() -> void:
	seed_save(func(profile: HunterProfile) -> void:
		profile.hunter_xp = 300
		profile.hunter_rank = 2
		profile.completed_chapter_ids.append(CHAPTER_1.id))
	var current := on_disk()
	current.last_stand = LastStandState.new()
	current.last_stand.encounters_completed = 3
	current.last_stand.revolver = "peacemaker"
	SaveManager.new(fixture.path).save_campaign(current)
	var fields: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture.path))
	fields.save_version = 8
	fields.profile.erase("first_clear_bonus_chapter_ids")
	fields.last_stand.erase("xp_encounters")
	fields.last_stand.erase("hunt_xp_earned")
	var file := FileAccess.open(fixture.path, FileAccess.WRITE)
	file.store_string(JSON.stringify(fields))
	file.close()
	var loaded := on_disk()
	check(loaded != null and loaded.profile.hunter_xp == 300, "Version 8 save loads")
	check(CHAPTER_1.id in loaded.profile.first_clear_bonus_chapter_ids, "Chapters cleared before the bonus count as paid")
	check(loaded.last_stand.xp_encounters == 3 and loaded.last_stand.hunt_xp_earned == 0, "Old Last Stand victories count as paid")
	var runs := launch()
	check(runs.campaign.reward_last_stand_encounter(runs.campaign.data.last_stand, EnemyDefinition.Tier.BOSS) == -1, "Migration pays no Last Stand XP")
	check(runs.campaign.find_rank(&"deputy").id == &"bounty_hunter" and runs.campaign.find_rank(&"legend").id == &"legend", "Old checkpoint rank IDs resolve")
	await close(runs)
