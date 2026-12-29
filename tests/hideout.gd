extends SceneTree

var failures := 0
var fixture := CampaignFixture.new()
var first := preload("uid://cxx0jvg3xf7ix").duplicate() as ChapterData  # res://campaign/chapters/chapter_01.tres
var second := first.duplicate() as ChapterData

func _initialize() -> void:
	exercise.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func launch() -> RunManager:
	var game := fixture.game()
	var career: CampaignManager = game.get_node("CampaignManager")
	career.chapters.assign([first, second])
	root.add_child(game)
	return game.get_node("RunManager")

func exercise() -> void:
	second.id = &"fixture_02"
	second.display_name = "Chapter II"
	first.next_chapter_id = second.id
	var runs := launch()
	var home := runs.current as HuntersHideout
	var career := runs.campaign
	check(home != null and runs.data == null and career.data.profile.total_attempts == 0, "Startup opens Hideout without an attempt")
	var posters: Array[WantedPoster] = home.module.posters
	check(posters.size() == 2 and posters[1].get_node("%Place").text == "Locked" and posters[1].get_node("%Leader").text == "???" and WantedPoster.short_name(first) == posters[0].get_node("%Leader").text, "Wall shows the gang leader and hides the locked one")
	posters[1].pressed.emit()
	check("Locked" in home.module.get_node("%Focus").text and first.gang_leader.display_name.get_slice(",", 0) in home.module.get_node("%Focus").text, "Locked poster says who to beat")
	check(career.preferred_chapter() == first, "Locked selection rejected")
	var names := ["Campaign", "Armory", "Ammunition", "Tricks", "Collection", "HunterJournal"]
	for i in names.size():
		home.navigation.current_tab = i
		check(home.host.get_child_count() == 1 and home.module.name == StringName(names[i]), "Navigation to " + names[i])
		if i == 1:
			check(home.module.get_node("%Contents").text == DuelCatalog.DEFAULT_REVOLVER.display_name, "Armory shows starting revolver")
		if i == 2:
			check(home.module.get_node("%Slots").get_child_count() == StartingPouch.default_ids().size() and DuelCatalog.starting_pouch()[0].title in home.module.get_node("%Details").text, "Pouch lists ammunition")
		if i == 3:
			check(DuelCatalog.STARTING_TRICKS[0].title in home.module.get_node("%Picker/%Contents").text, "Tricks list matches starter")
		if i == 5:
			check(home.module.get_node("%Victories").text == "0" and home.module.get_node("%Ranks").get_child_count() == career.ranks.size(), "Journal shows career totals")
	await process_frame
	check(home.get_global_rect().encloses(home.get_node("%StartHunt").get_global_rect()), "Footer fits viewport")
	home.navigation.current_tab = 0
	career.data.campaign.starting_loadout["pouch"] = PackedStringArray(["unknown"])
	career.data.emit_changed()
	check(not home.get_node("%StartHunt").disabled and home.get_node("%Status").visible and "reset to the default" in home.get_node("%Status").text, "Invalid saved pouch falls back to the default and is reported")
	check(StartingLoadout.new(career.data.profile, career.current_rank(), career.data.campaign.starting_loadout).pouch == DuelCatalog.starting_pouch(), "Invalid saved pouch never reaches a run")
	var rounds := StartingPouch.default_ids()
	career.data.campaign.starting_loadout["pouch"] = rounds
	career.data.campaign.starting_loadout["tricks"] = PackedStringArray(["eject"])
	career.data.profile.unlocked_chapter_ids.append(second.id)
	career.data.emit_changed()
	home.navigation.current_tab = 0
	home.module.posters[1].pressed.emit()
	check(SaveManager.new(fixture.path).load_campaign().campaign.selected_chapter_id == second.id, "Chapter selection saves immediately")
	runs.get_parent().free()
	runs = launch()
	home = runs.current
	career = runs.campaign
	check(career.preferred_chapter() == second and home.module.posters[1].chosen, "Selection survives reload")
	for won: bool in [false, true]:
		home.get_node("%StartHunt").pressed.emit()
		var run := runs.data
		check(runs.current is TownHub and run.chapter == second and run.pouch.size() == rounds.size(), "Hunt starts in selected town with saved pouch")
		check(run.money == 0 and run.hp == run.max_hp and run.owned_trinkets.is_empty() and run.equipped_trinkets.is_empty(), "Fresh vitals, economy and Trinkets")
		runs.current.contract_selected.emit(second.gang_leader)
		var combat := runs.current as CombatScreen
		check(combat.duel.tricks == DuelCatalog.STARTING_TRICKS and combat.trinket_slots.size() == 3, "Combat receives Tricks and three Trinket slots")
		run.money = 90
		run.owned_trinkets.append(&"flask")
		combat.duel.pouch.append(DuelCatalog.BULLETS[1])
		combat.combat_finished.emit(won, 1 if won else 0, combat.duel.pouch)
		await process_frame
		var result := runs.current as RunResult
		result.get_node("%Return").pressed.emit()
		result.retry_requested.emit()
		home = runs.current as HuntersHideout
		check(home != null and runs.data == null and career.active_attempt == null, "Return discards finished attempt")
		if won:
			check(home.module.posters[1].state == WantedPoster.State.PAID and not home.module.posters[1].disabled, "Completed chapter still selectable")
	check(career.data.profile.total_attempts == 2 and career.data.profile.total_victories == 1, "Return and stale retry leave counters intact")
	runs.get_parent().free()
	fixture.clean()
	print("Hideout failures: ", failures)
	quit(int(failures > 0))
