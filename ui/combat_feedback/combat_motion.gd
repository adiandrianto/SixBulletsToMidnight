@tool
class_name CombatMotion
extends RefCounted

## CombatScreen's feedback library also drives transient targets. The clock can
## pause between shots or run through hit-stop while the player samples the clip.
const LIBRARY := preload("uid://dgueli8kcjlq2")  # res://ui/combat_feedback/combat_effects.tres

static func length(clip: StringName) -> float:
	return LIBRARY.get_animation(clip).length

static func float_control(clock: Tween, target: Control, clip: StringName) -> void:
	var start := target.position
	append(clock, target, clip, func(p: Node2D) -> void:
		target.position = start + p.position
		target.scale = p.scale
		target.modulate.a = p.modulate.a)

static func append(clock: Tween, owner: Node, clip: StringName, apply_pose: Callable, time_multiplier := 1.0) -> void:
	var key := "Timeline_" + String(clip)
	var player := owner.get_node_or_null(key) as AnimationPlayer
	if not player:
		player = AnimationPlayer.new()
		player.name = key
		player.root_node = NodePath(".")
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var preview := Node2D.new()
		preview.name = "FeedbackPreview"
		player.add_child(preview)
		var pose := Node2D.new()
		pose.name = "MotionPreview"
		pose.hide()
		preview.add_child(pose)
		player.add_animation_library(&"", LIBRARY)
		owner.add_child(player, false, Node.INTERNAL_MODE_BACK)
		player.assigned_animation = clip
	var pose := player.get_node("FeedbackPreview/MotionPreview") as Node2D
	var duration := length(clip)
	clock.tween_method(func(time: float) -> void:
		player.seek(time, true)
		apply_pose.call(pose), 0.0, duration, duration * time_multiplier)
