class_name CombatHitFeedback
extends Node

## Impact presentation: enemy and screen shake, hit flash, damage numbers,
## shot captions, Block shields, blood and hit-stop. Player hits queue one at a
## time; enemy hits always belong to the shot that just fired.

const BLOCK_FEEDBACK := preload("uid://cdkriaescuxv7")
const DAMAGE_FONT := preload("res://ui/font/static/Bitter-Black.ttf")
const JAMMED_ICON := preload("uid://cdbxovovfdcep")  # res://ui/bullets_topdown/jammed_topdown.png
const DAMAGE_FONT_SIZES := [8, 11, 15]
const DAMAGE_COLORS := [Color.WHITE, Color("ffdc55"), Color("ff514d")]
const HIT_STOP_CLIPS := [&"hit_stop_normal", &"hit_stop_combo", &"hit_stop_critical"]
const HIT_CLIPS := [&"hit_normal", &"hit_combo", &"hit_critical"]
const DAMAGE_CLIPS := [&"damage_normal", &"damage_combo", &"damage_critical"]
const NUMBER_SPOTS: Array[Vector2] = [Vector2(0.25, 0.35), Vector2(0.7, 0.25), Vector2(0.45, 0.5), Vector2(0.75, 0.45)]

var screen: CombatScreen
var ricochet_delay: Tween
var tween: Tween
var pending: Array[Dictionary] = []
var pending_shot_damage: Array[Dictionary] = []
var damage_numbers: Array[Label] = []
var shot_cues: Array[Control] = []
var damage_number_index := 0
var hit_stop_id := 0
var hit_stop_until := 0
var time_scale_before_hit := 1.0
var hit_stop_active := false
var rest_position: Vector2
var rest_modulate: Color
var player_block_feedback: Control
var enemy_block_feedback: Control
var blood: BloodSplatter

var duel: Duel:
	get: return screen.duel
var sprites: CombatEnemySprites:
	get: return screen.enemy_sprites


func _init(owner_screen: CombatScreen) -> void:
	screen = owner_screen
	name = "HitFeedback"


## Creates the shared effect layers. Called from the screen's _ready.
func setup() -> void:
	player_block_feedback = BLOCK_FEEDBACK.new()
	enemy_block_feedback = BLOCK_FEEDBACK.new()
	screen.add_child(player_block_feedback)
	screen.add_child(enemy_block_feedback)
	blood = BloodSplatter.new()
	screen.add_child(blood)
	capture_rest()


func capture_rest() -> void:
	rest_position = screen.position
	rest_modulate = screen.modulate


func duration(tier: int) -> float:
	var impact := maxf(CombatMotion.length(HIT_CLIPS[tier]), CombatMotion.length(HIT_STOP_CLIPS[tier]))
	return maxf(impact, screen.enemy_hurt_seconds)


func wait() -> void:
	if tween:
		await screen.hit_feedback_finished


## Damage notification from the Duel. Enemy damage during a shot is held until
## the shot's own presentation (show_shot) plays it.
func show_damage(player: bool, absorbed: int, amount: int) -> void:
	var enemy_attack := player and duel.state == Duel.State.ENEMY_TURN
	if (amount <= 0 and absorbed <= 0 and not enemy_attack) or screen.spin_seconds <= 0:
		return
	# Damaged enemy, or the attacking enemy when the hunter is hit.
	var enemy_index := maxi(duel.focus_index, 0) if not player else maxi(duel.acting_index, 0)
	if not player and duel.state == Duel.State.SHOT_RESOLUTION:
		pending_shot_damage.append({"amount": amount, "absorbed": absorbed, "enemy": enemy_index})
		return
	var tier := 0
	var shot: ShotRecord
	if not player and duel.state == Duel.State.COMBO_RESOLUTION and duel.best_match.combo:
		tier = clampi(duel.best_match.combo.pattern.size() - 1, 1, 2)
		if duel.best_match.shot:
			shot = duel.best_match.shot
	queue(player, amount, tier, enemy_attack, absorbed, enemy_index, shot)


## Plays the damage held back during a shot. Returns [dealt_damage, blocked].
func flush_shot_damage(shot: ShotRecord) -> Array[bool]:
	var dealt := false
	var blocked := false
	for impact in pending_shot_damage:
		dealt = dealt or impact.amount > 0
		blocked = blocked or impact.absorbed > 0
		queue(false, impact.amount, 0, false, impact.absorbed, impact.enemy, shot)
	pending_shot_damage.clear()
	return [dealt, blocked]


