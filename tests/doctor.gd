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
	town.navigation.current_tab = TownHub.Service.DOCTOR
	var doctor := town.services.get_child(0) as Doctor
	await get_tree().process_frame
	var minimum: Vector2 = town.get_node("Layout").get_combined_minimum_size()
	check(minimum.x <= 470 and minimum.y <= 264, "doctor fits the town viewport %s" % minimum)
	var cards := doctor.get_node("%TreatmentList").get_children()
	check(cards.size() == 3 and cards[0].get_node("%MoneyLabel").text == "3", "treatment cards show Money prices")
	check(Doctor.TREATMENTS.map(func(t: TreatmentData) -> int: return t.price) == [3, 6, 12], "treatment prices")
	cards[0].pressed.emit()
	check(data.hp == 7 and cards[0].disabled, "insufficient funds")
	manager.earn_money(9)
	cards[0].pressed.emit()
	cards[1].pressed.emit()
	check(data.money == 0 and data.hp == 24, "pay for both treatments")
	manager.earn_money(12)
	cards[2].pressed.emit()
	var saved := SaveManager.new(fixture.path).load_campaign().campaign.checkpoint
	check(data.hp == data.max_hp and saved.hp == data.hp and saved.money == 0, "full recovery and debit saved together")
	manager.earn_money(500)
	for card: TreatmentCard in cards:
		check(card.disabled, "full HP disables treatments")
		card.pressed.emit()
	check(data.money == 500, "full HP is never charged")
	check(not manager.try_buy_treatment(TreatmentData.new(), town), "unknown treatment rejected")
	check(town.hud.get_node("%MoneyLabel").text == "500", "HUD follows run Money")
	game.free()
	fixture.clean()
	await get_tree().process_frame
	print("Doctor failures: ", failures)
	get_tree().quit(int(failures > 0))
