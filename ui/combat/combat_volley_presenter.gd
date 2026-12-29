class_name CombatVolleyPresenter
extends Node

## Turn flow on screen: the attack layout, cylinder spin, each shot of the
## volley, the revolver's firing pose, holds after impacts, turn banners and
## the hand-off to the enemy turn and back. The Duel decides what happens;
## this paces when the screen shows it.

const ATTACK_UI_ANIMATION := &"ui/attack_ui"
const REVOLVER_SHOOT_TEXTURE := preload("uid://bfwyudgbnwiyw")  # res://ui/revolver_shoot.png
const REVOLVER_FLASH_TEXTURE := preload("uid://h2vnkmtfpr0k")  # res://ui/revolver_flash.png

var screen: CombatScreen
var spin_tween: Tween
var spin_started := false
var pending_spin_start_angle := 0.0
var pending_spin_angles: Array[float] = []
var spin_rotation_finished := false
var next_shot_hold := 0.0
var spin_animation_pause_finished := false
var reload_tween: Tween
## Bumping this cancels any pending resume from a volley hold.
var volley_hold_id := 0
## Bumping this cancels every pending step of the current turn sequence.
var turn_sequence_id := 0
var turn_banner_tween: Tween
var attack_presentation_active := false
var attack_ui_returning := false
var attack_disabled_controls: Dictionary = {}
var revolver_style: StyleBoxTexture
var revolver_idle_texture: Texture2D
var revolver_flash_tween: Tween
var revolver_flash_player: AnimationPlayer
var revolver_firing := false
var revolver_rest_position: Vector2
var finish_material := ShaderMaterial.new()
var wheel_material := ShaderMaterial.new()
var recoil := Vector2.ZERO

var duel: Duel:
	get: return screen.duel
var hand_animation: AnimationPlayer:
	get: return screen.hand_animation


func _init(owner_screen: CombatScreen) -> void:
	screen = owner_screen
	name = "VolleyPresenter"


## Captures the revolver's resting look. Called from the screen's _ready,
## which also connects the Duel signals in their presentation order.
func setup() -> void:
	finish_material.shader = preload("res://ui/combat/revolver_finish.gdshader")
	screen.revolver_panel.material = finish_material
	wheel_material.shader = preload("res://ui/combat/cylinder_glint.gdshader")
	screen.cylinder_art.material = wheel_material
	revolver_idle_texture = screen.revolver_panel.texture
	revolver_rest_position = screen.revolver_panel.position

## Cancels everything queued for the current turn and returns to rest.
func reset_for_launch() -> void:
	finish_material.set_shader_parameter("finish", duel.revolver.finish)
	wheel_material.set_shader_parameter("sweep", -90.0)
	wheel_material.set_shader_parameter("lock_light", 0.0)
	set_attack_presentation(false, true)
	turn_sequence_id += 1
	reset_revolver()
	if turn_banner_tween:
		turn_banner_tween.kill()
		turn_banner_tween = null
	screen.turn_label.hide()
	if spin_tween:
		spin_tween.kill()
	screen.spin_sfx.stop()
	screen.shot_sfx.stop()
	screen.misfire_sfx.stop()
	screen.combo_sfx.stop()
	reset_reload_feedback()
	set_wheel_angle(0)
	screen.pointer.modulate = Color.WHITE


# --- Attack layout --------------------------------------------------------------

func update_attack_presentation(state: Duel.State) -> void:
	if state in [Duel.State.PLAYER_PREPARATION, Duel.State.VICTORY, Duel.State.DEFEAT]:
		set_attack_presentation(false, state != Duel.State.PLAYER_PREPARATION)


