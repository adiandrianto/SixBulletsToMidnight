class_name GoldenShotFeedback
extends Node
## Marks a shot fired from the golden chamber so players learn it matters: its
## gold frame pops and throws an expanding burst, "GOLDEN ×2" rises above it,
## and a heavier shot plays with a bright metallic ring on top. During a volley
## the cylinder is hidden, so this plays on the shot's tile in the volley
## tracker; when the cylinder is on screen it plays on the chamber.
## CombatScreen creates it; it listens to Duel.shot_resolved.

const THUMP := preload("res://sounds/sfx/Flinttock Pistol Impact 001.ogg")
const CHIME := preload("res://sounds/sfx/S&WModel29_BulletCase_001.ogg")
const GOLD := Color(1.0, 0.8, 0.38)

var screen: CombatScreen
var thump: AudioStreamPlayer
var chime: AudioStreamPlayer
## Golden shots presented this fight. For tests.
var shown := 0


## "×2", or "×1.5" for a fractional multiplier.
static func times(multiplier: float) -> String:
	return "×%d" % roundi(multiplier) if is_equal_approx(multiplier, roundf(multiplier)) else "×%s" % String.num(multiplier, 1)


func setup(combat: CombatScreen) -> void:
	screen = combat
	thump = _player(THUMP, -3.0, 0.8)
	chime = _player(CHIME, -5.0, 1.6)
	screen.duel.shot_resolved.connect(_on_shot)


func _player(stream: AudioStream, volume: float, pitch: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume
	player.pitch_scale = pitch
	player.bus = &"SFX"
	add_child(player)
	return player


func _on_shot(shot: ShotRecord, _candidate: ComboDefinition) -> void:
	if not shot.golden or shot.misfire or shot.jammed:
		return
	shown += 1
	if screen.spin_seconds <= 0 or shot.chamber_index < 0 or shot.chamber_index >= screen.chambers.size():
		return
	thump.play()
	chime.play()
	var anchor := _anchor_for(shot)
	var frame := anchor.get_node("GoldenFrame") as Control
	frame.visible = true
	_pop(frame)
	_burst(anchor, frame)
	_caption(anchor)


## The shot's volley tracker tile while the cylinder is hidden, else the chamber.
func _anchor_for(shot: ShotRecord) -> Control:
	var chamber := screen.chambers[shot.chamber_index]
	if chamber.is_visible_in_tree():
		return chamber
	var tiles := screen.volley_hud.tiles()
	var index := screen.duel.combos.recent.find(shot)
	if index >= 0 and index < tiles.size() and tiles[index].has_node("GoldenFrame"):
		return tiles[index]
	return chamber


## The ring swells and flares, then settles.
func _pop(frame: Control) -> void:
	frame.pivot_offset = frame.size / 2.0
	var tween := frame.create_tween()
	tween.tween_property(frame, ^"scale", Vector2.ONE * 1.45, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(frame, ^"modulate", Color(1.8, 1.6, 1.2), 0.08)
	tween.tween_property(frame, ^"scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(frame, ^"modulate", Color.WHITE, 0.3)


## A copy of the ring expands and fades.
func _burst(chamber: Control, frame: Control) -> void:
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override(&"panel", frame.get_theme_stylebox(&"panel"))
	ring.size = frame.size
	ring.position = frame.position
	ring.pivot_offset = frame.size / 2.0
	ring.z_index = 5
	chamber.add_child(ring)
	var tween := ring.create_tween()
	tween.tween_property(ring, ^"scale", Vector2.ONE * 2.4, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ring, ^"modulate:a", 0.0, 0.45)
	tween.tween_callback(ring.queue_free)


## "GOLDEN ×2" rises from the chamber and fades.
func _caption(chamber: Control) -> void:
	var label := Label.new()
	label.text = "GOLDEN " + times(screen.duel.golden_multiplier)
	label.add_theme_font_size_override(&"font_size", 10)
	label.add_theme_color_override(&"font_color", GOLD)
	label.add_theme_color_override(&"font_outline_color", Color(0.12, 0.08, 0.03))
	label.add_theme_constant_override(&"outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.top_level = true
	label.z_index = 20
	screen.add_child(label)
	label.reset_size()
	var start := chamber.get_global_rect().get_center() - Vector2(label.size.x / 2.0, label.size.y + 10.0)
	label.global_position = start
	var tween := label.create_tween()
	tween.tween_property(label, ^"global_position:y", start.y - 16.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, ^"modulate:a", 0.0, 0.8).set_delay(0.35)
	tween.tween_callback(label.queue_free)
