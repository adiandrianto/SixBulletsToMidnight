class_name ChapterIntroScreen
extends Control
## Plays a ChapterIntro: the hour, the place, an animated illustration and the
## scene, one beat at a time. Each line types out; a click finishes the line,
## the next click moves on. "Skip intro" jumps to the last beat. The last
## button (start_label) emits `finished`. RunManager shows this once per
## chapter, the first time it starts in the Campaign.

signal finished

## Characters per second while a line types out. 0 shows lines at once.
@export var type_speed := 55.0

const GOLD := Color(0.91, 0.76, 0.48)
const CHAPTER_NUMERALS := ["I", "II", "III", "IV", "V", "VI"]
const DOT_DONE := Color(0.44, 0.4, 0.34)
const DOT_LATER := Color(0.18, 0.16, 0.13)

var intro: ChapterIntro
var beats: Array[Dictionary] = []
var index := 0
var _typing: Tween
var _opening: Tween
var _pulse: Tween
var tableau: StoryTableau
var opening := false
var _finished := false

@onready var art: TextureRect = %Art
@onready var shade: TextureRect = %Shade
@onready var band: Control = %Band
@onready var clock: ClockFace = %Clock
@onready var dialogue: Control = %Dialogue
@onready var monologue: Control = %Monologue
@onready var continue_button: Button = %Continue
@onready var skip_button: Button = %Skip
@onready var dots: HBoxContainer = %Dots


func _ready() -> void:
	continue_button.pressed.connect(advance)
	skip_button.pressed.connect(skip_to_end)
	_pulse = create_tween().set_loops()
	_pulse.tween_property(continue_button, ^"modulate:a", 0.68, 0.85)
	_pulse.tween_property(continue_button, ^"modulate:a", 1.0, 0.85)
	%Narrator.add_theme_color_override(&"font_color", GOLD)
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
	var full := mono or scene.full_screen
	%Hour.text = scene.hour
	%Hour.add_theme_color_override(&"font_color", scene.accent)
	%Place.text = "Chapter %s   ·   %s" % [CHAPTER_NUMERALS[scene.chapter_number - 1], scene.place]
	if scene.kind == ChapterIntro.Kind.EPILOGUE:
		%Place.text = "Epilogue   ·   " + scene.place
	skip_button.text = "Skip intro" if scene.kind == ChapterIntro.Kind.INTRO else "Skip scene"
	clock.hour = scene.clock_hour
	clock.hand_color = scene.accent
	clock.size = Vector2.ONE * (37 if scene.full_screen else 30)
	clock.position = Vector2(7, 2) if scene.full_screen else Vector2(11, 5)
	band.position.y = 0 if full else 40
	band.size.y = 270 if full else 145
	shade.visible = full
	if tableau:
		tableau.free()
		tableau = null
	art.texture = scene.illustration
	# Keep the illustrated plate and the animation in the same pixel space.
	art.visible = true
	art.position.y = -32 if scene.full_screen and scene.animated_art else 0
	if scene.animated_art:
		tableau = scene.animated_art.instantiate()
		tableau.position = art.position
		band.add_child(tableau)
	_finished = false
	_build_dots()
	if scene.kind == ChapterIntro.Kind.SHOWDOWN:
		%Background.hide()
		%Frame.hide()
		clock.hide()
		%Titles.hide()
		%DialoguePanel.show()
		skip_button.position = Vector2(193, 244)
		skip_button.text = "Skip"
		_begin_reading()
		continue_button.grab_focus()
	else:
		_start_opening()


func _start_opening() -> void:
	if _opening:
		_opening.kill()
	if _typing:
		_typing.kill()
	opening = true
	clock.display_hour = maxi(6, intro.clock_hour - 1)
	clock.modulate.a = 0
	%Titles.modulate.a = 0
	band.modulate.a = 0
	dialogue.hide()
	monologue.hide()
	continue_button.hide()
	dots.hide()
	skip_button.show()
	_opening = create_tween()
	_opening.tween_property(clock, ^"modulate:a", 1.0, 0.3)
	_opening.tween_property(clock, ^"display_hour", float(clock.hour), 0.6).set_trans(Tween.TRANS_SINE)
	_opening.tween_property(%Titles, ^"modulate:a", 1.0, 0.4)
	_opening.tween_property(band, ^"modulate:a", 1.0, 0.9 if intro.full_screen else 0.5)
	_opening.tween_callback(_begin_reading)


func _begin_reading(instant := false) -> void:
	opening = false
	clock.display_hour = clock.hour
	clock.modulate.a = 1
	%Titles.modulate.a = 1
	band.modulate.a = 1
	monologue.visible = intro.layout == ChapterIntro.Layout.MONOLOGUE
	dialogue.visible = not monologue.visible
	dots.show()
	continue_button.show()
	_show_beat(instant)


func advance() -> void:
	if _finished:
		return
	if opening:
		_opening.kill()
		_begin_reading(true)
	elif _typing and _typing.is_running():
		_typing.kill()
		_current_line().visible_ratio = 1.0
	elif is_last():
		_finished = true
		finished.emit()
	else:
		index += 1
		_show_beat()


func skip_to_end() -> void:
	if _finished:
		return
	if _opening:
		_opening.kill()
	index = maxi(0, beats.size() - 1)
	_begin_reading(true)


func is_last() -> bool:
	return index >= beats.size() - 1


func _gui_input(event: InputEvent) -> void:
	# A click anywhere on the scene advances, like the Continue button.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advance()


func _show_beat(instant := false) -> void:
	if beats.is_empty():
		_finished = true
		finished.emit()
		return
	var beat := beats[index]
	if tableau:
		tableau.show_beat(index, instant)
	if monologue.visible:
		%MonoLine.text = beat.text
	else:
		%Direction.visible = beat.direction
		%Speaker.visible = not beat.direction
		%SpokenLine.visible = not beat.direction
		%Speaker.text = beat.who
		%Speaker.add_theme_color_override(&"font_color", ChapterIntro.speaker_color(beat.who))
		_current_line().text = beat.text
	var last := is_last()
	continue_button.text = intro.start_label if last else "Continue  ›"
	continue_button.flat = not last
	continue_button.theme_type_variation = &"PrimaryButton" if last else &""
	if last:
		_pulse.pause()
		continue_button.modulate.a = 1
		if intro.full_screen:
			var crimson := continue_button.get_theme_stylebox(&"normal").duplicate() as StyleBoxFlat
			crimson.bg_color = Color("992c32")
			continue_button.add_theme_stylebox_override(&"normal", crimson)
			continue_button.add_theme_color_override(&"font_color", Color("fff2d7"))
			continue_button.add_theme_color_override(&"font_focus_color", Color("fff2d7"))
	else:
		_pulse.play()
		continue_button.remove_theme_stylebox_override(&"normal")
		continue_button.remove_theme_color_override(&"font_color")
		continue_button.remove_theme_color_override(&"font_focus_color")
	skip_button.visible = not last
	for i in dots.get_child_count():
		(dots.get_child(i) as ColorRect).color = GOLD if i == index else (DOT_DONE if i < index else DOT_LATER)
	if instant:
		if _typing:
			_typing.kill()
		_current_line().visible_ratio = 1
	else:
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