func set_attack_presentation(active: bool, immediate := false) -> void:
	if attack_presentation_active == active and not immediate:
		return
	attack_presentation_active = active
	if active:
		screen.volley_hud.show()
		attack_ui_returning = false
		if attack_disabled_controls.is_empty():
			# The animation owns movement; these roots own only input suppression.
			for node in screen.attack_input_roots():
				if node.visible:
					disable_attack_controls(node)
		hand_animation.play(ATTACK_UI_ANIMATION)
		hand_animation.advance(0.0)
		return
	if immediate:
		attack_ui_returning = false
		hand_animation.play(ATTACK_UI_ANIMATION)
		hand_animation.seek(0.0, true)
		hand_animation.stop()
		restore_attack_controls()
	elif not attack_disabled_controls.is_empty():
		attack_ui_returning = true
		hand_animation.play_backwards(ATTACK_UI_ANIMATION)


func on_attack_ui_animation_finished(animation_name: StringName) -> void:
	if animation_name != ATTACK_UI_ANIMATION:
		return
	if attack_ui_returning:
		attack_ui_returning = false
		screen.volley_hud.hide()
		restore_attack_controls()
	elif attack_presentation_active and duel.state == Duel.State.SPINNING and not pending_spin_angles.is_empty():
		hand_animation.play(&"cylinder_spin")


func disable_attack_controls(root: Control) -> void:
	var controls: Array[Node] = [root]
	controls.append_array(root.find_children("*", "Control", true, false))
	for child in controls:
		var control := child as Control
		if attack_disabled_controls.has(control):
			continue
		attack_disabled_controls[control] = [control.mouse_filter, control.focus_mode]
		if control.has_focus():
			control.release_focus()
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		control.focus_mode = Control.FOCUS_NONE


func restore_attack_controls() -> void:
	for control in attack_disabled_controls:
		if is_instance_valid(control):
			control.mouse_filter = attack_disabled_controls[control][0]
			control.focus_mode = attack_disabled_controls[control][1]
	attack_disabled_controls.clear()


# --- Spin ------------------------------------------------------------------------

func animate_spin(index: int) -> void:
	reset_revolver()
	screen.banner.text = ""
	screen.pointer.modulate = Color.WHITE
	var wheel := screen.wheel
	var center := wheel.get_global_transform() * wheel.pivot_offset
	var previous_direction := chamber_direction(index, center)
	var pointer_direction := screen.pointer.get_global_transform() * (screen.pointer.size / 2) - center
	var start_angle := wheel.rotation
	var step := -1.0 if duel.reverse_spin else 1.0
	var angle := start_angle - step * (TAU * screen.cylinder_spin_count + fposmod(step * pointer_direction.angle_to(previous_direction), TAU))
	var angles: Array[float] = [angle]
	for chamber_index in duel.volley_chambers(index).slice(1):
		var direction := chamber_direction(chamber_index, center)
		angle -= step * fposmod(step * previous_direction.angle_to(direction), TAU)
		angles.append(angle)
		previous_direction = direction
	if screen.spin_seconds <= 0:
		set_wheel_angle(wrapf(angle, -PI, PI))
		duel.resolve_spin()
		reset_revolver()
		return
	spin_rotation_finished = false
	spin_animation_pause_finished = false
	spin_started = false
	pending_spin_start_angle = start_angle
	pending_spin_angles = angles
	set_attack_presentation(true)