func queue(player: bool, amount: int, tier: int, enemy_attack := false, absorbed := 0, enemy_index := 0, shot: ShotRecord = null) -> void:
	if not player:
		# Enemy impacts belong to the shot that just fired, never a later queue slot.
		if absorbed > 0:
			show_block(false, absorbed, enemy_index)
		if amount > 0:
			enemy_take_hit(amount, tier, enemy_index, shot)
		return
	pending.append({"player": player, "tier": tier, "amount": amount, "enemy_attack": enemy_attack, "absorbed": absorbed, "enemy": enemy_index})
	if not tween:
		play_next()


func play_attack_sound(gunshot: AudioStreamPlayer, guarded: bool) -> void:
	gunshot.play()
	if guarded:
		ricochet_delay = screen.create_tween().set_ignore_time_scale(true)
		ricochet_delay.tween_callback(screen.ricochet_sfx.play).set_delay(0.08)


func play_next() -> void:
	if pending.is_empty():
		return
	var feedback: Dictionary = pending.pop_front()
	if feedback.absorbed > 0:
		show_block(true, feedback.absorbed)
	if feedback.enemy_attack:
		var attacker: int = feedback.enemy if feedback.enemy < sprites.arts.size() else 0
		sprites.arts[attacker].texture = sprites.pose(attacker, &"attack")
		play_attack_sound(screen.enemy_shot, feedback.absorbed > 0)
	tween = screen.create_tween().set_ignore_time_scale(true)
	if feedback.amount > 0:
		blood.splat(feedback.amount)
		CombatMotion.append(tween, screen, &"hit_normal", func(p: Node2D) -> void:
			screen.position = rest_position + p.position * (3.5 / 3.0) * screen.shake_strength)
	else:
		# A blocked shot still shows the firing pose and plays the gunshot.
		tween.tween_interval(CombatMotion.length(&"hit_normal"))
	if feedback.enemy_attack:
		var hold := screen.enemy_attack_seconds - CombatMotion.length(&"hit_normal")
		if hold > 0.0:
			tween.tween_interval(hold)
	tween.tween_callback(finish)


func show_block(player: bool, amount: int, enemy_index := 0) -> void:
	var effect := player_block_feedback if player else enemy_block_feedback
	if player:
		effect.position = screen.get_global_transform().affine_inverse() * (screen.hud.get_global_transform() * Vector2(60, -32))
	else:
		effect.position = sprites.point(enemy_index, Vector2(0.5, 0.62))
	effect.show_block(amount)
	screen.ammo_feedback.shield_impact(effect.position, player)


## One entry point for enemy shake, screen shake, flash, number and hitstop.
func enemy_take_hit(amount: int, tier: int, enemy_index := 0, shot: ShotRecord = null) -> void:
	if tween:
		tween.kill()
	enemy_index = clampi(enemy_index, 0, sprites.arts.size() - 1)
	# Restart the visual reaction immediately when another hit lands.
	sprites.reset_all()
	screen.position = rest_position
	screen.modulate = rest_modulate
	tier = clampi(tier, 0, 2)
	sprites.arts[enemy_index].texture = sprites.pose(enemy_index, &"hurt")
	show_damage_number(amount, tier, enemy_index, shot)
	sprites.materials[enemy_index].set_shader_parameter("flash_amount", screen.hit_tint_strength)
	tween = screen.create_tween().set_ignore_time_scale(true)
	CombatMotion.append(tween, screen, HIT_CLIPS[tier], func(p: Node2D) -> void:
		var offset := p.position * screen.shake_strength
		sprites.arts[enemy_index].position = sprites.rests[enemy_index] + offset
		screen.position = rest_position + offset * 0.45
		sprites.materials[enemy_index].set_shader_parameter("flash_amount", p.modulate.a * screen.hit_tint_strength))
	var hold := duration(tier) - CombatMotion.length(HIT_CLIPS[tier])
	if hold > 0.0:
		tween.tween_interval(hold)
	tween.tween_callback(finish)
	# Present the pose, flash and numbers before freezing gameplay time.
	start_hit_stop(CombatMotion.length(HIT_STOP_CLIPS[tier]))


func show_damage_number(amount: int, tier: int, enemy_index := 0, shot: ShotRecord = null) -> void:
	var number := Label.new()
	number.text = str(amount)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.z_index = 10
	number.add_theme_font_override("font", DAMAGE_FONT)
	number.add_theme_font_size_override("font_size", DAMAGE_FONT_SIZES[tier])
	number.add_theme_color_override("font_color", DAMAGE_COLORS[tier])
	number.add_theme_color_override("font_outline_color", Color("241b26"))
	number.add_theme_constant_override("outline_size", 2)
	screen.add_child(number)
	number.size = number.get_minimum_size()
	number.pivot_offset = number.size * 0.5
	var texture: Texture2D = Bullet.shot_art(shot) if shot else null
	if texture:
		var icon := TextureRect.new()
		icon.name = "ImpactIcon"
		icon.texture = texture
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(36, 36)
		icon.position = Vector2(-38, (number.size.y - 36) * 0.5)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.add_child(icon)
	# Alternate positions around the upper body, without consuming combat RNG.
	var spot: Vector2 = NUMBER_SPOTS[damage_number_index % NUMBER_SPOTS.size()]
	damage_number_index += 1
	number.position = sprites.point(enemy_index, spot) - number.size * 0.5
	number.scale = Vector2.ONE * 0.75
	damage_numbers.append(number)
	var float_tween := number.create_tween().set_ignore_time_scale(true)
	CombatMotion.float_control(float_tween, number, DAMAGE_CLIPS[tier])
	float_tween.chain().tween_callback(func() -> void:
		damage_numbers.erase(number)
		number.queue_free())


