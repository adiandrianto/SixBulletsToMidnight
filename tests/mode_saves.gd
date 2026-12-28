extends Node

const Mode := CampaignData.GameMode
var runs: RunManager
var save_path: String
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func launch() -> void:
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var game := scene.instantiate()
	var campaign: CampaignManager = game.get_node("CampaignManager")
	campaign.save_path = save_path
	# Saves here are about modes, not the Chapter 1 tutorial.
	campaign.ready.connect(func() -> void: CampaignTutorial.mark_complete(campaign.data.profile), CONNECT_ONE_SHOT)
	campaign.ready.connect(func() -> void:
		for chapter in campaign.chapters:
			ChapterIntroScreen.mark_seen(campaign.data.profile, chapter), CONNECT_ONE_SHOT)
	add_child(game)
	runs = game.get_node("RunManager")

func disk() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(save_path))

func exercise() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["prepare", "restart"]:
		printerr("Expected prepare or restart and a temporary save path")
		get_tree().quit(1)
		return
	save_path = args[1]
	if args[0] == "prepare":
		prepare()
	else:
		restart()
	print("Mode save failures: ", failures)
	get_tree().quit(int(failures > 0))

func prepare() -> void:
	# Actual flat v7 snapshot with an already-selected encounter added after migration.
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"save_version": 7, "hunter_xp": 580,
		"completed_chapter_ids": ["chapter_01", "chapter_02", "chapter_03"],
		"unlocked_ammunition_ids": ["1"], "discovered_combo_ids": ["AA", "PP"],
		"selected_chapter_id": "chapter_02"}))
	file.close()
	launch()
	var profile := runs.campaign.data.profile
	check(profile.highest_completed_chapter == 3 and "last_stand" in profile.unlock_flags, "Historical milestones migrate")
	check(profile.hunter_xp == 580 and profile.hunter_rank == 3 and profile.discovered_combo_ids == PackedStringArray(["FPP"]), "Profile survives migration")
	check(disk().last_stand == null and not disk().profile.has("money") and not disk().profile.has("starting_loadout"), "No gameplay wallet in profile")
	check(runs.load_mode(Mode.LAST_STAND) == (ERR_DOES_NOT_EXIST if BuildConfig.allows_last_stand() else ERR_UNAUTHORIZED), "Loading an empty slot does not start one")
	runs.start_run()
	check(runs.data.chapter.id == &"chapter_02", "Migrated Campaign selection")
	runs.data.money = 19
	runs.data.hp = 12
	runs.data.owned_trinkets.append(&"flask")
	var original_entry: Dictionary = disk().campaign.chapter_checkpoint
	# Flatten the real, active town checkpoint exactly as v7 wrote it.
	var current := disk()
	var legacy: Dictionary = current.profile.duplicate(true)
	for key: String in ["highest_completed_chapter", "last_stand_personal_best", "unlock_flags"]:
		legacy.erase(key)
	legacy.save_version = 7
	legacy.checkpoint = runs.run_snapshot({}, &"")
	legacy.checkpoint.erase("encounter")
	legacy.checkpoint.erase("max_hp")
	legacy.selected_chapter_id = current.campaign.selected_chapter_id
	legacy.starting_loadout = current.campaign.starting_loadout
	runs.get_parent().free()
	file = FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	launch()
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == 190 and runs.data.hp == 12, "Active v7 checkpoint survives slot migration")
	original_entry = disk().campaign.chapter_checkpoint
	var bullet := runs.data.pouch[0]
	runs.data.set_packed_quantity(bullet, runs.data.copies_of(bullet) - 1)
	var first := runs.offered[0]
	runs.select_contract(first, runs.current)
	var campaign_before: Dictionary = disk().campaign
	check(original_entry == campaign_before.chapter_checkpoint and original_entry.money == 190, "Chapter entry survives subsequent encounter checkpoints")
	check(campaign_before.checkpoint.get("encounter", "") == "", "Campaign keeps the chapter entry during combat")
	if not BuildConfig.allows_last_stand():
		return
	check(runs.start_mode(Mode.LAST_STAND) == OK, "Switch out of a live Campaign encounter")
	var stand := runs.last_stand
	check(stand.money == 0 and not stand.pouch.is_empty() and stand.hp == stand.max_hp, "Fresh Last Stand uses an independent loadout")
	# The slot mirrors the live run; change the run itself.
	var live := runs.data
	live.money = 43
	live.hp = 7
	stand.encounters_completed = 9
	stand.xp_encounters = 9
	live.stand.cycle = 4
	live.pouch.assign([DuelCatalog.bullet_by_id("2"), DuelCatalog.bullet_by_id("2"), DuelCatalog.bullet_by_id("1")])
	live.set_packed_quantity(live.pouch[0], 1)
	live.owned_trinkets.append(&"badge")
	live.equipped_trinkets.append(&"badge")
	stand.statistics = {"shots": 23}
	check(runs.save_last_stand() == OK and disk().campaign == campaign_before and disk().last_stand.money == 43, "Saving Last Stand preserves Campaign exactly")
	live.money = -1
	check(runs.save_last_stand() == ERR_INVALID_DATA and disk().last_stand.money == 43, "Rejected update keeps last valid snapshot")
	live.money = 43
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.current is TownHub, "Campaign restores the chapter entry")
	check(runs.data.hp == 12 and runs.data.money == 190, "Campaign restores the migrated chapter resources")
	check(runs.save_last_stand() == ERR_UNAVAILABLE, "Inactive Last Stand session cannot write")
	stand.money = 888
	check(runs.load_mode(Mode.LAST_STAND) == OK and runs.last_stand.money == 43, "Old session references cannot change saved state")
	runs.last_stand.statistics.shots = 24
	runs.save_before_quit()

