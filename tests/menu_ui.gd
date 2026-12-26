extends Node

## UI state for the main menu, town header, collection and results across
## loading, mode unlocks, rank changes, victory and defeat.
## Scene-launched (tests/menu_ui.tscn) so autoloads exist.

var fixture := CampaignFixture.new()
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	await fresh_menu_and_collection()
	await campaign_screens()
	await last_stand_screens()
	await campaign_victory_screens()
	fixture.clean()
	print("Menu UI: %d checks, %d failures" % [checks, failures])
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
	await get_tree().process_frame
	return game.get_node("RunManager")

func close(runs: RunManager) -> void:
	runs.get_parent().free()
	await get_tree().process_frame

func hideout(runs: RunManager) -> HuntersHideout:
	return runs.current as HuntersHideout

func fits(control: Control, label: String) -> void:
	var minimum: Vector2 = control.get_combined_minimum_size()
	check(minimum.x <= 480 and minimum.y <= 270, "%s fits one 480x270 screen without scrolling %s" % [label, minimum])

func texts(node: Node) -> PackedStringArray:
	var found := PackedStringArray()
	if node is Label or node is Button:
		found.append(node.text)
	for child in node.get_children():
		found.append_array(texts(child))
	return found

func fight(runs: RunManager, contract: BountyData, won: bool) -> void:
	if contract != runs.data.chapter.gang_leader and contract not in runs.data.lieutenants:
		runs.data.current_offers.assign([contract])
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	check(combat != null, "Fight opens")
	if combat:
		combat.combat_finished.emit(won, 9 if won else 0, combat.duel.pouch)
		await get_tree().process_frame
	if won and runs.current is RewardScreen:
		(runs.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)

func stand_step(runs: RunManager, won := true) -> void:
	var run := runs.data
	var step := run.stand.next_step(run)
	var contract: BountyData = runs.offered[0] if step == LastStandConfig.Encounter.REGULAR else (run.lieutenants[run.defeated_lieutenant_ids.size()] if step == LastStandConfig.Encounter.ELITE else run.chapter.gang_leader)
	await fight(runs, contract, won)

# --- Suites -----------------------------------------------------------------------------

func fresh_menu_and_collection() -> void:
	seed_save(func(_p: HunterProfile) -> void: pass)
	var runs := await launch()
	var home := hideout(runs)
	var career := runs.campaign
	check(home.get_node("%StartHunt").text == "New Campaign" and not home.new_campaign_button.visible, "Fresh menu: New Campaign, nothing to continue")
	check(home.last_stand_button.visible and home.last_stand_button.disabled and "Complete Chapter 3" in home.last_stand_button.tooltip_text, "Last Stand shown locked with its requirement")
	check("Complete Chapter 3" in home.module.get_node("%LastStandStatus").text and "Not started" in home.module.get_node("%CampaignStatus").text, "Hunts page states both modes")
	check(home.get_node("%Quit").visible and not home.has_node("%Practice"), "Exit stays available; the practice tutorial is gone")
	check(home.get_node("%Career/%Rank").text == "Drifter" and "0 / 150 XP" in home.get_node("%Career/%ProgressText").text, "Hunt Rank and XP progress")
	fits(home.get_node("Layout"), "Main menu")
	check(not Array(texts(home)).any(func(t: String) -> bool: return "Favor" in t or "Savings" in t), "No Favor or savings UI")
	# Rank change updates the bar.
	career.apply_hunt_xp(420)
	career.data.emit_changed()
	check(home.get_node("%Career/%Rank").text == "Gunslinger" and "420 / 800 XP" in home.get_node("%Career/%ProgressText").text, "Rank bar follows a rank change")
	# Starting Tricks uses a draft. Only Save changes the profile.
	home.navigation.item_selected.emit(3)
	var picker := home.module.get_node("%Picker")
	var slots := picker.get_node("%Slots")
	check(slots.get_child_count() == 5 and slots.get_child(4).disabled, "Locked fifth slot stays visible")
	check(slots.get_child(DuelCatalog.RELOAD_SLOT).disabled, "Quick Load is fixed")
	var original := DuelCatalog.default_trick_ids()
	picker.choices[&"speed_loader"].pressed.emit()
	check(home.module.draft[0] == "speed_loader" and home.module.draft[3] == original[0], "Swap both slots in draft")
	check(not career.data.campaign.starting_loadout.has("tricks"), "Preview does not change the saved kit")
	home.module.get_node("%Save").pressed.emit()
	check(career.data.campaign.starting_loadout.tricks == home.module.draft, "Save starting kit")
	home.module.get_node("%Restore").pressed.emit()
	check(home.module.draft == original and not home.module.get_node("%Save").disabled, "Restore is staged")
	home.module.get_node("%Save").pressed.emit()
	fits(home.get_node("Layout"), "Starting Tricks")
	# Collection.
	home.navigation.item_selected.emit(4)
	var tabs: TabBar = home.module.get_node("%Tabs")
	check(tabs.tab_count == 4, "Collection has a tab per category")
	var query := career.collection
	var total := Vector2i.ZERO
	var categories := [Collection.Kind.AMMUNITION, Collection.Kind.TRINKET, Collection.Kind.REVOLVER, Collection.Kind.TRICK]
	for i in 4:
		var count: Vector2i = home.module.completion(query, categories[i])
		total += count
		check(tabs.get_tab_title(i).ends_with("%d/%d" % [count.x, count.y]), "Tab %d shows its completion" % i)
	check(home.module.get_node("Heading").text == "Collection  %d/%d" % [total.x, total.y], "Overall completion count")
	check(home.module.get_node("%Contents").get_child_count() == DuelCatalog.BULLETS.size(), "Ammunition tab lists every round")
	var heavy := find_entry(home, "Heavy")
	heavy.pressed.emit()
	check(home.module.get_node("%Value").text == "5 Attack" and home.module.get_node("%Status").text == "Unlocked", "Round inspector")
	tabs.current_tab = 1
	var fang := find_entry(home, "Snake Fang")
	fang.grab_focus()
	var status: Label = home.module.get_node("%Status")
	check(fang.locked and "Locked" in status.text and "Campaign reward" in status.text and fang.modulate.a < 1.0, "Locked trinket shows its requirement, dimmed")
	check(fang and "Poison" in fang.detail and "[color=" in fang.detail, "Tooltip uses gameplay keyword colours")
	career.unlock(Collection.Kind.TRINKET, PackedStringArray(["fang"]))
	career.data.emit_changed()
	await get_tree().process_frame
	fang = find_entry(home, "Snake Fang")
	check(fang and not fang.locked and fang.button_pressed and "Unlocked" in status.text, "Unlocking refreshes the inspected entry")
	var after: Vector2i = home.module.completion(career.collection, Collection.Kind.TRINKET)
	check(tabs.get_tab_title(1).ends_with("%d/%d" % [after.x, after.y]) and after.x == query.unlocked_items(Collection.Kind.TRINKET).size(), "Tab count updates after an unlock")
	tabs.current_tab = 2
	check(home.module.get_node("%Contents").get_child_count() == DuelCatalog.REVOLVERS.size(), "Revolver tab")
	tabs.current_tab = 3
	check(home.module.get_node("%Contents").get_child_count() == DuelCatalog.all_tricks().size(), "Trick tab")
	fits(home.get_node("Layout"), "Collection")
	await close(runs)

