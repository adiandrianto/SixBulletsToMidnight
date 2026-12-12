extends Node

# Run the scene once per exit route, e.g. -- --feedback-quit.
var fixture := CampaignFixture.new()
var failures := 0
var launches := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	var manager := FeedbackManager
	var mode := OS.get_cmdline_user_args()
	manager.playtest_mode = not mode.has("--disabled")
	manager.launch_browser = func(url: String) -> Error:
		check(url == "https://docs.google.com/forms/d/e/1FAIpQLSdxU9lGhjce3TMxOlzYHTiOzC5shhTqxaxkE0qESa_0P316fA/viewform?usp=header", "Unexpected form URL")
		launches += 1
		return OK
	var game := fixture.game()
	add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var result := preload("uid://btjlli41hckxj").instantiate()  # res://run/run_result.tscn
	add_child(result)
	check(result.get_node("%GiveFeedback").visible == manager.playtest_mode, "Results feedback visibility")
	check(runs.current.get_node("%GiveFeedback").visible == manager.playtest_mode, "Menu feedback visibility")
	if manager.playtest_mode:
		runs.current.get_node("%Quit").pressed.emit()
		check(manager.prompt.visible and get_tree().paused, "Menu Quit should pause and prompt")
		manager.prompt.get_cancel_button().pressed.emit()
		await get_tree().process_frame
		check(not manager.prompt.visible and not get_tree().paused, "Cancel should restore play")
	runs.current.get_node("%StartHunt").pressed.emit()
	var run_data := runs.data
	if manager.playtest_mode:
		get_tree().root.close_requested.emit()
		check(manager.prompt.visible and run_data.status == RunData.Status.ACTIVE, "Close should wait for confirmation")
		manager.prompt.get_cancel_button().pressed.emit()
		await get_tree().process_frame
		check(runs.data == run_data and run_data.status == RunData.Status.ACTIVE, "Cancel should preserve active run")
	if mode.has("--opened"):
		result.get_node("%GiveFeedback").pressed.emit()
		check(manager.questionnaire_opened and launches == 1, "Results button should open the form")
	var key := InputEventKey.new()
	key.keycode = KEY_F4
	key.alt_pressed = true
	key.pressed = true
	get_viewport().push_input(key, true)
	if mode.has("--disabled") or mode.has("--opened"):
		check(not manager.prompt.visible, "Expected immediate exit")
	elif mode.has("--feedback-quit"):
		manager.prompt.custom_action.emit(&"feedback")
		check(manager.questionnaire_opened and launches == 1, "Feedback & Quit should open the form once")
	else:
		manager.prompt.get_ok_button().pressed.emit()
		check(launches == 0, "Just Quit should skip the browser")
	check(manager.quitting and run_data.status == RunData.Status.ACTIVE, "Confirmed quit should preserve the active run")
	check(SaveManager.new(fixture.path).load_campaign().campaign.checkpoint.get("money") == run_data.money, "Confirmed quit should persist run money")
	fixture.clean()
	print("Feedback checks ", mode, " failures=", failures)
	get_tree().quit(int(failures > 0))
