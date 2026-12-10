extends Node

## Runs a SceneTree test script (extends SceneTree, _initialize) inside a normal
## scene so project autoloads (UiSfx, Music, FeedbackManager) exist. Godot 4.7
## does not create autoloads for --script, so those suites cannot compile there.
## godot --headless --path . res://tests/script_host.tscn -- res://tests/<suite>.gd

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("script_host: pass the test script after --")
		get_tree().quit(1)
		return
	var script: Script = load(args[0])
	var tree := get_tree()
	tree.set_script(script)
	if tree.has_method("_initialize"):
		tree.call("_initialize")
	queue_free()