func find_entry(home: HuntersHideout, title: String) -> CollectionEntry:
	for child in home.module.get_node("%Contents").get_children():
		if child is CollectionEntry and child.text.begins_with(title):
			return child
	return null

func campaign_screens() -> void:
	seed_save(func(_p: HunterProfile) -> void: pass)
	var runs := await launch()
	(hideout(runs).get_node("%StartHunt") as Button).pressed.emit()
	var town := runs.current as TownHub
	var hud := town.hud
	check(hud.get_node("%TownName").text.begins_with("Chapter 1") and hud.get_node("%Milestone").text.begins_with("Elites 0/") and "Boss locked" in hud.get_node("%Milestone").text, "Town shows mode, chapter and elite/boss progress")
	check(hud.get_node("%MoneyLabel").text == "0", "Town shows the run's Money")
	check(town.navigation.tab_count >= 3 and town.start_hunt.visible, "Doctor, Gunsmith and board kept, plus Start Hunt")
	check(not Array(texts(town)).any(func(t: String) -> bool: return "Favor" in t), "No Favor UI in town")
	await get_tree().process_frame
	await get_tree().process_frame
	var minimum: Vector2 = town.get_node("Layout").get_combined_minimum_size()
	check(minimum.x <= 470 and minimum.y <= 264, "Town fits %s" % minimum)
	runs.earn_money(12)
	check(hud.get_node("%MoneyLabel").text == "12", "Money label follows the run wallet")
	runs.return_to_menu(town)
	var home := hideout(runs)
	check(home.get_node("%StartHunt").text == "Continue Campaign" and home.new_campaign_button.visible, "Saved Campaign: Continue and New Campaign")
	check("Chapter 1" in home.get_node("%StartHunt").tooltip_text and "In progress" in home.module.get_node("%CampaignStatus").text, "Continue names the chapter")
	home.new_campaign_button.pressed.emit()
	check(home.confirm_new_campaign.visible and "will be lost" in home.confirm_new_campaign.dialog_text, "New Campaign asks before overwriting")
	home.confirm_new_campaign.hide()
	(home.get_node("%StartHunt") as Button).pressed.emit()
	await fight(runs, runs.offered[0], false)
	var result := runs.current as RunResult
	check(result and result.get_node("%Subtitle").text == "- DEFEAT -" and result.get_node("%Retry").text == "Retry Chapter" and result.get_node("%Return").text == "Return to Menu", "Campaign defeat: Retry Chapter or Return to Menu")
	check(result and "Chapter 1" in result.get_node("%DefeatedBy").text, "Defeat names the chapter")
	fits(result.get_node("Margin"), "Campaign defeat result")
	(result.get_node("%Return") as Button).pressed.emit()
	check(hideout(runs).get_node("%StartHunt").text == "Continue Campaign", "After defeat the menu continues from the checkpoint")
	await close(runs)

