extends Node

signal quit_confirmed

@export var playtest_mode := true
@export var questionnaire_url := "https://docs.google.com/forms/d/e/1FAIpQLSdxU9lGhjce3TMxOlzYHTiOzC5shhTqxaxkE0qESa_0P316fA/viewform?usp=header"

@onready var prompt: ConfirmationDialog = $QuitPrompt
var questionnaire_opened := false
var quitting := false
var was_paused := false
var launch_browser: Callable = OS.shell_open

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_tree().root.close_requested.connect(request_quit)
	prompt.add_button("Give Feedback & Quit", true, &"feedback")
	prompt.custom_action.connect(_on_prompt_action)
	prompt.confirmed.connect(_finish_quit)
	prompt.canceled.connect(_on_cancel)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and event.keycode == KEY_F4:
		get_viewport().set_input_as_handled()
		request_quit()

func open_questionnaire() -> bool:
	if not playtest_mode:
		return false
	var error: Error = launch_browser.call(questionnaire_url)
	if error != OK:
		$OpenError.popup_centered()
		return false
	questionnaire_opened = true
	return true

func request_quit() -> void:
	if quitting or prompt.visible:
		return
	if not playtest_mode or questionnaire_opened:
		_finish_quit()
		return
	was_paused = get_tree().paused
	get_tree().paused = true
	prompt.popup_centered()
	prompt.get_cancel_button().grab_focus()

func _on_prompt_action(action: StringName) -> void:
	if action == &"feedback":
		prompt.hide()
		get_tree().paused = was_paused
		if open_questionnaire():
			_finish_quit()

func _on_cancel() -> void:
	prompt.hide()
	get_tree().paused = was_paused

func _finish_quit() -> void:
	if quitting:
		return
	quitting = true
	quit_confirmed.emit()
	get_tree().quit()
