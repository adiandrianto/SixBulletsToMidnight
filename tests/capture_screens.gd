extends SceneTree
# Dev tool, not a test: renders the Hideout and every Town service to PNG.
# xvfb-run godot --path . --rendering-driver opengl3 --resolution 480x270 --script res://tests/capture_screens.gd
# with SHOT_DIR set to an output folder.
var out := OS.get_environment("SHOT_DIR")
func _initialize() -> void:
	run.call_deferred()
func snap(name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func run() -> void:
	root.size = Vector2i(480, 270)
	var fixture := CampaignFixture.new()
	var career := CampaignData.new()
	career.hunter_xp = 260
	career.money = 185
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	SaveManager.new(fixture.path).save_campaign(career)
	var game := fixture.game()
	root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	await snap("hideout")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	runs.data.favors = 9
	runs.data.hp = 31
	runs.data.hunt_stage = 3
	runs.data.defeated_lieutenant_ids.clear()
	runs.data.offers_generated = false
	runs.show_town()
	var town := runs.current as TownHub
	for tab in 5:
		town.navigation.current_tab = tab
		await snap("town_%d" % tab)
	runs.data.hunt_stage = 4
	runs.data.offers_generated = false
	runs.show_town()
	await snap("town_board_regular")
	game.free()
	fixture.clean()
	quit()