func last_stand_screens() -> void:
	seed_save(func(p: HunterProfile) -> void:
		p.hunter_xp = 140
		p.completed_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03"]))
	var runs := await launch()
	var home := hideout(runs)
	check(not home.last_stand_button.disabled and home.last_stand_button.text == "Last Stand" and "Unlocked" in home.module.get_node("%LastStandStatus").text, "Last Stand unlocked after Chapter 3")
	home.last_stand_button.pressed.emit()
	var town := runs.current as TownHub
	check(town.hud.get_node("%TownName").text == "Last Stand  -  Cycle 1" and town.hud.get_node("%Milestone").text == "Encounter 1/9  -  Elite in 3", "Town shows Last Stand encounter and next milestone")
	check(town.services.get_child(0).get_node("%Available").text.begins_with("Cycle 1"), "Board states the cycle")
	for i in 3:
		await stand_step(runs)
	town = runs.current as TownHub
	check(town.hud.get_node("%Milestone").text == "Encounter 4/9  -  Elite now", "Milestone: the Elite is due")
	runs.return_to_menu(town)
	home = hideout(runs)
	check(home.last_stand_button.text == "Resume Last Stand" and "Suspended" in home.last_stand_button.tooltip_text, "Suspended run offers Resume Last Stand")
	home.last_stand_button.pressed.emit()
	await stand_step(runs)
	await stand_step(runs, false)
	var result := runs.current as RunResult
	check(result != null, "Last Stand result")
	if result:
		check(result.get_node("%StageCaption").text == "ENCOUNTERS" and result.get_node("%Progress").text == "4", "Encounters cleared")
		check(result.get_node("%BountiesCaption").text == "BOSSES" and result.get_node("%Bounties").text == "0", "Bosses defeated")
		check(result.get_node("%DurationCaption").text == "BEST" and result.get_node("%Duration").text == "4 NEW", "Personal best, marked new: %s" % result.get_node("%Duration").text)
		check("+%d Hunt XP" % (runs.campaign.data.profile.hunter_xp - 140) in result.get_node("%EarnedMoney").text, "Hunt XP earned")
		check("Rank Bounty Hunter" in result.get_node("%SignatureName").text, "Rank increase listed: %s" % result.get_node("%SignatureName").text)
		check(result.get_node("%Retry").text == "Hunt Again" and result.get_node("%Return").text == "Return to Menu", "Hunt Again and Return to Menu")
		fits(result.get_node("Margin"), "Last Stand result")
		(result.get_node("%Return") as Button).pressed.emit()
	home = hideout(runs)
	check(home.last_stand_button.text == "Last Stand" and "Best  4 encounters" in home.last_stand_button.tooltip_text, "Menu shows the new personal best")
	await close(runs)

func campaign_victory_screens() -> void:
	seed_save(func(p: HunterProfile) -> void:
		p.unlocked_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03", "chapter_04", "chapter_05", "chapter_06"])
		p.completed_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03", "chapter_04", "chapter_05"]))
	var runs := await launch()
	runs.start_chapter(runs.campaign.find_chapter(&"chapter_06"))
	for elite in runs.data.lieutenants:
		runs.data.regular_bounty_wins = maxi(runs.data.regular_bounty_wins, elite.enemy.required_bounty_wins)
		await fight(runs, elite, true)
	check((runs.current as TownHub).hud.get_node("%Milestone").text.ends_with("Boss ready"), "Boss ready once the elites fall")
	await fight(runs, runs.data.chapter.gang_leader, true)
	var result := runs.current as RunResult
	check(result and result.get_node("%Subtitle").text == "CAMPAIGN COMPLETE" and result.get_node("%Progress").text == "6 / 6", "Victory shows completion")
	check(result and result.get_node("%SignatureHeading").text == "- RANKS & UNLOCKS -" and result.get_node("%SignatureName").text.begins_with("Rank "), "Victory lists ranks and permanent unlocks: %s" % (result.get_node("%SignatureName").text if result else ""))
	check(result and result.get_node("%Retry").text == "Hunt Again", "Hunt Again replays")
	fits(result.get_node("Margin"), "Campaign victory result")
	(result.get_node("%Return") as Button).pressed.emit()
	check(hideout(runs).get_node("%StartHunt").text == "Replay Campaign" and "Completed once" in hideout(runs).module.get_node("%CampaignStatus").text, "Menu after victory")
	await close(runs)
