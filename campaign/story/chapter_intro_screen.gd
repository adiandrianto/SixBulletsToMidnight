class_name ChapterIntroScreen
extends Control
## Plays a ChapterIntro: the hour, the place, a flat illustration and the
## scene, one beat at a time. Each line types out; a click finishes the line,
## the next click moves on. "Skip intro" jumps to the last beat. The last
## button (start_label) emits `finished`. RunManager shows this once per
## chapter, the first time it starts in the Campaign.

signal finished

## Characters per second while a line types out. 0 shows lines at once.
@export var type_speed := 55.0

const DIRECTION := Color(0.66, 0.61, 0.53)
const PREVIOUS := Color(0.44, 0.4, 0.34)
const GOLD := Color(0.91, 0.76, 0.48)
const DOT_NOW := Color(0.91, 0.76, 0.48)
const DOT_DONE := Color(0.44, 0.4, 0.34)
const DOT_LATER := Color(0.18, 0.16, 0.13)

var intro: ChapterIntro
var beats: Array[Dictionary] = []
var index := 0
var _typing: Tween

@onready var art: TextureRect = %Art
@onready var shade: ColorRect = %Shade
@onready var band: Control = %Band
@onready var clock: ClockFace = %Clock
@onready var dialogue: VBoxContainer = %Dialogue
@onready var monologue: VBoxContainer = %Monologue
@onready var continue_button: Button = %Continue
@onready var skip_button: Button = %Skip
@onready var dots: HBoxContainer = %Dots


func _ready() -> void:
	continue_button.pressed.connect(advance)
	skip_button.pressed.connect(skip_to_end)
	if intro:
		show_intro(intro)


## Profile milestone recorded once a chapter's intro has played.
static func seen_id(chapter: ChapterData) -> String:
	return "intro/%s" % chapter.id


static func has_seen(career: HunterProfile, chapter: ChapterData) -> bool:
	return career != null and seen_id(chapter) in career.completed_onboarding_milestones


static func mark_seen(career: HunterProfile, chapter: ChapterData) -> void:
	if career and not has_seen(career, chapter):
		career.completed_onboarding_milestones.append(seen_id(chapter))


func show_intro(scene: ChapterIntro) -> void:
	intro = scene
	if not is_node_ready():
		return
	beats = scene.beats()
	index = 0
	var mono := scene.layout == ChapterIntro.Layout.MONOLOGUE
	%ChapterLabel.text = "CHAPTER %d" % scene.chapter_number
	%Hour.text = scene.hour
	%Hour.add_theme_color_override(&"font_color", scene.accent)
	%Place.text = scene.place
	clock.hour = scene.clock_hour
	clock.hand_color = scene.accent
	art.texture = scene.illustration
	# Dialogue: letterbox strip in the middle. Monologue: the whole screen.
	band.visible = not mono
	shade.visible = mono
	if mono:
		art.reparent(self, false)
		move_child(art, 1)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialogue.visible = not mono
	monologue.visible = mono
	_build_dots()
	_show_beat()


## Finishes the line typing out, or moves to the next beat, or ends the scene.
func advance() -> void:
	if beats.is_empty():
		finished.emit()
		return
	if _typing and _typing.is_running():
		_typing.kill()
		_current_line().visible_ratio = 1.0
		return
	if index >= beats.size() - 1:
		finished.emit()
		return
	index += 1
	_show_beat()


func skip_to_end() -> void:
	if beats.is_empty():
		finished.emit()
		return
	index = beats.size() - 1
	_show_beat()
	if _typing:
		_typing.kill()
	_current_line().visible_ratio = 1.0


func is_last() -> bool:
	return index >= beats.size() - 1


func _gui_input(event: InputEvent) -> void:
	# A click anywhere on the scene advances, like the Continue button.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advance()


func _show_beat() -> void:
	var beat := beats[index]
	var previous: Dictionary = beats[index - 1] if index > 0 else {}
	if intro.layout == ChapterIntro.Layout.MONOLOGUE:
		%MonoPrevious.visible = not previous.is_empty()
		%MonoPrevious.text = previous.get("text", "")
		%MonoLine.text = beat.text
	else:
		%Previous.visible = not previous.is_empty()
		%Previous.text = ("%s  %s" % [previous.who, previous.text]).strip_edges() if not previous.is_empty() else ""
		%Direction.visible = beat.direction
		%Spoken.visible = not beat.direction
		%Direction.text = beat.text if beat.direction else ""
		%Speaker.text = beat.who
		%Speaker.add_theme_color_override(&"font_color", ChapterIntro.speaker_color(beat.who))
		%SpokenLine.text = "" if beat.direction else beat.text
	var last := is_last()
	continue_button.text = intro.start_label if last else "Continue"
	continue_button.theme_type_variation = &"PrimaryButton" if last else &""
	skip_button.visible = not last
	for i in dots.get_child_count():
		(dots.get_child(i) as ColorRect).color = DOT_NOW if i == index else (DOT_DONE if i < index else DOT_LATER)
	_type(_current_line())


func _current_line() -> Label:
	if intro.layout == ChapterIntro.Layout.MONOLOGUE:
		return %MonoLine
	return %Direction if beats[index].direction else %SpokenLine


func _type(label: Label) -> void:
	if _typing:
		_typing.kill()
	label.visible_ratio = 0.0
	var length := label.text.length()
	if type_speed <= 0.0 or length == 0:
		label.visible_ratio = 1.0
		return
	_typing = create_tween()
	_typing.tween_property(label, ^"visible_ratio", 1.0, length / type_speed)


func _build_dots() -> void:
	for child in dots.get_children():
		dots.remove_child(child)
		child.queue_free()
	for i in beats.size():
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(3, 3)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dots.add_child(dot)

