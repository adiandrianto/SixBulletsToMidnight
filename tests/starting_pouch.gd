extends SceneTree

var failures := 0
var fixture := CampaignFixture.new()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)

func _initialize() -> void:
	exercise.call_deferred()

func exercise() -> void:
	var game := fixture.game()
	var disk := SaveManager.new(fixture.path)
	var career := CampaignData.new()
	career.profile.hunter_xp = 200
	career.campaign.starting_loadout["pouch"] = PackedStringArray(["obsolete"])
	career.campaign.starting_loadout["tricks"] = DuelCatalog.default_trick_ids()
	check(disk.save_campaign(career) == OK, "Seed legacy save")
	root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var manager := runs.campaign
	var defaults := StartingPouch.default_ids()
	check(defaults.size() == BountyRun.MIN_POUCH and not disk.load_campaign().campaign.starting_loadout.has("pouch") and manager.data.profile.hunter_xp == 200 and manager.data.campaign.starting_loadout.has("tricks"), "Invalid legacy pouch repaired without losing career")
	var limits := [0, 1, 2, 3, 4, 5]
	var budgets := [0, 2, 3, 4, 5, 10]
	var unlocked := CampaignData.new()
	unlocked.profile.unlocked_ammunition_ids = DuelCatalog.ammunition_ids_for_xp(3000)
	for i in manager.ranks.size():
		var rank := manager.ranks[i]
		check(rank.pouch_replacements == limits[i] and rank.pouch_budget == budgets[i], "Limits for " + rank.display_name)
		var ids := defaults.duplicate()
		# Zero-cost basic swaps that stay within each type's copy limit.
		var basic_swaps := [[1, "8"], [4, "4"], [2, "8"], [0, "4"], [3, "8"]]
		for swap in basic_swaps.slice(0, rank.pouch_replacements):
			ids[swap[0]] = swap[1]
		var selection := StartingPouch.new(ids, unlocked.profile, rank)
		check(selection.problem.is_empty() and selection.cost == 0 and selection.replacements == rank.pouch_replacements, "Basic replacements use slots at zero cost")
		ids[7] = "8"
		check(not StartingPouch.new(ids, unlocked.profile, rank).problem.is_empty(), "Count cap")
	# Copy limits: rarity defaults, never below the default pouch count.
	var top := manager.ranks.back() as HunterRankData
	check(StartingPouch.copy_limit(DuelCatalog.bullet_by_id("1")) == 5 and StartingPouch.copy_limit(DuelCatalog.bullet_by_id("4")) == 4, "Default pouch counts are always allowed")
	var extra_guard := defaults.duplicate()
	extra_guard[0] = "4"
	check(StartingPouch.new(extra_guard, unlocked.profile, top).problem.begins_with("Copy limit"), "A fifth Guard Round is rejected")
	for bullet in DuelCatalog.BULLETS:
		if bullet.rarity == BulletDefinition.Rarity.COMMON:
			continue
		var limit := 3 if bullet.rarity == BulletDefinition.Rarity.RARE else 5
		check(StartingPouch.copy_limit(bullet) == limit, "Starting limit for " + bullet.title)
		var id := str(bullet.id)
		unlocked.profile.unlocked_ammunition_ids.append(id)
		var ids := defaults.duplicate()
		for i in limit - defaults.count(id):
			ids[i] = id
		check(StartingPouch.new(ids, unlocked.profile, top).problem.is_empty(), "Can pack maximum " + bullet.title)
		ids[7] = id
		check(StartingPouch.new(ids, unlocked.profile, top).problem.begins_with("Copy limit"), "Reject excess " + bullet.title)
	var saved_career := CampaignData.new()
	saved_career.profile.unlocked_ammunition_ids = DuelCatalog.ammunition_ids_for_xp(3000)
	saved_career.campaign.starting_loadout["pouch"] = extra_guard
	var repaired := StartingLoadout.new(saved_career.profile, top, saved_career.campaign.starting_loadout)
	check(repaired.problem.is_empty() and not repaired.notice.is_empty() and repaired.pouch == DuelCatalog.starting_pouch(), "Saved over-limit pouch falls back to the default pouch")
	check(DuelCatalog.bullet_by_id("2").replacement_cost() == 2 and DuelCatalog.bullet_by_id("3").replacement_cost() == 3, "Rarity costs")
	var over := defaults.duplicate()
	over[0] = "3"
	check(not StartingPouch.new(over, unlocked.profile, manager.ranks[1]).problem.is_empty(), "Budget cap even when rare ammunition unlocked")
	check(not manager.validate_pouch(over).problem.is_empty(), "Locked ammunition rejected")
	over = defaults.duplicate()
	over.append("1")
	check(not manager.save_pouch(over).is_empty(), "Extra slot rejected")
	var home := runs.current as HuntersHideout
	home.navigation.item_selected.emit(2)
	var editor := home.module
	var heavy := DuelCatalog.bullet_by_id("2")
	var basic := DuelCatalog.bullet_by_id("8")
	check(editor.get_node("%Slots").get_child_count() == BountyRun.MIN_POUCH and not editor.cards[DuelCatalog.bullet_by_id("17")].visible, "Editor shows starter slots and only eligible replacements")
	editor.cards[heavy].pressed.emit()
	var custom := defaults.duplicate()
	custom[0] = "2"
	check(editor.draft == custom and editor.get_node("%Slots").get_child(0).text.ends_with("*") and "Budget 2/2" in editor.get_node("%Limits").text, "Modified slot and current budget")
	editor.get_node("%Slots").get_child(1).pressed.emit()
	check(editor.cards[basic].disabled and manager.data.campaign.starting_loadout.get("pouch", defaults) == defaults, "Second replacement disabled and draft remains private")
	editor.get_node("%Save").pressed.emit()
	check(disk.load_campaign().campaign.starting_loadout["pouch"] == custom, "Saved exact order")
	editor.get_node("%Restore").pressed.emit()
	check(editor.draft == defaults and disk.load_campaign().campaign.starting_loadout["pouch"] == custom, "Restore stages defaults")
	editor.get_node("%Save").pressed.emit()
	check(disk.load_campaign().campaign.starting_loadout["pouch"] == defaults, "Restore and save")
	check(manager.save_pouch(custom).is_empty(), "Resave custom")
	game.free()
	game = fixture.hunt()
	root.add_child(game)
	runs = game.get_node("RunManager")
	check(runs.data.pouch.size() == BountyRun.MIN_POUCH and runs.data.pouch[0] == heavy, "Relaunched hunt uses saved pouch")
	runs.current.contract_selected.emit(runs.offered[0])
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(true, 15, combat.duel.pouch)
	await process_frame
	runs.current.choice_requested.emit(0)
	check(runs.data.pouch.size() == BountyRun.MIN_POUCH + 1 and disk.load_campaign().campaign.starting_loadout["pouch"] == custom, "Reward isolated to active run")
	runs.start_run()
	check(runs.data.pouch == runs.campaign.validate_pouch(custom).rounds, "Fresh hunt discards acquired round")
	var before := runs.data
	runs.campaign.data.campaign.starting_loadout["pouch"] = over
	runs.start_run()
	check(runs.data != before and runs.data.pouch == DuelCatalog.starting_pouch(), "Start rechecks saved pouch and falls back to the default")
	check(not StartingLoadout.new(runs.campaign.data.profile, runs.campaign.current_rank(), runs.campaign.data.campaign.starting_loadout).notice.is_empty(), "Fallback is reported to the Hideout")
	game.free()
	await process_frame
	fixture.clean()
	print("Starting pouch failures: ", failures)
	quit(int(failures > 0))