func restart() -> void:
	launch()
	var original := disk()
	if not BuildConfig.allows_last_stand():
		check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == 190, "Migrated campaign money survives restart")
		return
	check(runs.load_mode(Mode.LAST_STAND) == OK, "Restore Last Stand after application restart")
	var stand := runs.last_stand
	check(stand.hp == 7 and stand.money == 43 and stand.encounters_completed == 9 and stand.difficulty == 4, "Restored Last Stand progression and vitals")
	check(runs.current is TownHub and runs.data.stand.cycle == 4 and stand.statistics.shots == 24 and stand.pouch == PackedStringArray(["2", "2", "1"]) and "badge" in stand.equipped_trinkets, "Restored town, statistics and inventory")
	check(runs.data.packed_quantity(DuelCatalog.bullet_by_id("2")) == 1, "Last Stand restores partial stack")
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == 190 and "flask" in runs.data.owned_trinkets, "Both saves survive restart")
	check(runs.start_mode(Mode.LAST_STAND) == OK and runs.last_stand.money == 0 and runs.data.stand.cycle == 1 and runs.last_stand.encounters_completed == 0, "New Last Stand clears its slot")
	check(disk().campaign == original.campaign and disk().profile.last_stand_runs == original.profile.last_stand_runs + 1 and disk().profile.hunter_xp == original.profile.hunter_xp, "Replacing a Last Stand records it and preserves the Campaign")
	runs.last_stand.money = 5
	runs.last_stand.encounters_completed = 1
	check(runs.save_last_stand() == OK, "Save second Last Stand")
	var expected_stand: Dictionary = disk().last_stand
	check(runs.start_mode(Mode.CAMPAIGN) == ERR_ALREADY_EXISTS and runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == 190, "A new Campaign over an unfinished one needs confirmation")
	check(runs.start_mode(Mode.CAMPAIGN, true) == OK and runs.data.money == 0 and runs.data.chapter.id == &"chapter_01", "New Campaign starts from Chapter 1")
	check(disk().last_stand == expected_stand and runs.data.owned_trinkets.is_empty(), "Resetting Campaign preserves Last Stand")
	var profile := runs.campaign.data.profile
	check(profile.last_stand_personal_best == 9 and profile.highest_completed_chapter == 3 and profile.hunter_xp == 580 and profile.discovered_combo_ids == PackedStringArray(["FPP"]), "Personal best and career survive both resets")
