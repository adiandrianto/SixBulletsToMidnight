extends Node
## Run pouch limits: revolver capacity, swap-at-capacity rewards, Gunsmith
## purchases and per-rarity copy limits.

var failures := 0
var checks := 0
var fixture := CampaignFixture.new()
var game: Node
var runs: RunManager

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func reward_screen() -> RewardScreen:
	runs.data.offer_objectives.clear()
	var contract := runs.offered[0]
	runs.select_contract(contract, runs.current)
	var combat := runs.current as CombatScreen
	combat.combat_finished.emit(true, 20, combat.duel.pouch)
	await get_tree().process_frame
	await get_tree().process_frame
	return runs.current as RewardScreen

func exercise() -> void:
	game = fixture.game()
	add_child(game)
	runs = game.get_node("RunManager")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	var data := runs.data
	check(data.pouch_capacity == 18, "Peacemaker pouch holds 18")
	check(preload("res://data/revolvers/longshot.tres").pouch_capacity == 16, "Longshot pouch holds 16")
	check(runs.economy.removal_price == 4, "Removal costs $4")

	# Copy limits filter rewards and block Gunsmith purchases.
	var rare: BulletDefinition
	var uncommon: BulletDefinition
	for bullet in DuelCatalog.BULLETS:
		if bullet.rarity == BulletDefinition.Rarity.RARE and not rare:
			rare = bullet
		if bullet.rarity == BulletDefinition.Rarity.UNCOMMON and not uncommon:
			uncommon = bullet
	data.pouch.append_array([rare, rare])
	check(data.copy_limit_reached(rare) and rare not in data.addable([rare, uncommon]) and uncommon in data.addable([rare, uncommon]), "Two Rare copies reach the limit")
	var offer := AmmunitionOffer.new()
	offer.bullet = rare
	offer.price = 1
	data.shop_stock.append(offer)
	data.money = 99
	check(not runs.can_buy_ammunition(offer), "Gunsmith refuses a third Rare copy")
	data.pouch.erase(rare)
	data.pouch.erase(rare)
	check(runs.can_buy_ammunition(offer), "Gunsmith sells below the limit")

	var town := runs.current as TownHub
	town.select_service(TownHub.Service.GUNSMITH)
	var shop := town.services.get_child(0) as Gunsmith
	var packed_before_purchase := data.packed_quantity(rare)
	check(runs.try_buy_ammunition(offer, shop) and data.packed_quantity(rare) == packed_before_purchase + 1, "Purchased round starts packed")

	# Fill to capacity: rewards become swaps.
	while data.pouch.size() < data.pouch_capacity:
		data.pouch.append(DuelCatalog.starting_pouch()[0])
	check(data.pouch_full and not runs.can_buy_ammunition(offer), "Full pouch blocks Gunsmith purchases")
	var screen: RewardScreen = await reward_screen()
	check(screen != null, "Reward screen opens")
	if not screen:
		finish()
		return
	var options := screen.card_container.get_child_count()
	check(options > 0 and screen.instruction.text.begins_with("Pouch full"), "Full pouch explains the swap")
	screen.choice_requested.emit(0)
	await get_tree().process_frame
	check(runs.current == screen and data.pouch.size() == data.pouch_capacity, "A plain pick cannot overfill the pouch")
	var offered := (screen.card_container.get_child(0) as BulletCard).bullet
	screen.card_container.get_child(0).pressed.emit()
	await get_tree().process_frame
	check(screen.skip_button.text == "Back" and screen.card_container.get_child_count() >= 1, "Picking a reward lists rounds to leave behind")
	screen.skip_button.pressed.emit()
	await get_tree().process_frame
	check(screen.card_container.get_child_count() == options and screen.skip_button.text != "Back", "Back returns to the reward choice")
	screen.card_container.get_child(0).pressed.emit()
	await get_tree().process_frame
	var discard := (screen.card_container.get_child(0) as BulletCard).bullet
	var before := data.copies_of(discard)
	var offered_before := data.copies_of(offered)
	data.set_packed_quantity(discard, 0)
	var packed_before := data.packed_quantity(offered)
	screen.card_container.get_child(0).pressed.emit()
	await get_tree().process_frame
	check(data.pouch.size() == data.pouch_capacity, "Swap keeps the pouch at capacity")
	if offered.id != discard.id:
		check(data.copies_of(discard) == before - 1 and data.copies_of(offered) == offered_before + 1, "Swap replaces exactly one round")
	check(data.packed_quantity(offered) == packed_before + 1, "Swapping a reserved copy packs the new reward")
	check(runs.current is TownHub, "Swap returns to town")
	finish()

func finish() -> void:
	game.free()
	fixture.clean()
	print("Pouch capacity: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
