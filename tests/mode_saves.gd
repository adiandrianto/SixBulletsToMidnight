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
	game.get_node("CampaignManager").save_path = save_path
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
		"unlocked_ammunition_ids": ["1"], "discovered_combo_ids": ["AA"],
		"selected_chapter_id": "chapter_02"}))
	file.close()
	launch()
	var profile := runs.campaign.data.profile
	check(profile.highest_completed_chapter == 3 and "last_stand" in profile.unlock_flags, "Historical milestones migrate")
	check(profile.hunter_xp == 580 and profile.hunter_rank == 3 and "AA" in profile.discovered_combo_ids, "Profile survives migration")
	check(disk().last_stand == null and not disk().profile.has("money") and not disk().profile.has("starting_loadout"), "No gameplay wallet in profile")
	check(runs.load_mode(Mode.LAST_STAND) == ERR_DOES_NOT_EXIST, "Loading an empty slot does not start one")
	runs.start_run()
	check(runs.data.chapter.id == &"chapter_02", "Migrated Campaign selection")
	runs.data.money = 19
	runs.data.hp = 12
	runs.data.owned_trinkets.append(&"flask")
	var original_entry: Dictionary = disk().campaign.chapter_checkpoint
	# Flatten the real, active town checkpoint exactly as v7 wrote it.
	runs.checkpoint()
	var current := disk()
	var legacy: Dictionary = current.profile.duplicate(true)
	for key: String in ["highest_completed_chapter", "last_stand_personal_best", "unlock_flags"]:
		legacy.erase(key)
	legacy.save_version = 7
	legacy.checkpoint = current.campaign.checkpoint
	legacy.checkpoint.erase("encounter")
	legacy.checkpoint.erase("max_hp")
	legacy.selected_chapter_id = current.campaign.selected_chapter_id
	legacy.starting_loadout = current.campaign.starting_loadout
	runs.get_parent().free()
	file = FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	launch()
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == 19 and runs.data.hp == 12, "Active v7 checkpoint survives slot migration")
	original_entry = disk().campaign.chapter_checkpoint
	var first := runs.offered[0]
	runs.select_contract(first, runs.current)
	var campaign_before: Dictionary = disk().campaign
	check(original_entry == campaign_before.chapter_checkpoint and original_entry.money == 19, "Chapter entry survives subsequent encounter checkpoints")
	check(campaign_before.checkpoint.encounter == first.id, "Encounter entry checkpoint")
	check(runs.start_mode(Mode.LAST_STAND) == OK, "Switch out of a live Campaign encounter")
	var stand := runs.last_stand
	check(stand.money == 0 and not stand.pouch.is_empty() and stand.hp == stand.max_hp, "Fresh Last Stand uses an independent loadout")
	stand.money = 43
	stand.hp = 7
	stand.encounters_completed = 9
	stand.difficulty = 4
	stand.pouch = PackedStringArray(["2", "2", "1"])
	stand.owned_trinkets.append("badge")
	stand.equipped_trinkets.append("badge")
	stand.current_encounter = {"id": "gambler", "turn": 2}
	stand.statistics = {"shots": 23}
	check(runs.save_last_stand() == OK and disk().campaign == campaign_before, "Saving Last Stand preserves Campaign exactly")
	stand.money = -1
	check(runs.save_last_stand() == ERR_INVALID_DATA and disk().last_stand.money == 43, "Rejected update keeps last valid snapshot")
	stand.money = 43
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.current is CombatScreen, "Campaign restores the interrupted encounter")
	check(runs.data.active_contract.id == first.id and runs.data.hp == 12 and runs.data.money == 19, "Campaign combat resumes with the same resources")
	check(runs.save_last_stand() == ERR_UNAVAILABLE, "Inactive Last Stand session cannot write")
	stand.money = 888
	check(runs.load_mode(Mode.LAST_STAND) == OK and runs.last_stand.money == 43, "Old session references cannot change saved state")
	runs.last_stand.statistics.shots = 24
	runs.save_before_quit()

func restart() -> void:
	launch()
	var original := disk()
	check(runs.load_mode(Mode.LAST_STAND) == OK, "Restore Last Stand after application restart")
	var stand := runs.last_stand
	check(stand.hp == 7 and stand.money == 43 and stand.encounters_completed == 9 and stand.difficulty == 4, "Restored Last Stand progression and vitals")
	check(stand.current_encounter.turn == 2 and stand.statistics.shots == 24 and stand.pouch == PackedStringArray(["2", "2", "1"]) and "badge" in stand.equipped_trinkets, "Restored encounter, statistics and inventory")
	check(runs.load_mode(Mode.CAMPAIGN) == OK and runs.data.money == 19 and "flask" in runs.data.owned_trinkets, "Both saves survive restart")
	check(runs.start_mode(Mode.LAST_STAND) == OK and runs.last_stand.money == 0 and runs.last_stand.current_encounter.is_empty(), "New Last Stand clears its slot")
	check(disk().campaign == original.campaign and disk().profile == original.profile, "Resetting Last Stand preserves Campaign and profile")
	runs.last_stand.money = 5
	runs.last_stand.encounters_completed = 1
	check(runs.save_last_stand() == OK, "Save second Last Stand")
	var expected_stand: Dictionary = disk().last_stand
	check(runs.start_mode(Mode.CAMPAIGN) == OK and runs.data.money == 0 and runs.data.chapter.id == &"chapter_01", "New Campaign starts from Chapter 1")
	check(disk().last_stand == expected_stand and runs.data.owned_trinkets.is_empty(), "Resetting Campaign preserves Last Stand")
	var profile := runs.campaign.data.profile
	check(profile.last_stand_personal_best == 9 and profile.highest_completed_chapter == 3 and profile.hunter_xp == 580 and "AA" in profile.discovered_combo_ids, "Personal best and career survive both resets")
