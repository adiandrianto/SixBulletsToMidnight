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
	game.free()
	fixture.clean()
	print("Chapter autosave passed")
	get_tree().quit()
