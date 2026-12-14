extends SceneTree

var failures := 0
var fixture := CampaignFixture.new()
var first: ChapterData
var second: ChapterData

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _initialize() -> void:
	exercise.call_deferred()

func launch() -> Node:
	var game := fixture.hunt()
	var campaign: CampaignManager = game.get_node("CampaignManager")
	campaign.chapters.assign([first, second])
	root.add_child(game)
	return game

func exercise() -> void:
	first = preload("uid://cxx0jvg3xf7ix").duplicate() as ChapterData  # res://campaign/chapters/chapter_01.tres
	second = ChapterData.new()
	second.id = &"fixture_02"
	second.assigned_contracts = first.assigned_contracts.duplicate()
	first.next_chapter_id = second.id
	var game := launch()
	var runs: RunManager = game.get_node("RunManager")
	var campaign := runs.campaign
	var initial := runs.data
	check(initial.chapter == first and campaign.data.profile.unlocked_chapter_ids == PackedStringArray([first.id]), "first chapter unlocked")
	runs.start_run(second.id)
	check(runs.data == initial and campaign.data.profile.total_attempts == 1, "locked chapter rejected")
	check(runs.offered.size() == 3 and runs.current.leader == first.gang_leader, "chapter supplies the board")
	initial.hunt_stage = initial.total_hunt_stages + 1
	# Completed preparation: both lieutenants fell at hunts 3 and 6.
	initial.defeated_lieutenant_ids.assign(initial.lieutenants.map(func(l: BountyData) -> StringName: return l.id))
	runs.current.contract_selected.emit(first.gang_leader)
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(true, 7, combat.duel.pouch)
	await process_frame
	check(runs.current is RewardScreen and initial.max_hp == 30 + RewardRules.BOSS_MAX_HP, "Boss win raises max HP and opens its reward")
	var boss_reward := runs.current as RewardScreen
	var trinkets_before := initial.owned_trinkets.size()
	var trinket_index := boss_reward.choices.find_custom(func(c: RewardChoice) -> bool: return c.kind == RewardChoice.Kind.TRINKET)
	check(boss_reward.choices.size() == RewardRules.BOSS_AMMO + 1 and trinket_index >= 0, "Boss offers rounds or a trinket")
	boss_reward.choice_requested.emit(trinket_index)
	await process_frame
	check(initial.owned_trinkets.size() == trinkets_before + 1, "Boss trinket claimed")
	check(int(campaign.data.campaign.chapter_checkpoint.get("max_hp", 0)) == initial.max_hp and campaign.data.campaign.chapter_checkpoint.owned_trinkets.size() == trinkets_before + 1,
		"Chapter entry saved after the boss reward")
	runs.run_finished.emit(initial)
	var loaded := SaveManager.new(fixture.path).load_campaign()
	check(loaded.profile.total_attempts == 1 and loaded.profile.total_victories == 0, "Chapter win keeps the campaign active")
	check(loaded.profile.completed_chapter_ids == PackedStringArray([first.id]) and second.id in loaded.profile.unlocked_chapter_ids, "successor unlocked")
	var successor := runs.data
	check(successor == initial and successor.chapter == second and runs.current is TownHub, "The successor town opens in the same run")
	runs.run_finished.emit(initial)
	check(campaign.data.profile.total_victories == 0, "stale result ignored during active campaign")
	var entry := loaded.campaign.chapter_checkpoint
	var entry_pouch := successor.pouch.duplicate()
	runs.current.contract_selected.emit(runs.offered[0])
	combat = runs.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame
	check(runs.current is RunResult and runs.data.status == RunData.Status.DEFEAT, "defeat result")
	loaded = SaveManager.new(fixture.path).load_campaign()
	check(loaded.profile.total_attempts == 1 and loaded.profile.total_victories == 0 and second.id not in loaded.profile.completed_chapter_ids, "defeat retains progression")
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	check(runs.data != successor and runs.data.chapter == second and runs.data.hp == int(entry.hp), "Retry restores the chapter entry HP")
	var campaign_xp := campaign.data.profile.hunter_xp
	runs.data.money = 999
	runs.data.pouch.clear()
	runs.data.shop_stock[0].sold = true
	campaign.data.profile.unlocked_ammunition_ids.append("1")
	campaign.data.profile.unlocked_trinket_ids.append("flask")
	var saved_pouch := PackedStringArray()
	for bullet in DuelCatalog.starting_pouch():
		saved_pouch.append(str(bullet.id))
	campaign.data.campaign.starting_loadout["pouch"] = saved_pouch
	campaign.data.profile.mastery_progress["flask"] = 3
	campaign.data.profile.unlocked_revolver_ids.append("fixture")
	campaign.data.profile.unlocked_trick_ids.append("eject")
	campaign.data.profile.completed_onboarding_milestones.append("fixture")
	campaign.data.emit_changed()
	game.free()
	game = launch()
	runs = game.get_node("RunManager")
	loaded = runs.campaign.data
	check(loaded.profile.total_attempts == 2 and loaded.profile.total_victories == 0, "Restart resumes the retry")
	check(loaded.profile.hunter_xp == int(campaign_xp) and loaded.profile.hunter_rank >= 1 and loaded.save_version == CampaignData.VERSION, "initialized progression")
	check(loaded.profile.unlocked_ammunition_ids.has("1") and loaded.profile.unlocked_revolver_ids.has("fixture") and loaded.profile.unlocked_trick_ids.has("eject") and loaded.profile.completed_onboarding_milestones.has("fixture"), "permanent ID fields round-trip")
	check(runs.data.chapter == second and runs.data.money == int(entry.money) and first.gang_leader.id in runs.data.completed_ids and runs.data.pouch == entry_pouch and not runs.data.shop_stock[0].sold, "Restart restores the checkpoint without unsaved changes")
	check(loaded.profile.unlocked_trinket_ids.has("flask") and loaded.profile.mastery_progress.get("flask") == 3 and loaded.campaign.starting_loadout.get("pouch") == saved_pouch, "reserved progression fields round-trip")
	runs.start_chapter(first)
	check(runs.data.chapter == first and runs.data != initial and runs.data.hunt_stage == 1 and runs.data.owned_trinkets.is_empty(), "completed chapter can be replayed with a fresh run")
	game.free()
	check_bad_saves()
	fixture.clean()
	print("Campaign failures: ", failures)
	quit(int(failures > 0))

