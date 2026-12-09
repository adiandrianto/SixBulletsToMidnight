class_name CombatCueFeedback
extends Control

## Presentation only: floating text, a colour pulse and a sound when a fired
## round guards, heals or restores TP, and whenever any combatant gains a
## status. Reads Duel signals and state; never changes combat values.

## A combatant gained a status. side is &"player" or the enemy index.
signal status_gained(side: Variant, field: StringName, amount: int)

const FONT := preload("uid://b8apseqdivb1i")  # res://assets/fonts/PressStart2P-Regular.ttf
const VOICES := 4
const Sfx := preload("uid://mbu8saa7k4j3")  # res://sounds/ui_sfx.gd

@onready var sfx: Sfx = UiSfx

var cues: CombatCueSet
var screen: CombatScreen
var duel: Duel
var players: Array[AudioStreamPlayer] = []
var next_voice := 0
var last_played: Dictionary[StringName, int] = {}
var labels: Array[Label] = []
var pulses: Dictionary[Control, Tween] = {}
var stack_index := 0
var rng := RandomNumberGenerator.new()
# Last seen status values per side: &"player" or the enemy index.
var snapshot: Dictionary = {}
## Presented cues in order, e.g. "guard 5", "status enemy0 burn 2". For tests.
var events: Array[String] = []
# Hurt thresholds already voiced this encounter: &"hurt" / &"hurt_critical".
var hurt_voiced: Dictionary[StringName, bool] = {}
# Enemies whose defeat was already voiced this encounter, by roster index.
var deaths_voiced: Dictionary[int, bool] = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	rng.randomize()
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = sfx.bus
		add_child(player)
		players.append(player)

func bind(owner_screen: CombatScreen, cue_set: CombatCueSet) -> void:
	screen = owner_screen
	duel = screen.duel
	cues = cue_set
	duel.shot_resolved.connect(_on_shot_resolved)
	duel.changed.connect(_on_duel_changed)
	duel.damage_resolved.connect(_on_damage_resolved)
	if cues:
		duel.counter_triggered.connect(play_cue.bind(&"counter"))

## Clears floating text and forgets previous statuses (new encounter).
func reset() -> void:
	for label in labels:
		if is_instance_valid(label):
			label.free()
	labels.clear()
	for target in pulses:
		if is_instance_valid(target):
			pulses[target].kill()
			target.self_modulate = Color.WHITE
	pulses.clear()
	snapshot.clear()
	hurt_voiced.clear()
	deaths_voiced.clear()
	stack_index = 0
	for player in players:
		player.stop()

func _on_shot_resolved(shot: ShotRecord, _candidate: ComboDefinition) -> void:
	if shot.misfire or not cues:
		return
	var profile := screen.ammo_feedback.profile_for(shot)
	var play_value_sound := screen.spin_seconds <= 0 or profile == null or profile.sound.is_empty()
	if shot.values.has("block"):
		present(cues.guard, &"guard", shot.values["block"], screen.player_block, [screen.player_block, screen.hud], play_value_sound)
	if shot.values.has("healing"):
		present(cues.heal, &"heal", shot.values["healing"], screen.hud, [screen.player_bar, screen.hud], play_value_sound)
	if shot.values.has("tp"):
		present(cues.focus, &"focus", shot.values["tp"], screen.tp_bars, [screen.tp_bars], play_value_sound)

# Hunter HP thresholds and enemy defeats. Damage only ever lowers HP, so a
# threshold is crossed when HP was above it before this loss and is not now.
func _on_damage_resolved(player_target: bool, _absorbed: int, loss: int) -> void:
	if not cues or loss <= 0:
		return
	if player_target:
		var before := duel.hp + loss
		var crossed_critical := _crossed(before, cues.critical_ratio)
		var crossed_hurt := _crossed(before, cues.hurt_ratio)
		if crossed_critical and not hurt_voiced.has(&"hurt_critical"):
			hurt_voiced[&"hurt_critical"] = true
			hurt_voiced[&"hurt"] = true
			_voice(cues.hurt_critical, "hurt %d%%" % roundi(cues.critical_ratio * 100), [screen.player_bar, screen.hud])
		elif crossed_hurt and not hurt_voiced.has(&"hurt"):
			hurt_voiced[&"hurt"] = true
			_voice(cues.hurt, "hurt %d%%" % roundi(cues.hurt_ratio * 100), [screen.player_bar, screen.hud])
		return
	# The enemy taking damage is the duel's current focus.
	var index := duel.focus_index
	if duel.focus and not duel.focus.alive and not deaths_voiced.has(index):
		deaths_voiced[index] = true
		_voice(cues.enemy_death, "enemy_death enemy%d" % index, [])

func _crossed(hp_before: int, ratio: float) -> bool:
	var line := duel.max_hp * ratio
	return hp_before > line and duel.hp <= line