## Caption (and category icon) for a shot that dealt no damage.
func show_shot_cue(shot: ShotRecord, caption: String) -> void:
	var cue := Control.new()
	cue.name = "ShotCue"
	cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cue.z_index = 10
	screen.add_child(cue)
	var texture: Texture2D = JAMMED_ICON if shot.jammed else Bullet.shot_art(shot)
	var icon_width := 0.0
	if texture:
		var icon := TextureRect.new()
		icon.texture = texture
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(30, 30)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cue.add_child(icon)
		icon_width = 32.0
	var label := Label.new()
	label.text = caption
	label.position = Vector2(icon_width, 10)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", DAMAGE_FONT)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", Color("ffdc55"))
	label.add_theme_color_override("font_outline_color", Color("241b26"))
	label.add_theme_constant_override("outline_size", 2)
	cue.add_child(label)
	cue.size = Vector2(icon_width + label.get_minimum_size().x, 30)
	var at := sprites.point(maxi(duel.focus_index, 0), Vector2(0.5, 0.35))
	if shot.category in [BulletDefinition.Category.GUARD, BulletDefinition.Category.RECOVERY, BulletDefinition.Category.FOCUS]:
		at = screen.get_global_transform().affine_inverse() * (screen.player_bar.get_global_transform() * (screen.player_bar.size * 0.5))
	cue.position = at - cue.size * 0.5
	shot_cues.append(cue)
	var float_tween := cue.create_tween().set_ignore_time_scale(true)
	CombatMotion.float_control(float_tween, cue, &"shot_text")
	float_tween.chain().tween_callback(func() -> void:
		shot_cues.erase(cue)
		cue.queue_free())


func finish() -> void:
	sprites.reset_all()
	screen.position = rest_position
	screen.modulate = rest_modulate
	tween = null
	play_next()
	if not tween:
		screen.hit_feedback_finished.emit()


## Freezes gameplay time. Overlapping impacts can extend a freeze, never end it early.
func start_hit_stop(seconds: float) -> void:
	if not hit_stop_active:
		time_scale_before_hit = Engine.time_scale
		hit_stop_active = true
	hit_stop_until = maxi(hit_stop_until, Time.get_ticks_usec() + int(seconds * 1000000.0))
	hit_stop_id += 1
	var id := hit_stop_id
	Engine.time_scale = 0.0
	var remaining := (hit_stop_until - Time.get_ticks_usec()) / 1000000.0
	await screen.get_tree().create_timer(maxf(remaining, 0.001), true, false, true).timeout
	if id == hit_stop_id and hit_stop_active:
		Engine.time_scale = time_scale_before_hit
		hit_stop_active = false
		hit_stop_until = 0


func reset() -> void:
	screen.volley.volley_hold_id += 1
	if blood:
		blood.clear()
	for cue in shot_cues:
		cue.free()
	shot_cues.clear()
	sprites.reset_all()
	screen.enemy_shot.stop()
	if ricochet_delay:
		ricochet_delay.kill()
		ricochet_delay = null
	screen.ricochet_sfx.stop()
	if tween:
		tween.kill()
		tween = null
	pending.clear()
	pending_shot_damage.clear()
	if is_instance_valid(player_block_feedback):
		player_block_feedback.reset()
	if is_instance_valid(enemy_block_feedback):
		enemy_block_feedback.reset()
	if screen.ammo_feedback and screen.ammo_feedback.layer:
		screen.ammo_feedback.layer.clear()
	for number in damage_numbers:
		number.free()
	damage_numbers.clear()
	damage_number_index = 0
	if sprites.hit_material:
		sprites.hit_material.set_shader_parameter("flash_amount", 0.0)
	screen.enemy_art.position = sprites.rest_position
	screen.position = rest_position
	screen.modulate = rest_modulate
	hit_stop_id += 1
	hit_stop_until = 0
	if hit_stop_active:
		Engine.time_scale = time_scale_before_hit
		hit_stop_active = false
	screen.hit_feedback_finished.emit()
