extends Node

func _ready() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var entry := runs.campaign.data.campaign.checkpoint.duplicate(true)
	assert(not entry.is_empty() and entry.encounter == "" and entry.pending.is_empty())
	runs.earn_money(100)
	runs.data.hp = 5
	runs.checkpoint({}, runs.offered[0].id)
	assert(runs.campaign.data.campaign.checkpoint == entry)
	runs.return_to_menu(runs.current)
	assert(runs.continue_campaign() == OK)
	assert(runs.data.hp == int(entry.hp) and runs.data.money == int(entry.money))
	var next := runs.campaign.chapters[1]
	runs.data.chapter = next
	runs.checkpoint()
	assert(runs.campaign.data.campaign.checkpoint.chapter == next.id)
	assert(runs.campaign.data.campaign.checkpoint == runs.campaign.data.campaign.chapter_checkpoint)
	# Load a pre-v10 wallet with both modes in progress, then save and reload.
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture.path))
	old.save_version = 9
	old.campaign.checkpoint.money = 46
	old.campaign.checkpoint.money_earned = 75
	old.campaign.chapter_checkpoint.money = 32
	old.profile.last_stand_last_run = {"money_earned": 35}
	old.last_stand = {"money": 12, "hp": 20, "max_hp": 25, "difficulty": 1,
		"encounters_completed": 2, "xp_encounters": 2, "hunt_xp_earned": 15,
		"pouch": [], "owned_trinkets": [], "equipped_trinkets": [], "tricks": [], "revolver": "",
		"statistics": {"money_earned": 25},
		"current_encounter": {"money": 12, "money_earned": 25, "pending": {"money": 8}}}
	var file := FileAccess.open(fixture.path, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var storage := SaveManager.new(fixture.path)
	var migrated := storage.load_campaign()
	assert(migrated.campaign.checkpoint.money == 460 and migrated.campaign.checkpoint.money_earned == 750)
	assert(migrated.campaign.chapter_checkpoint.money == 320)
	assert(migrated.profile.last_stand_last_run.money_earned == 350)
	assert(migrated.last_stand.money == 120 and migrated.last_stand.statistics.money_earned == 250)
	assert(migrated.last_stand.current_encounter.pending.money == 80 and migrated.last_stand.hunt_xp_earned == 15)
	assert(storage.save_campaign(migrated) == OK)
	var reloaded := storage.load_campaign()
	assert(reloaded.campaign.checkpoint.money == 460 and reloaded.last_stand.money == 120)
	game.free()
	fixture.clean()
	print("Chapter autosave passed")
	get_tree().quit()
