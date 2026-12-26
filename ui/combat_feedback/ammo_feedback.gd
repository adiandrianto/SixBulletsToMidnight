class_name AmmoFeedback
extends Node

## Category-based audiovisual feedback for each ammunition activation, status
## application, status tick and Block absorption. Presentation only: reads
## ShotRecords and Duel signals, never changes combat values or timing.
##
## CombatScreen asks activate() which profile a shot uses, then keeps owning the
## standard gunshot, muzzle flash and hit reactions; this node adds the category
## motion, particles, highlight and round-specific sounds. Tune these in
## res://ui/combat_feedback/ammo_feedback.tres.

var feedback: AmmoFeedbackSet
var screen: CombatScreen
var duel: Duel
var cues: CombatCueFeedback
var layer: FeedbackParticles
var motion: Tween
var motion_base := Vector2.ZERO
## Presented feedback in order, e.g. "shot guard quiet", "tick enemy0 burn". For tests.
var events: Array[String] = []
# "<side>:<status>" -> process frame when a shot impact already showed it.
var presented: Dictionary[String, int] = {}
static var definitions: Dictionary[int, BulletDefinition] = {}
static var tinted_flashes: Dictionary[Color, Texture2D] = {}

func bind(owner_screen: CombatScreen, feedback_set: AmmoFeedbackSet, cue_feedback: CombatCueFeedback) -> void:
	screen = owner_screen
	duel = screen.duel
	feedback = feedback_set
	cues = cue_feedback
	layer = FeedbackParticles.new()
	layer.name = "AmmoParticles"
	screen.add_child(layer)
	if not feedback:
		return
	duel.status_damage_resolved.connect(_on_status_tick)
	cues.status_gained.connect(_on_status_gained)
	# Recolour flashes now rather than on the first shot.
	for profile in feedback.profiles.values():
		if profile:
			flash_texture(profile)

func reset() -> void:
	stop_motion()
	events.clear()
	presented.clear()
	if layer:
		layer.clear()

# --- Ammunition activation -------------------------------------------------

## The profile a fired round uses, from the round's own category (a Wild Card
## mark or a Phantom copy does not change what the round actually does).
func profile_for(shot: ShotRecord) -> AmmoFeedbackProfile:
	if not feedback or shot.misfire:
		return null
	return feedback.profile_for(category_for(shot))

static func category_for(shot: ShotRecord) -> BulletDefinition.Category:
	var definition := definition_for(shot.values.get("copied_id", shot.bullet_id))
	return definition.category if definition else shot.category

static func definition_for(id: int) -> BulletDefinition:
	if definitions.is_empty():
		for item in DuelCatalog.BULLETS:
			definitions[item.id] = item
	return definitions.get(id)

## Presents one round's category feedback and returns its profile (null for an
## empty or jammed chamber, which keeps its existing dry-fire feedback).
func activate(shot: ShotRecord) -> AmmoFeedbackProfile:
	var profile := profile_for(shot)
	if profile == null:
		return null
	events.append("shot %s %s" % [profile.label, "fires" if profile.fires else "quiet"])
	highlight(shot, profile)
	var muzzle := revolver_point(feedback.muzzle_anchor)
	var body := revolver_point(feedback.body_anchor)
	if not profile.fires:
		play_motion(profile)
	layer.emit(profile.muzzle_particles, muzzle)
	layer.emit(profile.revolver_particles, body)
	if profile.fires:
		layer.emit(feedback.smoke, muzzle)
		if shot.golden:
			layer.emit(feedback.golden_sparks, muzzle, Vector2.INF, 0.65)
	if profile.impact_particles:
		var target := maxi(duel.focus_index, 0)
		var hit := screen.enemy_point(target, Vector2(0.5, 0.45))
		if profile.label != &"attack" or shot.direct_damage > 0:
			layer.emit(profile.impact_particles, hit)
			if shot.golden:
				layer.emit(feedback.golden_sparks, hit)
		if profile.applies_status == &"burn":
			layer.emit(profile.muzzle_particles, hit)
		if not profile.applies_status.is_empty():
			presented["enemy%d:%s" % [target, profile.applies_status]] = Engine.get_process_frames()
	if profile.player_particles and profile.player_anchor != AmmoFeedbackProfile.PlayerAnchor.NONE:
		var anchor := player_point(profile.player_anchor)
		if profile.player_particles.mode == PixelParticleSpec.Mode.FLOW:
			layer.emit(profile.player_particles, body, anchor)
		else:
			layer.emit(profile.player_particles, anchor)
	if profile.player_shield:
		layer.shield(player_point(AmmoFeedbackProfile.PlayerAnchor.BLOCK), profile.color, 0.3, 0.9, 1.6)
	layer.edge_pulse(profile.color, profile.edge_pulse, profile.edge_pulse_seconds)
	play(profile.sound)
	return profile

func highlight(shot: ShotRecord, profile: AmmoFeedbackProfile) -> void:
	var index := duel.combos.recent.find(shot)
	if index >= 0 and screen.volley_hud:
		screen.volley_hud.highlight_tile(index, profile.color, feedback.highlight_seconds, feedback.highlight_punch)
		events.append("highlight %d %s" % [index, profile.label])

