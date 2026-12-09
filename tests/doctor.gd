extends SceneTree

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1

func _initialize() -> void:
	exercise_doctor.call_deferred()

func exercise_doctor() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var data := manager.data
	var campaign := manager.campaign
	const F := EconomyData.Currency.FAVORS
	const M := EconomyData.Currency.MONEY
	check(not manager.add_favors(0) and not manager.add_favors(-1), "reject invalid Favor credit")
	check(manager.add_favors(5) and not manager.add_favors(9223372036854775807), "reject overflowing Favor credit")
	check(not manager.pay(Vector2i(6, 0), F) and manager.pay(Vector2i(5, 999), F) and data.favors == 0, "exact Favor balance, no money touched")
	check(not manager.pay(Vector2i(0, 1), M) and not campaign.spend_money(-1) and not campaign.add_money(0), "reject invalid money moves")
	check(not manager.pay(Vector2i(0, 0), F), "zero price is not a transaction")
	var town := manager.current as TownHub
	data.hp = 7
	town.navigation.current_tab = TownHub.Service.DOCTOR
	var doctor := town.services.get_child(0) as Doctor
	await process_frame
	var minimum: Vector2 = town.get_node("Layout").get_combined_minimum_size()
	check(minimum.x <= 470 and minimum.y <= 264, "doctor fits the town viewport %s" % minimum)
	var cards := doctor.get_node("%TreatmentList").get_children()
	check(cards.size() == 3 and (cards[0] as TreatmentCard).text.contains("3F / $30"), "three treatments show both prices")
	check(Doctor.TREATMENTS.map(func(t: TreatmentData) -> Vector2i: return t.price) == [Vector2i(3, 30), Vector2i(6, 60), Vector2i(12, 120)], "data-driven treatment prices")
	# Favors: insufficient, then exact.
	cards[0].pressed.emit()
	check(data.hp == 7 and cards[0].disabled, "insufficient Favors rejected")
	manager.add_favors(9)
	var health_updates: Array[int] = []
	manager.hp_changed.connect(func(health: int) -> void: health_updates.append(health))
	cards[0].pressed.emit()
	cards[1].pressed.emit()
	check(data.favors == 0 and data.hp == 7 + 5 + 12 and data.expedition_cash == 0, "pay Bandage and Treatment with Favors")
	cards[1].pressed.emit()
	check(data.hp == 24, "empty Favor wallet blocks a repeat")
	# Money: explicit switch, insufficient, then exact.
	doctor.payment.money_button.pressed.emit()
	check(doctor.payment.currency == M and cards[2].disabled, "money selected; $0 cannot pay")
	manager.earn_money(119)
	cards[2].pressed.emit()
	check(data.hp == 24 and data.expedition_cash == 119, "insufficient money rejected")
	manager.earn_money(1)
	cards[2].pressed.emit()
	check(data.hp == 40 and data.expedition_cash == 0 and data.favors == 0, "Full recovery charged once in money only")
	check(health_updates == [12, 24, 40], "one HP signal per treatment")
	check(SaveManager.new(fixture.path).load_campaign().expedition_cash == 0, "cash spend recorded immediately")
	check(doctor.get_node("%HealthDisplay").text == "HP 40/40     0 Favors     $0", "doctor updates immediately")
	check(town.hud.get_node("%HPLabel").text == "40/40" and town.hud.get_node("%MoneyLabel").text == "$0" and town.hud.get_node("%FavorLabel").text == "0", "HUD shows both currencies")
	manager.earn_money(500)
	manager.add_favors(50)
	for card: TreatmentCard in cards:
		check(card.disabled, "full HP disables treatments")
		card.pressed.emit()
	check(data.expedition_cash == 500 and data.favors == 50, "full HP is never charged")
	check(not manager.try_buy_treatment(TreatmentData.new(), M, town), "unknown treatment rejected")
	check(town.hud.get_node("%MoneyLabel").text == "$500" and town.hud.get_node("%FavorLabel").text == "50", "HUD follows both balances")
	game.free()
	fixture.clean()
	await process_frame
	print("Doctor failures: ", failures)
	quit(int(failures > 0))