# Sound (plus optional text and pulse) for one-off cues.
func _voice(cue: CombatCue, event: String, targets: Array[Control]) -> void:
	if not cue:
		return
	events.append(event)
	if cue.text_format.is_empty():
		play_cue(cue.sound)
		for target in targets:
			_pulse(target, cue.color)
	elif not targets.is_empty() and is_instance_valid(targets[0]) and targets[0].is_inside_tree():
		_show(cue, cue.text_format, _top_of(targets[0]), targets)

func _on_duel_changed() -> void:
	if not cues or duel.enemies.is_empty():
		return
	_compare(&"player", duel.player_status)
	for foe in duel.enemies:
		_compare(foe.index, foe.status)

func _compare(side: Variant, status: DuelStatuses) -> void:
	var before: Dictionary = snapshot.get(side, {})
	var now := {}
	for field: StringName in cues.status_names:
		var value: Variant = status.get(field)
		now[field] = int(value) if value != null else 0
	snapshot[side] = now
	for field: StringName in now:
		var gained: int = now[field] - before.get(field, 0)
		if gained > 0:
			_present_status(side, field, gained, typeof(status.get(field)) == TYPE_BOOL)

func _present_status(side: Variant, field: StringName, amount: int, flag: bool) -> void:
	var name: String = cues.status_names[field]
	var point := _top_of(screen.player_effects)
	var targets: Array[Control] = [screen.player_effects]
	var who := "player"
	if side is int:
		who = "enemy%d" % side
		# Enemy statuses appear on that enemy's own sprite.
		point = screen.enemy_point(side, Vector2(0.5, 0.3))
		if screen.enemy_views.size() > side and is_instance_valid(screen.enemy_views[side]):
			targets = [screen.enemy_views[side].effects]
		else:
			targets = [screen.enemy_effects]
	var text := ("+%s" % name) if flag else (cues.status.text_format.replace("%s", name).replace("%d", str(amount)))
	events.append("status %s %s %d" % [who, field, amount])
	_show(cues.status, text, point, targets, false)
	status_gained.emit(side, field, amount)

## Plays one round cue. Public so other presentation code can reuse it.
func present(cue: CombatCue, kind: StringName, amount: int, anchor: Control, targets: Array[Control], play_sound := true) -> void:
	if not cue:
		return
	events.append("%s %d" % [kind, amount])
	if is_instance_valid(anchor) and anchor.is_inside_tree():
		_show(cue, cue.text_format.replace("%d", str(amount)), _top_of(anchor), targets, play_sound)

# Top centre of a control, in this node's space.
func _top_of(anchor: Control) -> Vector2:
	return get_global_transform().affine_inverse() * (anchor.get_global_transform() * (anchor.size * Vector2(0.5, 0.0)))

func _show(cue: CombatCue, text: String, centre: Vector2, targets: Array[Control], play_sound := true) -> void:
	if play_sound:
		play_cue(cue.sound)
	for target in targets:
		_pulse(target, cue.color)
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", cue.color)
	label.add_theme_color_override("font_outline_color", Color("241b26"))
	label.add_theme_constant_override("outline_size", 2)
	add_child(label)
	label.size = label.get_minimum_size()
	# Stagger cues fired close together.
	var offset := Vector2((stack_index % 3 - 1) * 10.0, -(stack_index % 3) * 9.0)
	stack_index += 1
	label.position = centre - Vector2(label.size.x * 0.5, label.size.y) + offset
	labels.append(label)
	var float_tween := label.create_tween().set_ignore_time_scale(true)
	CombatMotion.float_control(float_tween, label, &"status_text")
	float_tween.chain().tween_callback(func() -> void:
		labels.erase(label)
		label.queue_free())

func _pulse(target: Control, color: Color) -> void:
	if not is_instance_valid(target):
		return
	if pulses.has(target):
		pulses[target].kill()
	target.self_modulate = color.lightened(0.35)
	var tween := target.create_tween().set_ignore_time_scale(true)
	var tint := target.self_modulate
	CombatMotion.append(tween, target, &"status_pulse", func(p: Node2D) -> void:
		target.self_modulate = Color.WHITE.lerp(tint, p.modulate.a))
	tween.tween_callback(func() -> void: pulses.erase(target))
	pulses[target] = tween

## Plays a cue's sound on the shared combat voices. Public so other combat
## feedback (ammunition categories, statuses) reuses the same pool and cooldowns.
func play_cue(sound: StringName) -> void:
	var cue: UiSfxCue = sfx.combat_cues.get(sound)
	if not cue or not cue.stream:
		return
	var now := Time.get_ticks_msec()
	if now - last_played.get(sound, -100000) < int(cue.cooldown * 1000.0):
		return
	last_played[sound] = now
	var player := players[next_voice]
	next_voice = (next_voice + 1) % players.size()
	cue.play_on(player, rng)