## Called by a Call Method key in the cylinder_spin animation (via the screen).
func start_cylinder_spin() -> void:
	if spin_started or duel.state != Duel.State.SPINNING or pending_spin_angles.is_empty():
		return
	spin_started = true
	var angles := pending_spin_angles.duplicate()
	pending_spin_angles.clear()
	spin_tween = screen.create_tween()
	wheel_material.set_shader_parameter("slot", screen.chambers[duel.selected].position + screen.chambers[duel.selected].pivot_offset)
	append_wheel_motion(&"wheel_spin", pending_spin_start_angle, angles[0], TAU, screen.spin_seconds / CombatMotion.length(&"wheel_spin"))
	spin_tween.tween_callback(finish_spin_rotation)
	var direction := signf(angles[0] - pending_spin_start_angle)
	spin_tween.tween_method(func(t: float) -> void:
		set_wheel_angle(angles[0] + direction * 0.095 * sin(t * TAU) * (1.0 - t))
		wheel_material.set_shader_parameter("lock_light", sin(t * PI)), 0.0, 1.0, CombatMotion.length(&"spin_settle"))
	spin_tween.tween_callback(screen.pointer.hide)
	spin_tween.tween_callback(play_shoot_transition)
	spin_tween.tween_callback(begin_player_shooting)
	for i in angles.size():
		if i > 0:
			append_wheel_motion(&"chamber_step", angles[i - 1], angles[i], TAU / 6.0, screen.chamber_step_seconds / CombatMotion.length(&"chamber_step"))
		if i == angles.size() - 1:
			# Final-shot damage and combo rewards resolve in the same callback.
			spin_tween.tween_callback(fire_final_shot)
		else:
			var hold := CombatMotion.length(&"first_shot_hold" if i == 0 else &"shot_hold")
			spin_tween.tween_callback(fire_volley_shot.bind(hold))
			spin_tween.tween_callback(wait_before_next_chamber)
			spin_tween.tween_callback(func() -> void: screen.pointer.modulate = Color.WHITE)
	screen.spin_sfx.play()


func append_wheel_motion(clip: StringName, start: float, end: float, preview_angle: float, duration_scale: float) -> void:
	CombatMotion.append(spin_tween, screen.wheel, clip, func(p: Node2D) -> void:
		if clip == &"wheel_spin":
			wheel_material.set_shader_parameter("sweep", lerpf(-80.0, 80.0, p.rotation / preview_angle))
		set_wheel_angle(lerpf(start, end, p.rotation / preview_angle)), duration_scale)


func on_cylinder_spin_finished(animation_name: StringName) -> void:
	if animation_name != &"cylinder_spin":
		return
	var sequence_id := turn_sequence_id
	await screen.get_tree().create_timer(CombatMotion.length(&"post_spin_hold"), true, false, true).timeout
	if sequence_id == turn_sequence_id and duel.state == Duel.State.SPINNING and spin_tween and spin_tween.is_valid():
		spin_animation_pause_finished = true
		resume_after_spin()


func finish_spin_rotation() -> void:
	screen.spin_sfx.stop()
	spin_rotation_finished = true
	spin_tween.pause()
	resume_after_spin()


func resume_after_spin() -> void:
	if spin_rotation_finished and spin_animation_pause_finished and spin_tween and spin_tween.is_valid():
		spin_tween.play()


func set_wheel_angle(angle: float) -> void:
	screen.wheel.rotation = angle
	for chamber in screen.chambers:
		chamber.rotation = -angle


func chamber_direction(index: int, center: Vector2) -> Vector2:
	var chamber := screen.chambers[index]
	return chamber.get_global_transform() * chamber.pivot_offset - center


# --- Shots -------------------------------------------------------------------------

func begin_player_shooting() -> void:
	duel.begin_shot_sequence()


func play_shoot_transition() -> void:
	var sequence_id := turn_sequence_id
	spin_tween.pause()
	hand_animation.play(&"shoot_transition")
	hand_animation.advance(0.0)
	var finished_animation: StringName = await hand_animation.animation_finished
	if finished_animation == &"shoot_transition" and sequence_id == turn_sequence_id and spin_tween and spin_tween.is_valid():
		spin_tween.play()


## Called by a Call Method key in the shoot animation (via the screen).
func equip_shooting_revolver() -> void:
	revolver_firing = true
	screen.pointer.hide()
	screen.first_shot_marker.hide()


## Fires the next shot; if it was lethal, skip the rest of the volley animation.
func fire_volley_shot(base_hold: float) -> void:
	var target := duel.focus
	next_shot_hold = base_hold
	if not duel.pending_chambers.is_empty():
		var chamber := duel.ammo.chambers[duel.pending_chambers.front()]
		if chamber.bullet and not chamber.jammed:
			var delay := chamber.bullet.definition.next_shot_delay
			if delay >= 0.0:
				next_shot_hold = delay
	var shot := duel.fire_next_shot()
	if duel.pending_chambers.is_empty() and duel.state == Duel.State.SHOT_RESOLUTION:
		spin_tween.kill()
		finish_spin(shot)
	elif target and target.alive and applies_enemy_status(shot):
		# A combo already pauses the volley when it resolves during this shot.
		hold_volley(screen.status_shot_hold_seconds - next_shot_hold, false)


