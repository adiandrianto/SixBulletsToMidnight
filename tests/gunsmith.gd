extends Node

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1

func _ready() -> void:
	exercise_shop.call_deferred()

func check_stock(stock: Array[AmmunitionOffer]) -> void:
	var counts := [0, 0, 0]
	var bullets: Array[BulletDefinition] = []
	for offer in stock:
		check(offer.bullet in DuelCatalog.BULLETS and offer.bullet not in bullets, "distinct catalogue ammunition")
		bullets.append(offer.bullet)
		counts[offer.bullet.rarity] += 1
		check(offer.price == [4, 7, 12][offer.bullet.rarity] and not offer.sold, "fresh rarity price and availability")
	check(counts == [3, 2, 1], "stock rarity distribution")

func exercise_shop() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	var career := CampaignData.new()
	career.profile.hunter_xp = 1000
	# Rank-gated rounds also need their minimum chapter (Deadeye Round: Chapter 4).
	career.profile.unlocked_chapter_ids = PackedStringArray(["chapter_01", "chapter_02", "chapter_03", "chapter_04"])
	SaveManager.new(fixture.path).save_campaign(career)
	add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	# Chapter 1 sells Common rounds only; Chapter 4 allows every rarity.
	check(manager.data.shop_stock.all(func(o: AmmunitionOffer) -> bool: return o.bullet.rarity == BulletDefinition.Rarity.COMMON), "Chapter 1 Gunsmith sells Common rounds only")
	manager.start_chapter(manager.campaign.find_chapter(&"chapter_04"))
	var data := manager.data
	var town := manager.current as TownHub
	var stock: Array[AmmunitionOffer] = data.shop_stock.duplicate()
	var rng_state := manager.rng.state
	check_stock(stock)
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	var shop := town.services.get_child(0) as Gunsmith
	await get_tree().process_frame
	var minimum: Vector2 = town.get_node("Layout").get_combined_minimum_size()
	check(minimum.x <= 470 and minimum.y <= 264, "shop fits viewport %s" % minimum)
	var offer := stock[0]
	var card := shop.get_node("%Stock").get_child(0) as BulletShopCard
	var expected := data.pouch.duplicate()
	check(card.get_node("%MoneyLabel").text == "4", "card shows the Money price")
	# A repeated press must only charge once.
	card.pressed.emit()
	check(card.disabled and not offer.sold and data.pouch == expected, "unaffordable Money purchase rejected")
	manager.earn_money(4)
	card.pressed.emit()
	card.pressed.emit()
	expected.append(offer.bullet)
	check(card.disabled and offer.sold and data.pouch == expected and data.money == 0, "single Money purchase")
	check(town.hud.get_node("%MoneyLabel").text == "0", "updated HUD")
	check(not manager.try_buy_ammunition(offer, shop), "sold offer cannot be bought again")
	# Pay the exact balance for the second offer.
	var second := shop.get_node("%Stock").get_child(3) as BulletShopCard
	second.pressed.emit()
	check(not second.offer.sold, "insufficient money rejected")
	manager.earn_money(second.offer.price)
	check(not second.disabled, "card re-enables once affordable")
	second.pressed.emit()
	expected.append(second.offer.bullet)
	check(second.offer.sold and data.money == 0 and data.pouch == expected, "money purchase charges money only")
	check(SaveManager.new(fixture.path).load_campaign().campaign.checkpoint.money == 0, "purchase saved in the checkpoint")
	town.navigation.current_tab = TownHub.Service.LOADOUT
	check(town.services.get_child(0).get_node("%Total").text.contains(str(expected.size())), "pouch view reflects purchases")
	manager.earn_money(500)
	shop.purchase_requested.emit(stock[1])
	check(not stock[1].sold, "stale shop rejected")
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	shop = town.services.get_child(0) as Gunsmith
	check(data.shop_stock == stock and manager.rng.state == rng_state, "persistent stock across navigation")
	# Removal rechecks the price and balance when confirmed.
	shop.get_node("%Tabs").current_tab = 1
	var remove := shop.get_node("%RemoveButton") as Button
	check(remove.text.contains("$5"), "removal shows the Money price")
	shop.rounds.select(0)
	shop.rounds.item_selected.emit(0)
	remove.pressed.emit()
	check(shop.confirm.visible and data.pouch == expected and data.money == 500, "confirmation required")
	shop.confirm.canceled.emit()
	shop.confirm.confirmed.emit()
	check(data.pouch == expected and data.money == 500, "cancel does not charge")
	remove.pressed.emit()
	manager.pay(500)
	shop.confirm.confirmed.emit()
	check(data.pouch == expected and data.money == 0 and remove.disabled, "re-check funds at confirmation")
	manager.earn_money(5)
	shop.rounds.select(0)
	shop.rounds.item_selected.emit(0)
	remove.pressed.emit()
	shop.confirm.confirmed.emit()
	shop.confirm.confirmed.emit()
	expected.remove_at(0)
	check(data.pouch == expected and data.money == 0, "single removal paid in money")
	manager.earn_money(500)
	var balance := data.money
	while expected.size() > BountyRun.MIN_POUCH:
		shop.rounds.select(0)
		shop.rounds.item_selected.emit(0)
		remove.pressed.emit()
		shop.confirm.confirmed.emit()
		expected.remove_at(0)
		balance -= 5
		check(data.pouch == expected and data.money == balance, "single atomic removal")
	check(remove.disabled and not manager.try_remove_ammunition(expected[0], shop), "nine-round minimum")
	check(not manager.try_remove_ammunition(BulletDefinition.new(), shop), "unowned round rejected")
	check(manager.rng.state == rng_state, "transactions do not roll stock")
	# Trinket: insufficient funds, single sale.
	var item := data.shop_trinket
	data.money = 11
	shop.trinket_requested.emit()
	check(not data.shop_trinket_sold, "insufficient Money for Trinket")
	manager.earn_money(1)
	shop.trinket_requested.emit()
	shop.trinket_requested.emit()
	check(data.shop_trinket_sold and data.owned_trinkets == [item.id] and data.money == 0, "Trinket bought once with money")
	# Next encounter, refresh and defeat.
	town.navigation.current_tab = TownHub.Service.BOARD
	town.contract_selected.emit(manager.offered[0])
	var combat := manager.current as CombatScreen
	check(combat.duel.pouch == expected and data.shop_stock == stock, "next encounter uses edited pouch")
	combat.combat_finished.emit(true, 10, combat.duel.pouch)
	await get_tree().process_frame
	var reward := manager.current as RewardScreen
	var refreshed: Array[AmmunitionOffer] = data.shop_stock.duplicate()
	check_stock(refreshed)
	reward.choice_requested.emit(AmmunitionRewards.SKIP)
	check(data.shop_stock == refreshed, "claim does not refresh again")
	town = manager.current as TownHub
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	shop = town.services.get_child(0) as Gunsmith
	check(not manager.try_buy_ammunition(stock[1], shop), "obsolete offer rejected")
	town.navigation.current_tab = TownHub.Service.BOARD
	town.contract_selected.emit(manager.offered[0])
	combat = manager.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await get_tree().process_frame
	check(manager.current is RunResult and data.shop_stock == refreshed, "defeat preserves stock")
	game.free()
	fixture.clean()
	await get_tree().process_frame
	print("Gunsmith failures: ", failures)
	get_tree().quit(int(failures > 0))
