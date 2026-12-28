extends Node
## Run pouch limits: bandolier capacity, rewards past a full bandolier, Gunsmith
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
	check(data.pouch_capacity == 24 and BountyRun.MIN_POUCH == 15, "Pack 15 to 24 rounds")
	check(data.has_valid_ammo_count(), "Starting pouch is legal")
	var longshot := RunData.new()
	longshot.revolver = preload("res://data/revolvers/longshot.tres")
	check(longshot.pouch_capacity == 24, "Longshot shares the same limit")
	check(runs.economy.removal_price == 40, "Removal costs $40")

	# Campaign ignores copy limits for both rewards and purchases.
	var rare: BulletDefinition
	var uncommon: BulletDefinition
	for bullet in DuelCatalog.BULLETS:
		if bullet.rarity == BulletDefinition.Rarity.RARE and not rare:
			rare = bullet
		if bullet.rarity == BulletDefinition.Rarity.UNCOMMON and not uncommon:
			uncommon = bullet
	var original_size := data.pouch.size()
	data.pouch.append_array([rare, rare, rare, uncommon, uncommon, uncommon, uncommon, uncommon])
	check(data.addable([rare, uncommon]).size() == 2, "Campaign allows repeated rewards")
	var survival := RunData.new()
	survival.stand = LastStandRun.new(LastStandConfig.new(), LastStandState.new())
	survival.pouch.assign([rare, rare, uncommon, uncommon, uncommon])
	check(survival.addable([rare, uncommon]).is_empty(), "Last Stand keeps rarity limits")
	var offer := AmmunitionOffer.new()
	offer.bullet = rare
	offer.price = 1
	data.shop_stock.append(offer)
	data.money = 99
	check(runs.can_buy_ammunition(offer), "Campaign Gunsmith allows a fourth Rare copy")
	data.pouch.resize(original_size)
	check(runs.can_buy_ammunition(offer), "Gunsmith sells a first copy")

	var town := runs.current as TownHub
	town.select_service(TownHub.Service.GUNSMITH)
	var shop := town.services.get_child(0) as Gunsmith
	# Make room in the bandolier: a purchase is packed only while there is space.
	var spare := data.loadout_rounds()[0]
	data.set_packed_quantity(spare, data.packed_quantity(spare) - 1)
	var packed_before_purchase := data.packed_quantity(rare)
	check(runs.try_buy_ammunition(offer, shop) and data.packed_quantity(rare) == packed_before_purchase + 1, "Purchased round starts packed")

	# Fill to capacity: a reward still joins the master pouch and waits in town.
	while data.loadout_rounds().size() < data.pouch_capacity:
		data.pouch.append(DuelCatalog.starting_pouch()[0])
	var extra := AmmunitionOffer.new()
	extra.bullet = DuelCatalog.starting_pouch()[0]
	extra.price = 1
	data.shop_stock.append(extra)
	check(data.pouch_full and runs.can_buy_ammunition(extra), "A full pouch can still buy; the round waits in town")
	data.shop_stock.erase(extra)
	var screen: RewardScreen = await reward_screen()
	check(screen != null, "Reward screen opens")
	if not screen:
		finish()
		return
	var options := screen.card_container.get_child_count()
	check(options > 0 and screen.instruction.text.begins_with("Bandolier full"), "Full bandolier explains where the reward goes")
	check(not screen.has_signal(&"swap_requested"), "Reward screen has no swap step")
	var offered := (screen.card_container.get_child(0) as BulletCard).bullet
	var owned_before := data.pouch.size()
	var offered_before := data.copies_of(offered)
	var packed_offered_before := data.packed_quantity(offered)
	var packed_before := data.loadout_rounds().map(func(b: BulletDefinition): return b.id)
	packed_before.sort()
	screen.card_container.get_child(0).pressed.emit()
	await get_tree().process_frame
	check(runs.current is TownHub, "Picking a reward returns to town")
	check(data.pouch.size() == owned_before + 1 and data.copies_of(offered) == offered_before + 1, "The reward joins the master pouch")
	check(data.loadout_rounds().size() == data.pouch_capacity, "The bandolier stays at capacity")
	var packed_after := data.loadout_rounds().map(func(b: BulletDefinition): return b.id)
	packed_after.sort()
	check(packed_after == packed_before, "Packed rounds are untouched")
	check(data.packed_quantity(offered) == packed_offered_before, "The reward waits in town")
	check(data.adjust_packed_quantity(offered, 1) == false, "Packing it needs a free slot first")
	var first := data.loadout_rounds()[0]
	check(data.adjust_packed_quantity(first, -1) and data.adjust_packed_quantity(offered, 1), "The Loadout swaps it in")
	finish()

func finish() -> void:
	game.free()
	fixture.clean()
	print("Pouch capacity: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
