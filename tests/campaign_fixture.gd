class_name CampaignFixture
extends RefCounted

var directory := OS.get_cache_dir().path_join("bounty-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
var path := directory.path_join("campaign.json")
## Most suites test the game past its first Campaign, so the Chapter 1
## tutorial counts as done. Set true to play it (tests/campaign_tutorial.gd).
var tutorial := false
## Chapter intro scenes count as seen, so a new chapter opens straight on its
## town. Set true to play them (tests/chapter_intro.gd).
var intros := false

func game() -> Node:
	DirAccess.make_dir_recursive_absolute(directory)
	var main: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var instance := main.instantiate()
	var campaign: CampaignManager = instance.get_node("CampaignManager")
	campaign.save_path = path
	if not tutorial:
		campaign.ready.connect(func() -> void: CampaignTutorial.mark_complete(campaign.data.profile), CONNECT_ONE_SHOT)
	(instance.get_node("RunManager") as RunManager).play_story = intros
	if not intros:
		campaign.ready.connect(func() -> void:
			for chapter in campaign.chapters:
				ChapterIntroScreen.mark_seen(campaign.data.profile, chapter), CONNECT_ONE_SHOT)
	return instance

func hunt() -> Node:
	var instance := game()
	var runs: RunManager = instance.get_node("RunManager")
	instance.ready.connect(func() -> void: (runs.current.get_node("%StartHunt") as Button).pressed.emit(), CONNECT_ONE_SHOT)
	return instance

func clean() -> void:
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
