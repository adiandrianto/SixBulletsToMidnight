extends SceneTree

func _initialize() -> void:
	smoke.call_deferred()

func smoke() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	root.add_child(game)
	await process_frame
	var manager: RunManager = game.get_node("RunManager")
	var launched := manager.current is HuntersHideout and manager.data == null and FileAccess.file_exists(fixture.path)
	game.free()
	fixture.clean()
	quit(0 if launched else 1)