func write_payload(payload: String) -> void:
	var file := FileAccess.open(fixture.path, FileAccess.WRITE)
	file.store_string(payload)
	file.close()

func check_bad_saves() -> void:
	var storage := SaveManager.new(fixture.path)
	var snapshot := CampaignData.new()
	snapshot.profile.total_attempts = 41
	check(storage.save_campaign(snapshot) == OK, "write backup source")
	snapshot.profile.total_attempts += 1
	check(storage.save_campaign(snapshot) == OK, "rotate previous save")
	write_payload("{truncated")
	check(storage.load_campaign().profile.total_attempts == 41, "corrupt primary recovers previous save")
	check(storage.load_campaign().profile.total_attempts == 41, "missing primary recovers previous save")
	for payload: String in ['{"save_version":1}', '{broken', '{"save_version":1,"total_attempts":"bad"}', '{"save_version":1,"unlocked_chapter_ids":[false]}']:
		fixture.clean()
		DirAccess.make_dir_recursive_absolute(fixture.directory)
		write_payload(payload)
		var game := launch()
		var campaign: CampaignManager = game.get_node("CampaignManager")
		check(campaign.data.profile.total_attempts == 1 and campaign.data.profile.total_victories == 0 and campaign.data.profile.unlocked_chapter_ids.has(first.id), "safe defaults for missing or damaged fields")
		game.free()
	write_payload('{"save_version":1,"total_attempts":9,"unlocked_chapter_ids":["legacy"]}')
	var migrated := storage.load_campaign()
	check(migrated.save_version == CampaignData.VERSION and migrated.profile.total_attempts == 9 and "legacy" in migrated.profile.unlocked_chapter_ids and migrated.campaign.starting_loadout.is_empty(), "version 1 progress retained")
	write_payload('{"save_version":2,"hunter_xp":250,"unlocked_chapter_ids":["chapter_01"],"unlocked_ammunition_ids":["1","3"],"unlocked_trick_ids":["quick_load"]}')
	var v2 := storage.load_campaign()
	check(v2.campaign.checkpoint.is_empty() and v2.profile.hunter_xp == 250 and "3" in v2.profile.unlocked_ammunition_ids and "quick_load" in v2.profile.unlocked_trick_ids, "version 2 unlocks kept")
	write_payload('{"save_version":3,"money":345}')
	check(storage.load_campaign().campaign.checkpoint.is_empty(), "Legacy savings cannot fund an attempt")
	var newer := '{"save_version":%d,"future_field":true}' % (CampaignData.VERSION + 1)
	write_payload(newer)
	var game := launch()
	check(FileAccess.get_file_as_string(fixture.path) == newer, "newer save preserved")
	game.free()
