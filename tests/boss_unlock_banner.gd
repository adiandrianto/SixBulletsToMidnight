extends Node

var fixture := CampaignFixture.new()
var checks := 0
var failures := 0

func _ready() -> void:
	exercise.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func launch() -> RunManager:
	var game := fixture.game()
	add_child(game)
	return game.get_node("RunManager")

func close(runs: RunManager) -> void:
	runs.get_parent().queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func seed_save(setup: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	var saved := CampaignData.new()
	setup.call(saved.profile)
	check(SaveManager.new(fixture.path).save_campaign(saved) == OK, "Seed save")

func on_disk() -> CampaignData:
	return SaveManager.new(fixture.path).load_campaign()

func win_boss(runs: RunManager) -> void:
	runs.begin_encounter(runs.data.chapter.gang_leader)
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(true, 9, combat.duel.pouch)
	await get_tree().process_frame

func exercise() -> void:
	seed_save(func(p: HunterProfile) -> void:
		p.completed_chapter_ids = PackedStringArray(["chapter_01"])
		p.unlocked_chapter_ids = PackedStringArray(["chapter_01", "chapter_02"]))
	var runs := launch()
	runs.start_run(&"chapter_02")
	await win_boss(runs)
	var banner := runs.current.get_node("BossUnlockBanner")
	check(runs.current is RewardScreen and not runs.current.get_node("Margin").visible, "Boss reveal covers choices")
	check(banner.tiles[0].get_node("%Name").text == "Eject" and banner.tiles[1].get_node("%Name").text == "Luck of the Draw", "Chapter 2 pair")
	check(not banner.get_node("%Continue").visible, "Wait for the reveal")
	await get_tree().create_timer(1.6).timeout
	check(banner.get_node("%Continue").has_focus(), "Continue has focus")
	var pending: Dictionary = on_disk().campaign.checkpoint.pending
	check(pending.has("reveal"), "Save the pending reveal")
	await close(runs)
	runs = launch()
	runs.continue_campaign()
	banner = runs.current.get_node("BossUnlockBanner")
	check(on_disk().campaign.checkpoint.pending.options == pending.options, "Resume retains options")
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	Input.parse_input_event(accept)
	await get_tree().process_frame
	accept = accept.duplicate()
	accept.pressed = false
	Input.parse_input_event(accept)
	await get_tree().process_frame
	check(banner.ready_to_continue and not runs.current.get_node("Margin").visible, "First input finishes the animation without choosing a reward")
	banner.get_node("%Continue").pressed.emit()
	await get_tree().process_frame
	check(runs.current.get_node("Margin").visible and not runs.current.has_node("BossUnlockBanner"), "Dismiss once")
	check(runs.current.card_container.get_child(0).hit_area.has_focus(), "Reward has focus")
	await close(runs)
	runs = launch()
	runs.continue_campaign()
	check(runs.current is RewardScreen and not runs.current.has_node("BossUnlockBanner"), "Acknowledged reveal stays dismissed")
	runs.current.choice_requested.emit(AmmunitionRewards.SKIP)
	check(on_disk().campaign.checkpoint.pending.is_empty(), "Claim clears pending choice")
	await close(runs)
	runs = launch()
	runs.start_chapter(runs.campaign.chapters[1], true)
	await win_boss(runs)
	banner = runs.current.get_node("BossUnlockBanner")
	check("Available again" in banner.tiles[0].get_node("%Type").text and "Available again" in banner.tiles[1].get_node("%Type").text, "Repeat clear distinguishes regained tricks")
	check(banner.tiles.size() > 2 and banner.get_node("%Scroll").get_v_scroll_bar().visible, "Additional rank rewards scroll")
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	await get_tree().create_timer(2.5).timeout
	Input.parse_input_event(down)
	await get_tree().process_frame
	check(banner.get_node("%Scroll").scroll_vertical > 0, "Keyboard and controller can inspect further unlocks")
	down = down.duplicate()
	down.pressed = false
	Input.parse_input_event(down)
	await get_tree().process_frame
	await close(runs)
	seed_save(func(p: HunterProfile) -> void:
		p.unlocked_chapter_ids = PackedStringArray(["chapter_01", "chapter_06"]))
	runs = launch()
	runs.start_run(&"chapter_06")
	await win_boss(runs)
	check(runs.current is RunResult, "Final boss leads to results")
	banner = runs.current.get_node("BossUnlockBanner")
	check(banner.tiles[0].get_node("%Name").text == "Reverse Spin", "Final boss reward is shown")
	await get_tree().create_timer(1.6).timeout
	banner.dismiss()
	await get_tree().process_frame
	check(runs.current.get_node("Center").visible and runs.current.focus_target.has_focus(), "Campaign result regains focus")
	await close(runs)
	fixture.clean()
	print("Boss unlocks: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
