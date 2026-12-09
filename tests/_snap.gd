extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	root.size = Vector2i(480, 270)
	var fixture := CampaignFixture.new()
	var career := CampaignData.new()
	career.money = 245
	career.hunter_xp = 120
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	SaveManager.new(fixture.path).save_campaign(career)
	var game := fixture.game()
	root.add_child(game)
	for i in 6:
		await process_frame
	var hideout := (game.get_node("RunManager") as RunManager).current as HuntersHideout
	hideout.budget_spin.value = 60
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/home/claude/shots/hideout_budget.png")
	print("min size ", hideout.get_node("Layout").get_combined_minimum_size())
	(hideout.get_node("%StartHunt") as Button).pressed.emit()
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/home/claude/shots/town_cash.png")
	game.free()
	fixture.clean()
	quit()
