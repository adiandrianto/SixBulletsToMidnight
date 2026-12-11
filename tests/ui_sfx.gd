extends Node

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	await get_tree().process_frame
	var sfx: Node = get_tree().root.get_node("UiSfx")
	var expected := [&"ui_hover", &"ui_click", &"ui_tab", &"ui_select", &"ui_denied", &"purchase",
		&"trinket_purchase", &"round_removed", &"heal", &"contract_accepted", &"showdown_prompt", &"showdown_started",
		&"ride_out", &"reward_collected"]
	var shared_streams := {
		&"ui_hover": "hovered.ogg",
		&"ui_click": "clicked.ogg",
		&"ui_select": "clicked.ogg",
		&"contract_accepted": "accept_bounty.ogg",
	}
	for cue: StringName in expected:
		var file: String = shared_streams.get(cue, "%s.wav" % cue)
		check(sfx.cues.has(cue) and sfx.cues[cue].stream != null and sfx.cues[cue].stream.resource_path == "res://sounds/ui/" + file, "Cue %s points at its configured file" % cue)
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	var manager: RunManager = game.get_node("RunManager")
	check(sfx.last_played.has(&"ride_out"), "Starting a hunt plays ride_out")
	var town := manager.current as TownHub
	check(town.is_in_group(&"ui_sfx_scope"), "Town is a sound scope")
	town.navigation.current_tab = TownHub.Service.DOCTOR
	await get_tree().process_frame
	var doctor := town.services.get_child(0) as Doctor
	sfx.last_played.clear()
	manager.data.hp = 10
	manager.earn_money(Doctor.TREATMENTS[0].price)
	(doctor.get_node("%TreatmentList").get_child(0) as Button).button_pressed = true
	doctor.buy_button.pressed.emit()
	check(sfx.last_played.has(&"heal") and not sfx.last_played.has(&"ui_click"), "Treatment plays heal, not a generic click")
	sfx.last_played.clear()
	manager.try_buy_treatment(Doctor.TREATMENTS[2], town)
	check(sfx.last_played.has(&"ui_denied"), "Refused purchase plays ui_denied")
	town.navigation.current_tab = TownHub.Service.BOARD
	await get_tree().process_frame
	var board := town.services.get_child(0) as BountyBoard
	sfx.last_played.clear()
	board.get_node("%NormalRows").get_child(0).pressed.emit()
	check(manager.current == town and not sfx.last_played.has(&"contract_accepted"), "Browsing keeps the player in town")
	sfx.last_played.clear()
	board.card.accept_button.pressed.emit()
	check(manager.current == town and town.chosen_contract == board.card.bounty, "Taking a contract stays in town")
	sfx.last_played.clear()
	town.start_hunt.pressed.emit()
	check(sfx.last_played.has(&"contract_accepted") and not sfx.last_played.has(&"ui_click"), "Accepting a contract plays contract_accepted")
	var combat := manager.current as CombatScreen
	await get_tree().process_frame
	sfx.last_played.clear()
	combat.fire.pressed.emit()
	check(not sfx.last_played.has(&"ui_click"), "Combat is outside the UI sound scope")
	game.free()
	fixture.clean()
	await get_tree().process_frame
	print("UI SFX failures: ", failures)
	get_tree().quit(int(failures > 0))
