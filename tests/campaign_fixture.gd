class_name CampaignFixture
extends RefCounted

var directory := OS.get_cache_dir().path_join("bounty-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
var path := directory.path_join("campaign.json")

func game() -> Node:
	DirAccess.make_dir_recursive_absolute(directory)
	var main: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var instance := main.instantiate()
	instance.get_node("CampaignManager").save_path = path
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
