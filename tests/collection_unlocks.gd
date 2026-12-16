extends Node

## Permanent collectible unlocks, Campaign discovery and reward eligibility.
## Scene-launched (tests/collection_unlocks.tscn) so autoloads exist.

const K := Collection.Kind
var CH1: ChapterData = preload("res://campaign/chapters/chapter_01.tres")
var CH2: ChapterData = preload("res://campaign/chapters/chapter_02.tres")
var CH3: ChapterData = preload("res://campaign/chapters/chapter_03.tres")
var VENOM: BulletDefinition = preload("res://data/bullets/poison.tres")
var FIRE: BulletDefinition = preload("res://data/bullets/burn.tres")
var FORTIFIED: BulletDefinition = preload("res://data/bullets/guard+.tres")
var DEADEYE_ROUND: BulletDefinition = preload("res://data/bullets/attack++.tres")
var STANDARD: BulletDefinition = preload("res://data/bullets/attack.tres")
var FANG: TrinketData = preload("res://trinkets/fang.tres")
var ADVANCED: RewardProfile = preload("res://run/rewards/advanced.tres")

var fixture := CampaignFixture.new()
var failures := 0
var checks := 0
var notices: Array = []

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	await catalogue_and_defaults()
	await rank_and_chapter_gates()
	await campaign_discovery()
	await last_stand_eligibility()
	data_problems()
	fixture.clean()
	print("Collection unlocks: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

# --- Helpers -------------------------------------------------------------------------

func launch() -> RunManager:
	var game := fixture.game()
	get_tree().root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	notices.clear()
	runs.campaign.collectibles_unlocked.connect(func(kind: int, ids: PackedStringArray) -> void: notices.append([kind, ids]))
	return runs

func close(runs: RunManager) -> void:
	runs.get_parent().free()
	await get_tree().process_frame

func seed_save(setup: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	for file in DirAccess.get_files_at(fixture.directory):
		DirAccess.remove_absolute(fixture.directory.path_join(file))
	var saved := CampaignData.new()
	setup.call(saved.profile)
	check(SaveManager.new(fixture.path).save_campaign(saved) == OK, "Seed save")

func on_disk() -> CampaignData:
	return SaveManager.new(fixture.path).load_campaign()

func ids(list: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for item: Resource in list:
		out.append(Collection.id_of(item))
	out.sort()
	return out

func sorted(values: PackedStringArray) -> PackedStringArray:
	var copy := values.duplicate()
	copy.sort()
	return copy

func pool(ammunition: Array[BulletDefinition], trinkets: Array[TrinketData] = []) -> ChapterRewardPool:
	var result := ChapterRewardPool.new()
	result.ammunition = ammunition
	result.trinkets = trinkets
	return result

func regular_contract(runs: RunManager) -> BountyData:
	for contract in runs.data.chapter.contract_pool:
		if contract.contract_type == BountyData.ContractType.REGULAR:
			return contract
	return null

func win(runs: RunManager, contract: BountyData) -> void:
	if contract not in runs.data.lieutenants:
		# Test shortcut: keep regular hunts available past the chapter limit.
		runs.data.regular_bounty_wins = 0
		runs.data.current_offers.assign([contract])
	runs.data.offer_objectives.clear()
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	check(combat != null, "%s fight opens" % contract.id)
	if combat:
		combat.combat_finished.emit(true, 8, combat.duel.pouch)
		await get_tree().process_frame

func count_of(pouch: Array[BulletDefinition], bullet: BulletDefinition) -> int:
	return pouch.count(bullet)

# --- Suites ----------------------------------------------------------------------------

func catalogue_and_defaults() -> void:
	for kind in Collection.KINDS:
		var seen := {}
		for item: Resource in Collection.items(kind):
			var id := Collection.id_of(item)
			check(not id.is_empty() and not seen.has(id), "Stable unique ID for %s" % Collection.title_of(item))
			seen[id] = true
			check(Collection.find(kind, id) == item, "ID %s finds its item" % id)
	seed_save(func(_p: HunterProfile) -> void: pass)
	var runs := launch()
	var query := runs.campaign.collection
	check(sorted(query.unlocked_ids(K.AMMUNITION)) == sorted(PackedStringArray(["1", "2", "4", "6", "8", "10", "19", "20"])), "Default ammunition")
	check(sorted(query.unlocked_ids(K.TRINKET)) == sorted(PackedStringArray(["watch", "tooth", "casing", "resolve", "flask", "badge"])), "Default trinkets")
	check(query.unlocked_ids(K.REVOLVER) == PackedStringArray(["peacemaker"]), "Default revolver")
	check(sorted(query.unlocked_ids(K.TRICK)) == sorted(PackedStringArray(["switcheroo", "quick_load", "chamber_reroll", "speed_loader"])), "Default Tricks")
	check("Complete Chapter 3" in query.requirement_text(K.TRICK, "jam_buster"), "Grease unlocks after Chapter 3: %s" % query.requirement_text(K.TRICK, "jam_buster"))
	check("Complete Chapter 5" in query.requirement_text(K.TRICK, "steady_hand"), "Steady Hand unlocks after Chapter 5: %s" % query.requirement_text(K.TRICK, "steady_hand"))
	check(notices.is_empty(), "Load-time defaults are silent")
	check("horseshoe" not in query.unlocked_ids(K.TRINKET) and query.requirement_text(K.TRINKET, "horseshoe") == "Pending redesign", "Retired trinket never unlocks")
	var venom := query.requirement_text(K.AMMUNITION, "11")
	check("Complete Chapter 1" in venom and "Claim it as a Campaign reward" in venom, "Venom requirement text: %s" % venom)
	check(query.requirement_text(K.AMMUNITION, "1") == "Unlocked", "Unlocked requirement text")
	var quick := query.requirements(K.REVOLVER, "quickdraw")
	check(quick.size() == 1 and quick[0].kind == UnlockCondition.Kind.HUNT_RANK and not quick[0].met and "Gunslinger" in quick[0].text and "Chapter 2" in quick[0].text, "Revolver rank requirement with chapter gate")
	check(query.requirements(K.REVOLVER, "longshot")[0].text.begins_with("Defeat "), "Boss milestone requirement")
	await close(runs)

func rank_and_chapter_gates() -> void:
	# Max Hunt Rank, but only Chapter 1 reached.
	seed_save(func(p: HunterProfile) -> void:
		p.hunter_xp = 2600
		p.hunter_rank = 6)
	var runs := launch()
	var career := runs.campaign
	var query := career.collection
	check(query.is_unlocked(K.TRICK, "wild_card") and query.is_unlocked(K.TRINKET, "spur") and query.is_unlocked(K.TRINKET, "blood_money"), "Ungated rank unlocks apply")
	for gated: Array in [[K.TRICK, "fan_the_hammer"], [K.REVOLVER, "quickdraw"], [K.AMMUNITION, "5"], [K.AMMUNITION, "3"], [K.TRINKET, "cylinder"]]:
		check(not query.is_unlocked(gated[0], gated[1]), "Hunt Rank cannot bypass the chapter gate of %s" % gated[1])
	runs.start_run(CH1.id)
	var pouch_before := runs.data.pouch.duplicate()
	var owned_before := runs.data.owned_trinkets.duplicate()
	notices.clear()
	career.complete_chapter(CH1, runs.data)
	query = career.collection
	for unlocked: Array in [[K.TRICK, "fan_the_hammer"], [K.REVOLVER, "quickdraw"], [K.AMMUNITION, "5"], [K.AMMUNITION, "11"], [K.AMMUNITION, "14"], [K.TRINKET, "fang"]]:
		check(query.is_unlocked(unlocked[0], unlocked[1]), "Reaching Chapter 2 unlocks %s" % unlocked[1])
	check(not query.is_unlocked(K.AMMUNITION, "3") and not query.is_unlocked(K.TRICK, "steady_hand"), "Later chapter gates still hold")
	check(not query.is_unlocked(K.TRICK, "jam_buster"), "Grease waits for Chapter 3")
	var kinds := notices.map(func(n: Array) -> int: return n[0])
	check(kinds.count(K.AMMUNITION) == 1 and kinds.count(K.TRICK) == 1 and kinds.count(K.TRINKET) == 1 and kinds.count(K.REVOLVER) == 1, "Several unlocks at once, one notice per kind")
	var ammo_notice: PackedStringArray = notices[kinds.find(K.AMMUNITION)][1]
	check(sorted(ammo_notice) == sorted(PackedStringArray(["5", "11", "14"])), "Simultaneous ammunition unlocks")
	check(runs.data.pouch == pouch_before and runs.data.owned_trinkets == owned_before, "New unlocks never enter the current inventory")
	check("11" in runs.data.new_ammunition_ids and "quickdraw" in runs.data.new_revolver_ids and "fang" in runs.data.new_trinket_ids, "Run summary lists new unlocks")
	check("11" not in runs.data.eligible_ammunition_ids, "Run eligibility snapshot is unchanged")
	# Idempotent.
	notices.clear()
	var before := career.data.profile.unlocked_ammunition_ids.duplicate()
	check(career.sync_unlocks().is_empty() and career.unlock(K.AMMUNITION, PackedStringArray(["11", "11", "5"])).is_empty(), "Repeat unlocks add nothing")
	check(career.data.profile.unlocked_ammunition_ids == before and notices.is_empty(), "No duplicates and no repeated notices")
	check(career.unlock(K.AMMUNITION, PackedStringArray(["999"])).is_empty() and career.unlock(K.TRINKET, PackedStringArray(["horseshoe"])).is_empty(), "Unknown and retired IDs are ignored")
	await close(runs)

func campaign_discovery() -> void:
	seed_save(func(_p: HunterProfile) -> void: pass)
	var runs := launch()
	var career := runs.campaign
	var query := career.collection
	var snapshot := career.data.profile.unlocked_ammunition_ids.duplicate()
	var ch1 := ids(query.campaign_rewards(K.AMMUNITION, CH1, snapshot))
	check("1" in ch1 and "11" not in ch1 and "14" not in ch1 and "19" not in ch1, "Chapter 1 offers Common, non-status rounds only")
	check("5" not in ch1 and "3" not in ch1, "Chapter 1 never offers rounds gated to later chapters")
	var ch2 := ids(query.campaign_rewards(K.AMMUNITION, CH2, snapshot))
	check("5" in ch2 and "3" not in ch2 and "11" not in ch2, "Chapter 2 pool adds Fortified; status and Deadeye stay out")
	var ch3 := ids(query.campaign_rewards(K.AMMUNITION, CH3, snapshot))
	check("11" in ch3 and "14" in ch3, "Chapter 3 offers locked Poison and Burn rounds for discovery")
	check(ids(query.campaign_rewards(K.TRINKET, CH1, career.data.profile.unlocked_trinket_ids)).has("fang"), "Chapter 1 trinket pool offers locked Snake Fang")
	check("11" not in ids(query.last_stand_ammunition()), "Last Stand never offers locked rounds")
	var original_pool := CH1.reward_pool
	# Discovery mechanics are tested in Chapter 1 with its chapter limits lifted.
	var limits := [CH1.max_ammunition_rarity, CH1.restricted_ammunition_categories]
	CH1.max_ammunition_rarity = BulletDefinition.Rarity.RARE
	CH1.restricted_ammunition_categories = PackedInt32Array()
	runs.start_run(CH1.id)
	var run := runs.data
	# Only locked, out-of-chapter rounds: an empty offer, safely.
	CH1.reward_pool = pool([DEADEYE_ROUND] as Array[BulletDefinition])
	await win(runs, regular_contract(runs))
	check(runs.current is RewardScreen and runs.current.get_node("%Cards").get_child_count() == 0, "Nothing eligible: the reward screen offers no rounds")
	(runs.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)
	# Venom is the only candidate: discover it.
	CH1.reward_pool = pool([VENOM] as Array[BulletDefinition])
	await win(runs, regular_contract(runs))
	check(runs.current is RewardScreen, "Reward screen")
	check(not career.collection.is_unlocked(K.AMMUNITION, "11"), "Being offered does not unlock")
	# Reload while the discovery reward is pending.
	await close(runs)
	runs = launch()
	career = runs.campaign
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	run = runs.data
	check(runs.current is RewardScreen and not career.collection.is_unlocked(K.AMMUNITION, "11"), "Resumed reward is still a discovery")
	var venom_before := count_of(run.pouch, VENOM)
	(runs.current as RewardScreen).choice_requested.emit(0)
	check(career.collection.is_unlocked(K.AMMUNITION, "11"), "Claiming a Discovery reward unlocks it permanently")
	check(count_of(run.pouch, VENOM) == venom_before + 1, "Exactly the claimed copy joins the run")
	check(notices.size() == 1 and notices[0][0] == K.AMMUNITION and notices[0][1] == PackedStringArray(["11"]), "One unlock notice")
	check("11" in on_disk().profile.unlocked_ammunition_ids, "Discovery unlock saved")
	check(not career.collection.is_unlocked(K.AMMUNITION, "14"), "Fire stays locked: only the claimed item unlocks")
	# Claiming it again changes nothing.
	notices.clear()
	await win(runs, regular_contract(runs))
	(runs.current as RewardScreen).choice_requested.emit(0)
	check(notices.is_empty() and career.data.profile.unlocked_ammunition_ids.count("11") == 1, "Second acquisition is idempotent")
	# Skipping a discovery offer does not unlock.
	CH1.reward_pool = pool([FIRE] as Array[BulletDefinition])
	await win(runs, regular_contract(runs))
	(runs.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)
	check(not career.collection.is_unlocked(K.AMMUNITION, "14"), "Skipped discovery stays locked")
	# Lieutenant trinket discovery.
	CH1.reward_pool = pool([STANDARD] as Array[BulletDefinition], [FANG] as Array[TrinketData])
	var elite: BountyData = run.lieutenants[0]
	var elite_profile := elite.reward_profile
	elite.reward_profile = ADVANCED
	run.regular_bounty_wins = elite.enemy.required_bounty_wins
	await win(runs, elite)
	elite.reward_profile = elite_profile
	check(&"fang" in run.owned_trinkets and career.collection.is_unlocked(K.TRINKET, "fang"), "Lieutenant trinket discovery unlocks it")
	check("fang" in on_disk().profile.unlocked_trinket_ids and &"fang" in on_disk().campaign.checkpoint.owned_trinkets.map(func(i: String) -> StringName: return StringName(i)), "Trinket unlock saved with the run that owns it")
	(runs.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)
	# The Gunsmith only sells unlocked items.
	for i in 40:
		runs.refresh_shop_stock()
		if run.shop_trinket:
			check(String(run.shop_trinket.id) in run.eligible_trinket_ids, "Shop trinket is unlocked")
		for offer in run.shop_stock:
			check(str(offer.bullet.id) in run.eligible_ammunition_ids, "Shop round is unlocked")
	CH1.reward_pool = original_pool
	CH1.max_ammunition_rarity = limits[0]
	CH1.restricted_ammunition_categories = limits[1]
	# Replays keep unlocks and snapshot them.
	runs.start_chapter(CH1)
	check("11" in runs.data.eligible_ammunition_ids and "fang" in runs.data.eligible_trinket_ids, "Campaign replay starts with every unlock")
	await close(runs)

func last_stand_eligibility() -> void:
	seed_save(func(p: HunterProfile) -> void:
		p.unlock_flags.append("last_stand"))
	var runs := launch()
	var career := runs.campaign
	check(runs.start_mode(CampaignData.GameMode.LAST_STAND) == OK, "Last Stand starts")
	var unlocked := career.data.profile.unlocked_ammunition_ids
	for i in 60:
		for bullet in runs.last_stand_ammunition_offers(ADVANCED):
			check(str(bullet.id) in unlocked, "Last Stand offers only unlocked rounds")
		var trinket := runs.last_stand_trinket_offer(ADVANCED)
		check(trinket == null or String(trinket.id) in career.data.profile.unlocked_trinket_ids, "Last Stand offers only unlocked trinkets")
	# Rarity weights apply after filtering; empty rarities drop out safely.
	var commons_only := RewardProfile.new()
	commons_only.rarity_weights = [1.0, 0.0, 0.0]
	for i in 30:
		for bullet in runs.last_stand_ammunition_offers(commons_only, 1):
			check(bullet.rarity == BulletDefinition.Rarity.COMMON, "Weights favour the only weighted rarity")
	var rares_only := RewardProfile.new()
	rares_only.rarity_weights = [0.0, 0.0, 1.0]
	check(runs.last_stand_ammunition_offers(rares_only, 3).size() == 3, "No rare unlocked: still three offers, chosen uniformly")
	var empty: Array[BulletDefinition] = []
	check(AmmunitionRewards.draw(runs.rng, rares_only, empty).is_empty(), "Empty pool gives no offers")
	check(TrinketManager.draw(runs.rng, [], [], rares_only) == null, "Empty trinket pool gives null")
	runs.last_stand.owned_trinkets = career.data.profile.unlocked_trinket_ids.duplicate()
	check(runs.last_stand_trinket_offer(ADVANCED) == null, "All unlocked trinkets owned: no offer")
	# Unlocks gained elsewhere are shared, and never enter the Last Stand pouch.
	var pouch := runs.last_stand.pouch.duplicate()
	career.unlock(K.AMMUNITION, PackedStringArray(["14"]))
	check("14" in ids(career.collection.last_stand_ammunition()) and runs.last_stand.pouch == pouch, "Shared unlock is eligible but not owned")
	await close(runs)

func data_problems() -> void:
	var chapters: Array[ChapterData] = []
	for i in range(1, 7):
		chapters.append(load("res://campaign/chapters/chapter_%02d.tres" % i))
	var query := Collection.new(HunterProfile.new(), chapters, PROGRESSION_RANKS())
	var problems := query.problems()
	check(problems.is_empty(), "Shipped collection has no problems: %s" % "; ".join(problems))
	for item: Resource in Collection.items(K.AMMUNITION) + Collection.items(K.TRINKET):
		if not Collection.retired(item) and Collection.rule_for(item).is_discoverable():
			check(Collection.rule_for(item).has_guaranteed_path(), "%s also unlocks without luck" % Collection.title_of(item))
	# A discovery-only rule is reported as missable.
	var saved := FIRE.unlock
	FIRE.unlock = UnlockRule.make([UnlockCondition.discovery()] as Array[UnlockCondition], &"chapter_01")
	check(Array(query.problems()).any(func(p: String) -> bool: return "never missable" in p), "Discovery-only rule flagged")
	FIRE.unlock = UnlockRule.make([UnlockCondition.discovery(), UnlockCondition.at_rank(PROGRESSION_RANKS()[1])] as Array[UnlockCondition], &"chapter_09")
	check(Array(query.problems()).any(func(p: String) -> bool: return "chapter_09" in p), "Unknown minimum chapter flagged")
	FIRE.unlock = saved

func PROGRESSION_RANKS() -> Array[HunterRankData]:
	return (load("res://campaign/hunt_progression.tres") as HuntProgressionData).sorted_ranks()