## Runs after any combo or retarget pause triggered by the shot.
func wait_before_next_chamber() -> void:
	hold_volley(next_shot_hold, false)


func fire_final_shot() -> void:
	finish_spin(duel.fire_next_shot())


static func applies_enemy_status(shot: ShotRecord) -> bool:
	return shot != null and (shot.statuses.get("burn", 0) > 0 or shot.statuses.get("poison", 0) > 0)


func show_shot(shot: ShotRecord, _candidate: ComboDefinition) -> void:
	if screen.spin_seconds <= 0:
		return
	# Guard, Recovery and Focus use their own motions. Poison and Burn use
	# coloured muzzle flashes, and each category has its own activation audio.
	clear_recoil()
	screen.ammo_feedback.stop_motion()
	var profile := screen.ammo_feedback.activate(shot)
	var fires := profile == null or profile.fires
	if fires:
		var heavy := shot.bullet_id == preload("res://data/bullets/attack+.tres").id
		var tint := profile.flash_tint if profile and profile.flash_tint.a > 0.0 else Color("ffda90")
		finish_material.set_shader_parameter("light_color", tint)
		# Elemental rounds retain their identifying colour under the gold sparks.
		finish_material.set_shader_parameter("golden", shot.golden and (not profile or profile.applies_status.is_empty()))
		show_revolver_shot(shot.misfire, screen.ammo_feedback.flash_texture(profile), (1.25 if heavy else 1.0) * (1.3 if shot.golden else 1.0))
	else:
		show_revolver_aim()
	# Ammunition damage is presented once; combo feedback waits for resolution.
	var outcome := screen.hit_feedback.flush_shot_damage(shot)
	if not outcome[0]:
		var caption: String = "JAMMED" if shot.jammed else "EMPTY" if shot.misfire else "BLOCKED" if outcome[1] else BulletDefinition.Category.keys()[shot.category]
		screen.hit_feedback.show_shot_cue(shot, caption.to_upper())
	if shot.misfire:
		screen.misfire_sfx.play()
	elif AmmoFeedback.category_for(shot) == BulletDefinition.Category.ATTACK:
		screen.hit_feedback.play_attack_sound(screen.shot_sfx, outcome[1])
	screen.pointer.modulate = Color("#ff9477") if shot.misfire else Color("#fff4bb")


func show_combo(combo: ComboDefinition) -> void:
	var tier := clampi(combo.pattern.size() - 1, 1, 2)
	if screen.spin_seconds > 0 and duel.best_match.shot and duel.best_match.shot.direct_damage > 0:
		var impact := screen.enemy_point(maxi(0, duel.focus_index), Vector2(0.5, 0.45))
		var fx := screen.ammo_feedback
		fx.layer.emit(fx.feedback.golden_sparks, impact, Vector2.INF, 0.65 if tier == 1 else 1.4)
		if tier == 2:
			fx.layer.edge_pulse(Color("fff0ba"), 0.38 if duel.best_match.shot.golden else 0.20, 0.14)
	screen.hit_feedback.start_hit_stop(CombatMotion.length(CombatHitFeedback.HIT_STOP_CLIPS[tier]))
	screen.combo_sfx.play()
	if screen.spin_seconds > 0:
		hold_volley(CombatMotion.length(CombatHitFeedback.HIT_STOP_CLIPS[tier]) + screen.combo_follow_up_seconds)


