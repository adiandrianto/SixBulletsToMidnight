extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	exercise.call_deferred()

func exercise() -> void:
	await process_frame
	var sfx: Node = root.get_node("UiSfx")
	var expected := [&"ui_hover", &"ui_click", &"ui_tab", &"ui_select", &"ui_denied", &"payment_toggle", &"purchase",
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
	root.add_child(game)
	await process_frame
	await process_frame
	var manager: RunManager = game.get_node("RunManager")
	check(sfx.last_played.has(&"ride_out"), "Starting a hunt plays ride_out")
	var town := manager.current as TownHub
	check(town.is_in_group(&"ui_sfx_scope"), "Town is a sound scope")
	town.navigation.current_tab = TownHub.Service.DOCTOR
	await process_frame
	var doctor := town.services.get_child(0) as Doctor
	var toggle: Button = doctor.payment.money_button
	sfx.last_played.clear()
	toggle.pressed.emit()
	check(sfx.last_played.has(&"payment_toggle") and not sfx.last_played.has(&"ui_click"), "Buttons use their own cue")
	sfx.last_played.clear()
	manager.data.hp = 10
	manager.earn_money(30)
	(doctor.get_node("%TreatmentList").get_child(0) as Button).pressed.emit()
	check(sfx.last_played.has(&"heal") and not sfx.last_played.has(&"ui_click"), "Treatment plays heal, not a generic click")
	sfx.last_played.clear()
	manager.try_buy_treatment(Doctor.TREATMENTS[2], EconomyData.Currency.MONEY, town)
	check(sfx.last_played.has(&"ui_denied"), "Refused purchase plays ui_denied")
	town.navigation.current_tab = TownHub.Service.BOARD
	await process_frame
	var board := town.services.get_child(0) as BountyBoard
	sfx.last_played.clear()
	(board.get_node("%Cards").get_child(0) as BountyCard).accept_button.pressed.emit()
	check(sfx.last_played.has(&"contract_accepted") and not sfx.last_played.has(&"ui_click"), "Accepting a contract plays contract_accepted")
	var combat := manager.current as CombatScreen
	await process_frame
	sfx.last_played.clear()
	combat.fire.pressed.emit()
	check(not sfx.last_played.has(&"ui_click"), "Combat is outside the UI sound scope")
	game.free()
	fixture.clean()
	await process_frame
	print("UI SFX failures: ", failures)
	quit(int(failures > 0))
