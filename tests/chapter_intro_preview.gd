extends Node
## Run this scene with F6. Keys 1-6 select a chapter, R replays it.
## The final action advances to the next intro without touching campaign saves.

@export_range(1, 6) var chapter_number := 1
const INTRO_SCREEN := preload("res://campaign/story/chapter_intro_screen.tscn")
var screen: ChapterIntroScreen


func _ready() -> void:
	show_chapter(chapter_number)


func show_chapter(number: int) -> void:
	chapter_number = number
	if is_instance_valid(screen):
		remove_child(screen)
		screen.queue_free()
	screen = INTRO_SCREEN.instantiate()
	screen.intro = load("res://campaign/story/chapter_0%d_intro.tres" % number)
	screen.finished.connect(func() -> void:
		show_chapter.call_deferred(chapter_number % 6 + 1), CONNECT_ONE_SHOT)
	add_child(screen)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			get_viewport().set_input_as_handled()
			show_chapter(event.keycode - KEY_1 + 1)
		elif event.keycode == KEY_R:
			get_viewport().set_input_as_handled()
			show_chapter(chapter_number)