## Gives an impact time to read before the rest of the volley.
func hold_volley(seconds: float, ignore_time_scale := true) -> void:
	if seconds <= 0.0 or not spin_tween or not spin_tween.is_valid() or not spin_tween.is_running() or duel.pending_chambers.is_empty():
		return
	volley_hold_id += 1
	var hold := volley_hold_id
	spin_tween.pause()
	await screen.get_tree().create_timer(seconds, true, false, ignore_time_scale).timeout
	if hold == volley_hold_id and spin_tween and spin_tween.is_valid() and not spin_tween.is_running() and not duel.awaiting_target:
		spin_tween.play()


# --- Targeting during a volley --------------------------------------------------

## The selected enemy fell between shots: hold the volley until a new target.
func pause_for_target() -> void:
	if spin_tween and spin_tween.is_valid():
		spin_tween.pause()
	screen.banner.text = "Choose a new target"


func resume_volley() -> void:
	screen.banner.text = ""
	if spin_started and spin_tween and spin_tween.is_valid() and not spin_tween.is_running():
		spin_tween.play()
	elif duel.state == Duel.State.SHOT_RESOLUTION:
		# Instant volleys (spin_seconds 0) resolve synchronously.
		duel.continue_volley()


# --- Revolver --------------------------------------------------------------------

## Firing pose and muzzle flash. flash_override replaces the flash frame
## (e.g. the green Poison or red Burn flash) for the same duration.
func show_revolver_shot(misfire: bool, flash_override: Texture2D = null, strength := 1.0) -> void:
	clear_recoil()
	if revolver_flash_tween:
		revolver_flash_tween.kill()
		revolver_flash_tween = null
	var panel := screen.revolver_panel
	if misfire:
		panel.texture = REVOLVER_SHOOT_TEXTURE
		if duel.pending_chambers.is_empty():
			reset_revolver()
		return
	var player := revolver_flash_player
	player.assigned_animation = &"muzzle_flash"
	player.seek(0.0, true)
	if flash_override and panel.texture == REVOLVER_FLASH_TEXTURE:
		panel.texture = flash_override
	var length := player.get_animation(&"muzzle_flash").length
	var duration := maxf(length, duel.revolver.recoil_seconds)
	var kick := duel.revolver.recoil_pixels * strength * screen.shake_strength
	finish_material.set_shader_parameter("ignition", 1.0)
	revolver_flash_tween = screen.create_tween().set_ignore_time_scale(true)
	revolver_flash_tween.tween_method(func(time: float) -> void:
		player.seek(minf(time, length), true)
		var t := time / duration
		var lift := ease(t / 0.24, 0.45) if t < 0.24 else pow((1.0 - t) / 0.76, 2.0)
		panel.position -= recoil
		recoil = Vector2(kick * 0.12, -kick).round() * lift
		recoil = recoil.round()
		panel.position += recoil
		finish_material.set_shader_parameter("ignition", maxf(0.0, 1.0 - time / length))
		if flash_override and panel.texture == REVOLVER_FLASH_TEXTURE:
			panel.texture = flash_override, 0.0, duration, duration)
	revolver_flash_tween.tween_callback(func() -> void:
		revolver_flash_tween = null
		if duel.pending_chambers.is_empty():
			reset_revolver()
	)


## Non-firing rounds keep the aimed pose: no flash frame, no recoil.
func show_revolver_aim() -> void:
	if revolver_flash_tween:
		revolver_flash_tween.kill()
		revolver_flash_tween = null
	screen.revolver_panel.texture = REVOLVER_SHOOT_TEXTURE


func clear_recoil() -> void:
	screen.revolver_panel.position -= recoil
	recoil = Vector2.ZERO
	finish_material.set_shader_parameter("ignition", 0.0)


func reset_revolver() -> void:
	clear_recoil()
	if screen.ammo_feedback:
		screen.ammo_feedback.stop_motion()
	hand_animation.play(&"RESET")
	hand_animation.advance(0.0)
	hand_animation.stop()
	screen.spinning_hand.show()
	if revolver_flash_tween:
		revolver_flash_tween.kill()
		revolver_flash_tween = null
	revolver_firing = false
	screen.revolver_panel.position = revolver_rest_position
	screen.revolver_panel.texture = revolver_idle_texture
	screen.wheel.show()
	screen.first_shot_marker.show()


