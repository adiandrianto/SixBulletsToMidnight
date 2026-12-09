extends Node

const COMBAT := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn

var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("run_checks")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func wait_for(predicate: Callable, frames := 240) -> bool:
	for i in frames:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false

func run_checks() -> void:
	var screen := COMBAT.instantiate() as CombatScreen
	screen.spin_seconds = 0.1
	screen.turn_banner_seconds = 0.0
	add_child(screen)
	var clip := screen.hand_animation.get_animation(&"shoot_transition")
	check(clip != null and clip.length > 0.0, "Editable shooting transition is missing")
	check(clip.find_track(NodePath("RevolverPanel/Visual:position"), Animation.TYPE_VALUE) >= 0, "Revolver movement is not editable in AnimationPlayer")
	check(clip.find_track(NodePath("RevolverPanel/Visual:texture"), Animation.TYPE_VALUE) >= 0 and clip.find_track(NodePath("RevolverPanel/Visual/LeftHand:visible"), Animation.TYPE_VALUE) >= 0, "Sprite swap and hand visibility are not editable in AnimationPlayer")
	var shots: Array[ShotRecord] = []
	screen.duel.shot_resolved.connect(func(shot: ShotRecord, _combo: ComboDefinition) -> void: shots.append(shot))
	screen.launch(DuelCatalog.ENEMIES[0], 40, 7)
	screen.duel.enemy_hp = 1000
	screen.duel.debug_next_chamber = 0
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return screen.hand_animation.current_animation == &"shoot_transition" and screen.revolver_panel.position.y > screen.revolver_rest_position.y), "AnimationPlayer did not lower the revolver")
	check(shots.is_empty(), "A shot fired before the transition finished")
	check(await wait_for(func() -> bool: return screen.revolver_firing), "AnimationPlayer did not switch to the shooting view")
	check(screen.revolver_panel.texture == screen.REVOLVER_SHOOT_TEXTURE and not screen.spinning_hand.visible and not screen.wheel.visible, "Shooting sprite and hand did not switch at the clip key")
	check(await wait_for(func() -> bool: return not shots.is_empty()), "Shooting did not resume after the clip")
	check(screen.revolver_panel.position.is_equal_approx(screen.revolver_rest_position), "A bullet fired before the revolver rose")
	screen.restart()
	screen.duel.debug_next_chamber = 0
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return screen.hand_animation.current_animation == &"shoot_transition" and screen.revolver_panel.position.y > screen.revolver_rest_position.y), "Second transition did not start")
	screen.restart()
	await get_tree().process_frame
	check(not screen.hand_animation.is_playing() and screen.revolver_panel.position.is_equal_approx(screen.revolver_rest_position) and screen.spinning_hand.visible, "Restart did not reset the editable transition")
	screen.queue_free()
	await get_tree().process_frame
	print("Shoot transition checks: %d, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
