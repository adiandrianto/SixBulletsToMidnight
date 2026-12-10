extends SceneTree

var fixture := CampaignFixture.new()
var failures := 0
var notices: Array[PackedStringArray] = []

func _initialize() -> void:
	exercise.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)

func exercise() -> void:
	var tiers := [[1,2,3,4,5,6,7,8], [9,10,12], [11,13,14], [16,17], [18,19], [20]]
	var thresholds := [0,150,400,800,1500,2500]
	var expected := PackedStringArray()
	for i in tiers.size():
		for id: int in tiers[i]:
			expected.append(str(id))
		var eligible := DuelCatalog.ammunition_ids_for_xp(thresholds[i])
		eligible.sort()
		expected.sort()
		check(eligible == expected, "Exact pool at tier %d" % i)

	var game := fixture.game()
	var file := FileAccess.open(fixture.path, FileAccess.WRITE)
	file.store_string('{"save_version":1,"hunter_xp":140,"unlocked_ammunition_ids":["20","20"]}')
	file.close()
	var career: CampaignManager = game.get_node("CampaignManager")
	career.ammunition_unlocked.connect(func(ids: PackedStringArray) -> void: notices.append(ids))
	root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var disk := SaveManager.new(fixture.path)
	check(disk.load_campaign().profile.unlocked_ammunition_ids.size() == 9 and notices.is_empty(), "Old save backfilled silently and existing unlock retained")
	var home := runs.current as HuntersHideout
	home.navigation.item_selected.emit(4)
	var cards: VBoxContainer = home.module.get_node("%Contents")
	check(cards.get_child_count() == 20 and "Locked" in cards.get_child(8).text and "Bounty Hunter" in cards.get_child(8).text and "Pending redesign" in cards.get_child(14).text, "Collection requirements and Insurance")
	check(cards.get_child(0).icon != null and "Unlocked" in cards.get_child(0).text and "Common" in cards.get_child(0).text and DuelCatalog.BULLETS[0].description in cards.get_child(0).text, "Collection details")
	runs.start_run()
	var initial_ids := runs.data.eligible_ammunition_ids.duplicate()
	check(runs.data.pouch == DuelCatalog.starting_pouch() and runs.data.shop_stock.size() == 4, "Starter pouch and limited rarity stock")
	career.progression = career.progression.duplicate()
	career.progression.regular_victory_xp = 300
	var bounty := preload("uid://rpc313uuxtxd")  # res://run/contracts/drifter.tres
	runs.data.current_offers.assign([bounty])
	runs.data.offer_objectives.clear()
	runs.current.contract_selected.emit(bounty)
	var screen := runs.current as CombatScreen
	screen.combat_finished.emit(true, 10, screen.duel.pouch)
	screen.combat_finished.emit(true, 10, screen.duel.pouch)
	await process_frame
	check(notices.size() == 1 and notices[0].size() == 6 and runs.data.new_ammunition_ids == notices[0], "Two rank increases unlock six rounds once")
	check(disk.load_campaign().profile.unlocked_ammunition_ids.size() == 15 and runs.data.eligible_ammunition_ids == initial_ids, "Permanent save and immutable run eligibility")
	var reward_cards: VBoxContainer = runs.current.get_node("%Cards")
	check(reward_cards.get_child_count() == 3, "Three eligible reward offers")
	for card: BulletRewardCard in reward_cards.get_children():
		var matched := false
		for bullet in DuelCatalog.ammunition_for_ids(initial_ids):
			if card.text.begins_with(bullet.title + "\n"):
				matched = true
		check(matched, "Reward uses snapshot")
	for offer in runs.data.shop_stock:
		check(str(offer.bullet.id) in initial_ids, "Stock refresh uses snapshot")
	runs.current.choice_requested.emit(AmmunitionRewards.SKIP)
	runs.current.contract_selected.emit(runs.offered[0])
	screen = runs.current
	screen.combat_finished.emit(false, 0, screen.duel.pouch)
	await process_frame
	check(runs.current.get_node("%Unlocks").visible and "Incendiary Round" in runs.current.get_node("%Unlocks").text, "New unlocks appear on defeat result")
	runs.current.get_node("%Retry").pressed.emit()
	check(runs.data.eligible_ammunition_ids.size() == 15 and runs.data.new_ammunition_ids.is_empty() and runs.data.shop_stock.size() == 6, "Retry takes new snapshot and clears notifications")
	game.free()
	game = fixture.game()
	career = game.get_node("CampaignManager")
	career.ammunition_unlocked.connect(func(ids: PackedStringArray) -> void: notices.append(ids))
	root.add_child(game)
	check(notices.size() == 1 and career.data.profile.unlocked_ammunition_ids.size() == 15, "Reload does not repeat notifications")
	var rng := RandomNumberGenerator.new()
	var profile := RewardProfile.new()
	profile.rarity_weights = [0.0, 0.0, 1.0]
	var small := DuelCatalog.ammunition_for_ids(PackedStringArray(["1", "3"]))
	var picks := AmmunitionRewards.draw(rng, profile, small)
	check(picks.size() == 2 and picks[0] != picks[1] and picks[0] in small and picks[1] in small, "Zero-weight fallback with fewer than three rounds")
	var empty := AmmunitionRewards.draw(rng, profile, [])
	check(empty.is_empty(), "Empty eligible pool")
	var reward := preload("uid://fupkhf4gspp3").instantiate() as RewardScreen  # res://run/rewards/reward_screen.tscn
	root.add_child(reward)
	reward.display(bounty, 0, empty, 0, null)
	check(reward.get_node("%Skip").has_focus() and AmmunitionRewards.apply_choice(AmmunitionRewards.SKIP, empty, small), "Empty reward can be skipped")
	reward.free()
	game.free()
	await process_frame
	fixture.clean()
	print("Ammunition unlock failures: ", failures)
	quit(int(failures > 0))