## Muzzle-flash art recoloured for this profile, or null for the original.
func flash_texture(profile: AmmoFeedbackProfile) -> Texture2D:
	if profile == null or profile.flash_tint.a <= 0.0:
		return null
	var tint := profile.flash_tint
	if tinted_flashes.has(tint):
		return tinted_flashes[tint]
	var flash := CombatScreen.REVOLVER_FLASH_TEXTURE.get_image()
	var plain := CombatScreen.REVOLVER_SHOOT_TEXTURE.get_image()
	if flash == null or plain == null:
		return null
	for image in [flash, plain]:
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
	# Only the flash and smoke differ from the plain firing pose; recolour those
	# pixels along a dark-to-light ramp of the tint, keeping the pixel shading.
	var dark := tint.darkened(0.55)
	var light := tint.lightened(0.45)
	var rows := mini(flash.get_height(), roundi(flash.get_height() * 0.45))
	for y in rows:
		for x in flash.get_width():
			var c := flash.get_pixel(x, y)
			if c.a < 0.05:
				continue
			if x < plain.get_width() and y < plain.get_height():
				var p := plain.get_pixel(x, y)
				if p.a > 0.5 and absf(c.r - p.r) + absf(c.g - p.g) + absf(c.b - p.b) < 0.08:
					continue
			var recoloured := dark.lerp(light, c.get_luminance())
			recoloured.a = c.a
			flash.set_pixel(x, y, recoloured)
	var texture := ImageTexture.create_from_image(flash)
	tinted_flashes[tint] = texture
	return texture

# Non-firing rounds: the revolver drifts (Guard), lowers (Recovery) or ticks
# mechanically (Focus), then returns. No recoil, flash or shake.
func play_motion(profile: AmmoFeedbackProfile) -> void:
	stop_motion()
	var panel := screen.revolver_panel
	motion_base = panel.position
	events.append("motion %s" % profile.label)
	motion = screen.create_tween().set_ignore_time_scale(true)
	var offset := profile.motion_offset
	var jitter := profile.motion_jitter
	motion.tween_method(func(t: float) -> void:
		var shake := Vector2(jitter * sin(t * TAU * 3.0) * (1.0 - t), 0.0)
		panel.position = (motion_base + offset * sin(t * PI) + shake).round(), 0.0, 1.0, profile.motion_seconds)
	motion.tween_callback(func() -> void:
		panel.position = motion_base
		motion = null
		if duel.pending_chambers.is_empty():
			screen.reset_revolver())

func stop_motion() -> void:
	if motion:
		motion.kill()
		motion = null
		if screen:
			screen.revolver_panel.position = motion_base

# --- Statuses and Block -----------------------------------------------------

# Any status gain on any combatant (from CombatCueFeedback's status snapshot).
func _on_status_gained(side: Variant, field: StringName, amount: int) -> void:
	if not feedback or not feedback.statuses.has(field) or amount <= 0:
		return
	var who := "player" if side is StringName else "enemy%d" % side
	var key := "%s:%s" % [who, field]
	if presented.get(key, -1) == Engine.get_process_frames():
		events.append("apply %s %s" % [who, field])
		return
	var status := feedback.statuses[field]
	events.append("apply %s %s" % [who, field])
	layer.emit(status.apply_particles, side_point(side))
	if side is StringName:
		layer.edge_pulse(status.color, status.player_edge_pulse, 0.3)
	play(status.apply_sound)

# A status ticked on its owner (before the hunter's turn or before enemies act).
func _on_status_tick(by_player: bool, status_name: StringName, _hp_damage: int) -> void:
	if not feedback or not feedback.statuses.has(status_name) or screen.spin_seconds <= 0:
		return
	var status := feedback.statuses[status_name]
	var side: Variant = &"player" if by_player else maxi(duel.focus_index, 0)
	events.append("tick %s %s" % ["player" if by_player else "enemy%d" % side, status_name])
	var point := side_point(side)
	if status_name == &"burn" and _hp_damage == 0 and not by_player:
		point = screen.enemy_point(int(side), Vector2(0.5, 0.62))
	layer.emit(status.tick_particles, point)
	play(status.apply_sound)

## Sparks off a shield at a point in CombatScreen space (Block absorbed damage).
func shield_impact(point: Vector2, player: bool) -> void:
	if not feedback:
		return
	events.append("shield %s" % ("player" if player else "enemy"))
	layer.emit(feedback.shield_particles, point)
	layer.shield(point, Color.WHITE.lerp(feedback.shield_color, 0.4), 0.18, 1.0, 1.25)
	play(feedback.shield_sound)

# --- Points and audio --------------------------------------------------------

func play(sound: StringName) -> void:
	if cues:
		cues.play_cue(sound)

func revolver_point(anchor: Vector2) -> Vector2:
	var panel := screen.revolver_panel
	return to_screen(panel.get_global_transform() * (panel.size * anchor))

## Status point for &"player" or an enemy index.
func side_point(side: Variant) -> Vector2:
	if side is StringName:
		return player_point(AmmoFeedbackProfile.PlayerAnchor.HEALTH)
	return screen.enemy_point(side, Vector2(0.5, 0.45))

func player_point(anchor: AmmoFeedbackProfile.PlayerAnchor) -> Vector2:
	var control: Control = screen.player_bar
	match anchor:
		AmmoFeedbackProfile.PlayerAnchor.BLOCK:
			control = screen.player_block
		AmmoFeedbackProfile.PlayerAnchor.TP:
			control = screen.tp_bars
	var point := to_screen(control.get_global_transform() * (control.size * 0.5))
	# The TP row slides off screen while firing; keep sparks at the screen edge
	# on the same row instead of drawing them out of view.
	var bounds := screen.size if screen.size != Vector2.ZERO else Vector2(480, 270)
	return point.clamp(Vector2(10, 10), bounds - Vector2(10, 10))

func to_screen(global_point: Vector2) -> Vector2:
	return screen.get_global_transform().affine_inverse() * global_point