# --- Turn hand-off ----------------------------------------------------------------

func finish_spin(last_shot: ShotRecord) -> void:
	set_wheel_angle(wrapf(screen.wheel.rotation, -PI, PI))
	var sequence_id := turn_sequence_id
	duel.finish_shot_sequence(true)
	if duel.state != Duel.State.COMBO_RESOLUTION:
		return
	# Leave time to read the final hit before the enemy turn begins.
	var combo := duel.best_match.combo
	var tier := clampi(combo.pattern.size() - 1, 1, 2) if combo else 0
	var pause := screen.hit_feedback.duration(tier) + (screen.combo_follow_up_seconds if combo and duel.resolved_combo == combo else 0.0)
	if duel.target_alive() and applies_enemy_status(last_shot):
		pause = maxf(pause, screen.status_shot_hold_seconds)
	await screen.get_tree().create_timer(pause, true, false, true).timeout
	if sequence_id != turn_sequence_id:
		return
	await screen.hit_feedback.wait()
	if sequence_id != turn_sequence_id:
		return
	await show_turn_banner(true)
	if sequence_id != turn_sequence_id:
		return
	duel.resolve_enemy_turn(true)
	if duel.state != Duel.State.TURN_END:
		return
	await screen.hit_feedback.wait()
	if sequence_id != turn_sequence_id:
		return
	await screen.get_tree().create_timer(screen.enemy_reload_delay, true, false, true).timeout
	if sequence_id != turn_sequence_id:
		return
	duel.complete_turn(true)
	announce_player_turn()


func show_turn_banner(enemy_turn: bool) -> void:
	if screen.turn_banner_seconds <= 0:
		return
	var sequence_id := turn_sequence_id
	var label := screen.turn_label.get_child(0)
	if enemy_turn:
		label.text = "ENEMY TURN"
	else:
		label.text = "PLAYER TURN"
		screen.turn_count_label.text = str(duel.turn)
	screen.turn_label.self_modulate = Color("ff9477") if enemy_turn else Color("85d7bc")
	screen.turn_label.modulate.a = 0.0
	screen.turn_label.show()
	turn_banner_tween = screen.create_tween().set_ignore_time_scale(true)
	CombatMotion.append(turn_banner_tween, screen.turn_label, &"turn_banner", func(p: Node2D) -> void:
		screen.turn_label.modulate.a = p.modulate.a, screen.turn_banner_seconds / CombatMotion.length(&"turn_banner"))
	await turn_banner_tween.finished
	if sequence_id != turn_sequence_id:
		return
	turn_banner_tween = null
	screen.turn_label.hide()


func announce_player_turn() -> void:
	var sequence_id := turn_sequence_id
	await show_turn_banner(false)
	if sequence_id == turn_sequence_id:
		duel.prepare_turn()


# --- Automatic reload -------------------------------------------------------------

func reset_reload_feedback() -> void:
	if reload_tween:
		reload_tween.kill()
		reload_tween = null
	screen.reload_sfx.stop()
	for chamber in screen.chambers:
		var art: TextureRect = chamber.get_node("BulletArt")
		art.modulate.a = 1.0
		art.scale.x = 1.0


func show_automatic_reload(indices: Array[int]) -> void:
	if screen.spin_seconds <= 0:
		return
	reset_reload_feedback()
	reload_tween = screen.create_tween()
	for index in indices:
		var art: TextureRect = screen.chambers[index].get_node("BulletArt")
		art.pivot_offset = art.size * 0.5
		art.modulate.a = 0.0
		art.scale.x = 0.0
		reload_tween.tween_callback(screen.reload_sfx.play)
		CombatMotion.append(reload_tween, art, &"reload_chamber", func(p: Node2D) -> void:
			art.scale.x = p.scale.x
			art.modulate.a = p.modulate.a)
	reload_tween.tween_callback(finish_reload_feedback)


func finish_reload_feedback() -> void:
	reload_tween = null
	screen.refresh()
