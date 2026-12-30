extends "res://tests/collection_unlocks.gd"

func exercise() -> void:
	# Inspect before _ready so runtime-created controls cannot pass this check.
	var picker := preload("res://run/town/trick_loadout.tscn").instantiate()
	check(picker.theme == preload("res://ui/styles/frontier_theme.tres"), "Picker inherits Frontier from its root")
	check(picker.get_node("%Slots").get_child_count() == DuelCatalog.MAX_TRICKS, "Editor owns the trick slots")
	for trick in DuelCatalog.all_tricks():
		var row := picker.find_child(trick.get_id()) as Button
		check(row != null and row.has_node("Line/Cost"), "Editor owns row for " + trick.title)
	picker.free()

	seed_save(func(_p: HunterProfile) -> void: pass)
	var runs := launch()
	var career := runs.campaign
	var home := runs.current as HuntersHideout
	home.open_module(3)
	var start_picker := home.module.get_node("%Picker")
	start_picker.choices[&"quick_load"].pressed.emit()
	home.module.get_node("%Save").pressed.emit()
	check(on_disk().campaign.starting_loadout.get("tricks", []).find("quick_load") == 0, "Hideout saves Quick Load in slot one")
	home.module.get_node("%Restore").pressed.emit()
	home.module.get_node("%Save").pressed.emit()
	runs.start_run(CH1.id)
	var data := runs.data
	var rewards := ["wild_card", "eject", "jam_buster", "steady_hand", "fan_the_hammer", "reverse_spin"]
	var costs := [2, 1, 1, 4, 2, 2]
	check(data.starting_tricks.size() == 4 and career.data.profile.unlocked_trick_ids.size() == 4, "Four starters")
	var reordered := DuelCatalog.default_trick_ids()
	var first := reordered[0]
	reordered[0] = reordered[1]
	reordered[1] = first
	var restored := StartingLoadout.restore_tricks(reordered, career.data.profile)
	check(restored.size() == 4 and restored[0] == data.starting_tricks[1] and restored[1] == data.starting_tricks[0], "Four-slot save preserves reordered Quick Load")
	check(data.starting_tricks[DuelCatalog.RELOAD_SLOT].kind == TrickDefinition.Kind.QUICK_LOAD, "Quick Load default")
	for i in rewards.size():
		var id: String = rewards[i]
		check(not career.collection.is_unlocked(K.TRICK, id), "Locked before chapter " + id)
		career.complete_chapter(career.chapters[i], data)
		check(career.collection.is_unlocked(K.TRICK, id) and data.new_trick_ids.size() == i + 1 + int(i >= 1), "Chapter reward " + id)
		check(career.collection.is_unlocked(K.TRICK, "luck_of_the_draw") == (i >= 1), "Luck unlocks alongside Eject")
		if i == 1:
			check("luck_of_the_draw" in data.new_trick_ids and "eject" in data.new_trick_ids, "Both Chapter 2 rewards announced")
		check(Collection.find(K.TRICK, id).cost == costs[i], "Cost " + id)
		check(data.starting_tricks.size() == 5 and data.starting_tricks[4] == DuelCatalog.WILD_CARD, "Fifth slot")
	check(career.sync_unlocks(data).is_empty(), "No duplicate grants")
	check(on_disk().profile.unlocked_trick_ids.size() == 11, "All seven rewards permanent")
	await close(runs)

	seed_save(func(p: HunterProfile) -> void:
		p.completed_chapter_ids = PackedStringArray(["chapter_01", "chapter_02"])
		p.unlocked_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03"]))
	runs = launch()
	career = runs.campaign
	check(career.collection.is_unlocked(K.TRICK, "eject"), "Retroactive grant")
	check(career.collection.is_unlocked(K.TRICK, "luck_of_the_draw"), "Completed Chapter 2 saves also get Luck")
	runs.start_run(CH3.id)
	var town := runs.current as TownHub
	town.select_service(TownHub.Service.LOADOUT)
	var page := town.services.get_child(0)
	var tab = page.get_node("%Tricks")
	page.get_node("%Tabs").current_tab = 2
	await get_tree().process_frame
	check(tab.get_node("%Slots").get_child_count() == 5, "Scene owns five slots")
	check(not tab.get_node("%Slots").get_child(DuelCatalog.RELOAD_SLOT).disabled, "Quick Load can be replaced")
	check(tab.choices[&"fan_the_hammer"].disabled, "Locked entry")
	check(tab.get_node("%Available").get_child_count() == 7 and not tab.choices[&"luck_of_the_draw"].disabled, "Chapter 3 offers both rewards")
	var entry := runs.data.starting_tricks.duplicate()
	tab.select_slot(0)
	tab.choose(entry[1])
	tab.apply_choice()
	check(runs.data.starting_tricks[0] == entry[1] and runs.data.starting_tricks[1] == entry[0], "Quick Load swaps positions")
	tab.choose(entry[0])
	tab.apply_choice()
	tab.select_slot(1)
	tab.choose(preload("res://data/tricks/eject.tres"))
	tab.apply_choice()
	var ids := PackedStringArray(on_disk().campaign.checkpoint.tricks)
	check("quick_load" not in ids and StartingLoadout.restore_tricks(ids, career.data.profile) == runs.data.starting_tricks, "Restore a saved kit without Quick Load")
	tab.choose(entry[1])
	tab.apply_choice()
	tab.get_node("%Slots").get_child(2).pressed.emit()
	tab.choices[&"eject"].pressed.emit()
	check(runs.data.starting_tricks == entry and tab.get_node("%Apply").text == "Equip in slot 3", "Preview leaves the run unchanged")
	tab.get_node("%Apply").pressed.emit()
	var chosen := runs.data.starting_tricks.duplicate()
	check(chosen[2].get_id() == &"eject", "Swap for Eject")
	check(career.data.campaign.chapter_checkpoint.tricks[2] == "chamber_reroll", "Chapter kit unchanged")
	check(on_disk().campaign.checkpoint.tricks[2] == "eject", "Town kit saved")
	check(not career.data.campaign.starting_loadout.has("tricks"), "Hideout defaults untouched")
	check(runs.return_to_menu(town) == OK, "Return to Hideout")
	await close(runs)
	runs = launch()
	check(runs.continue_campaign() == OK and runs.data.starting_tricks == chosen, "Continue keeps swaps")
	runs.return_to_menu()
	check(runs.retry_chapter() == OK and runs.data.starting_tricks == entry, "Retry restores entry")
	runs.return_to_menu()
	check(runs.new_campaign(true) == OK, "Restart campaign")
	check(runs.data.starting_tricks == DuelCatalog.STARTING_TRICKS, "Fresh campaign resets veteran tricks")
	await close(runs)
	runs = launch()
	check(runs.continue_campaign() == OK and runs.data.starting_tricks.size() == 4, "Continue keeps four")
	town = runs.current as TownHub
	town.select_service(TownHub.Service.LOADOUT)
	page = town.services.get_child(0)
	tab = page.get_node("%Tricks")
	page.get_node("%Tabs").current_tab = 2
	await get_tree().process_frame
	check(tab.choices[&"wild_card"].disabled and tab.get_node("%Available").get_child_count() == 4, "Veteran town gates tricks")
	runs.campaign.complete_chapter(CH1, runs.data)
	runs.data.chapter = runs.campaign.chapters[1]
	tab.display(runs.data, runs.campaign.collection)
	check(tab.can_equip(&"wild_card") and not tab.can_equip(&"eject") and not tab.can_equip(&"luck_of_the_draw"), "Chapter two gates")
	check(runs.data.starting_tricks.size() == 5 and runs.data.starting_tricks[4] == DuelCatalog.WILD_CARD, "Repeat clear earns Wild")
	await close(runs)
	fixture.clean()
	print("Trick progression: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
