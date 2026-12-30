extends Node

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1

func _ready() -> void:
	exercise_doctor.call_deferred()

func exercise_doctor() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var data := manager.data
	check(not manager.earn_money(0) and not manager.earn_money(-1), "reject invalid credits")
	check(manager.earn_money(5) and not manager.earn_money(9223372036854775807), "reject overflowing credit")
	check(not manager.pay(6) and manager.pay(5) and not manager.pay(0), "exact balance and invalid price")
	var town := manager.current as TownHub
	data.hp = 7
	town.select_service(TownHub.Service.DOCTOR)
	var doctor := town.services.get_child(0) as Doctor
	await get_tree().process_frame
	town.animation.advance(1.0)
	await get_tree().process_frame
	var cards := doctor.get_node("%TreatmentList").get_children()
	for card in cards:
		check(card.get_node("%ServiceIcon").texture != null, "Treatment has an icon")
	check(cards.size() == 3 and cards[0].get_node("%MoneyLabel").text == "$ %d" % Doctor.TREATMENTS[0].price, "treatment cards show Money prices")
	check(Doctor.TREATMENTS.map(func(t: TreatmentData): return t.price) == [50, 100, 200], "Doctor prices")
	var budget := Doctor.TREATMENTS[0].price + Doctor.TREATMENTS[1].price
	get_viewport().notify_mouse_entered()
	check(doctor.buy_button.disabled, "Buy requires a selection")
	click(cards[0].get_node("%ServiceIcon"), cards[0])
	check(cards[0].button_pressed and doctor.buy_button.disabled, "Can preview an unaffordable treatment")
	manager.earn_money(budget)
	check(not doctor.buy_button.disabled, "Affording the chosen service enables Buy")
	click(cards[1].get_node("%ServiceName"), cards[1])
	check(cards[1].button_pressed and not cards[0].button_pressed, "Only the new choice stays highlighted")
	check(data.hp == 7 and data.money == budget, "Selecting a card changes neither HP nor money")
	click(doctor.buy_button, doctor.buy_button)
	check(data.money == Doctor.TREATMENTS[0].price and data.hp == 7 + Doctor.TREATMENTS[1].healing, "Buy applies just the selected service")
	click(cards[0].get_node("%MoneyLabel"), cards[0])
	click(doctor.buy_button, doctor.buy_button)
	check(data.money == 0 and data.hp == 24, "pay for both treatments")
	manager.earn_money(Doctor.TREATMENTS[2].price)
	click(cards[2], cards[2])
	click(doctor.buy_button, doctor.buy_button)
	var saved := SaveManager.new(fixture.path).load_campaign().campaign.checkpoint
	check(data.hp == data.max_hp and saved.hp == data.hp and saved.money == 0, "full recovery and debit saved together")
	manager.earn_money(500)
	check(doctor.buy_button.disabled, "Full HP disables Buy")
	doctor.buy_button.pressed.emit()
	check(data.money == 500, "full HP is never charged")
	check(not manager.try_buy_treatment(TreatmentData.new(), town), "unknown treatment rejected")
	check(town.hud.get_node("%MoneyLabel").text == "500", "HUD follows run Money")
	game.free()
	fixture.clean()
	await get_tree().process_frame
	print("Doctor failures: ", failures)
	get_tree().quit(int(failures > 0))

func click(surface: Control, expected: Button) -> void:
	var viewport := surface.get_viewport()
	var motion := InputEventMouseMotion.new()
	motion.position = surface.get_global_transform_with_canvas() * (surface.size / 2)
	viewport.push_input(motion, true)
	check(viewport.gui_get_hovered_control() == expected, "Hover reaches %s via %s" % [expected.name, surface.name])
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = motion.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)
