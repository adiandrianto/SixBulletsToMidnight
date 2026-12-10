## Dev tool, not a test: renders the main menu, collection tabs, towns and result
## screens to PNG. xvfb-run godot --path . --rendering-driver opengl3
## --resolution 480x270 res://tests/capture_ui.tscn  (SHOT_DIR = output folder)
extends Node
var out := OS.get_environment("SHOT_DIR")
var fixture := CampaignFixture.new()

func _ready() -> void:
	run.call_deferred()

func snap(name: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))

func seed_profile(setup: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	for f in DirAccess.get_files_at(fixture.directory):
		DirAccess.remove_absolute(fixture.directory.path_join(f))
	var career := CampaignData.new()
	setup.call(career.profile)
	SaveManager.new(fixture.path).save_campaign(career)

func launch() -> RunManager:
	var game := fixture.game()
	get_tree().root.add_child(game)
	return game.get_node("RunManager")

func close(runs: RunManager) -> void:
	runs.get_parent().free()
	await get_tree().process_frame

func fight(runs: RunManager, contract: BountyData, won: bool) -> void:
	if contract != runs.data.chapter.gang_leader and contract not in runs.data.lieutenants:
		runs.data.current_offers.assign([contract])
	runs.current.contract_selected.emit(contract)
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(won, 9 if won else 0, combat.duel.pouch)
	await get_tree().process_frame
	if runs.current is RewardScreen and won:
		(runs.current as RewardScreen).choice_requested.emit(-1)

func stand_step(runs: RunManager, won := true) -> void:
	var run := runs.data
	var step := run.stand.next_step(run)
	var contract: BountyData = runs.offered[0] if step == 0 else (run.lieutenants[run.defeated_lieutenant_ids.size()] if step == 1 else run.chapter.gang_leader)
	await fight(runs, contract, won)

func run() -> void:
	get_window().size = Vector2i(480, 270)
	seed_profile(func(p: HunterProfile) -> void: p.hunter_xp = 260)
	var runs := launch()
	await snap("01_menu_fresh")
	var home := runs.current as HuntersHideout
	home.navigation.item_selected.emit(4)
	var tabs: TabBar = home.module.get_node("%Tabs")
	for i in 4:
		tabs.current_tab = i
		await snap("02_collection_%d" % i)
	(home.get_node("%StartHunt") as Button).pressed.emit()
	await snap("03_town_ch1")
	await fight(runs, runs.offered[0], false)
	await snap("04_result_campaign_defeat")
	await close(runs)
	# Campaign victory from Chapter 6.
	seed_profile(func(p: HunterProfile) -> void:
		p.hunter_xp = 380
		p.unlocked_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03", "chapter_04", "chapter_05", "chapter_06"])
		p.completed_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03", "chapter_04", "chapter_05"]))
	runs = launch()
	runs.start_chapter(runs.campaign.find_chapter(&"chapter_06"))
	for elite in runs.data.lieutenants:
		runs.data.regular_bounty_wins = maxi(runs.data.regular_bounty_wins, elite.enemy.required_bounty_wins)
		await fight(runs, elite, true)
	await snap("05_town_ch6_boss_ready")
	await fight(runs, runs.data.chapter.gang_leader, true)
	await snap("06_result_campaign_victory")
	(runs.current.get_node("%Return") as Button).pressed.emit()
	await snap("07_menu_after_victory")
	runs.start_last_stand()
	await snap("08_town_last_stand")
	for i in 3:
		await stand_step(runs)
	await snap("09_town_last_stand_elite_due")
	(runs.current.get_node("%MenuButton") as Button).pressed.emit()
	home = runs.current as HuntersHideout
	home.navigation.item_selected.emit(0)
	await snap("10_menu_last_stand_suspended")
	home.last_stand_button.pressed.emit()
	for i in 6:
		await stand_step(runs)
	await stand_step(runs, false)
	await snap("11_result_last_stand")
	await close(runs)
	fixture.clean()
	get_tree().quit()
