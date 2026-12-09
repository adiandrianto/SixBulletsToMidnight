extends SceneTree

var failures := 0
const F := EconomyData.Currency.FAVORS
const M := EconomyData.Currency.MONEY

func check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1

func _initialize() -> void:
	exercise_shop.call_deferred()

func check_stock(stock: Array[AmmunitionOffer]) -> void:
	var counts := [0, 0, 0]
	var bullets: Array[BulletDefinition] = []
	for offer in stock:
		check(offer.bullet in DuelCatalog.BULLETS and offer.bullet not in bullets, "distinct catalogue ammunition")
		bullets.append(offer.bullet)
		counts[offer.bullet.rarity] += 1
		check(offer.price == [Vector2i(4, 40), Vector2i(7, 75), Vector2i(12, 125)][offer.bullet.rarity] and not offer.sold, "fresh dual rarity price and availability")
	check(counts == [3, 2, 1], "stock rarity distribution")

func exercise_shop() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	var career := CampaignData.new()
	career.hunter_xp = 1000
	SaveManager.new(fixture.path).save_campaign(career)
	root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var campaign := manager.campaign
	var data := manager.data
	var town := manager.current as TownHub
	var stock: Array[AmmunitionOffer] = data.shop_stock.duplicate()
	var rng_state := manager.rng.state
	check_stock(stock)
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	var shop := town.services.get_child(0) as Gunsmith
	await process_frame
	var minimum: Vector2 = town.get_node("Layout").get_combined_minimum_size()
	check(minimum.x <= 470 and minimum.y <= 264, "shop fits viewport %s" % minimum)
	var offer := stock[0]
	var card := shop.get_node("%Stock").get_child(0) as BulletShopCard
	var expected := data.pouch.duplicate()
	check(card.context.begins_with("4F / $40"), "card shows both prices")
	# Favors: insufficient, then a single purchase despite repeated presses.
	card.pressed.emit()
	check(card.disabled and not offer.sold and data.pouch == expected, "unaffordable Favor purchase rejected")
	manager.add_favors(4)
	card.pressed.emit()
	card.pressed.emit()
	expected.append(offer.bullet)
	check(card.disabled and offer.sold and data.pouch == expected and data.favors == 0 and data.expedition_cash == 0, "single Favor purchase")
	check(town.hud.get_node("%FavorLabel").text == "0", "updated HUD")
	check(not manager.try_buy_ammunition(offer, F, shop) and not manager.try_buy_ammunition(offer, M, shop), "sold offer cannot be bought again")
	# Money: explicit selection, insufficient, then exact.
	shop.payment.money_button.pressed.emit()
	var second := shop.get_node("%Stock").get_child(3) as BulletShopCard
	second.pressed.emit()
	check(not second.offer.sold, "insufficient money rejected")
	manager.earn_money(75)
	check(not second.disabled, "card re-enables once affordable")
	second.pressed.emit()
	expected.append(second.offer.bullet)
	check(second.offer.sold and data.expedition_cash == 0 and data.favors == 0 and data.pouch == expected, "money purchase charges money only")
	check(SaveManager.new(fixture.path).load_campaign().expedition_cash == 0, "cash spend recorded in the ledger")
	town.navigation.current_tab = TownHub.Service.POUCH
	check(town.services.get_child(0).get_node("%Total").text.contains(str(expected.size())), "pouch view reflects purchases")
	manager.add_favors(500)
	shop.purchase_requested.emit(stock[1], F)
	check(not stock[1].sold, "stale shop rejected")
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	shop = town.services.get_child(0) as Gunsmith
	check(data.shop_stock == stock and manager.rng.state == rng_state, "persistent stock across navigation")
	# Removal: confirmation, currency captured at request, re-check at confirmation.
	shop.get_node("%Tabs").current_tab = 1
	var remove := shop.get_node("%RemoveButton") as Button
	check(remove.text.contains("5F / $50"), "removal shows both prices")
	shop.rounds.select(0)
	shop.rounds.item_selected.emit(0)
	remove.pressed.emit()
	check(shop.confirm.visible and data.pouch == expected and data.favors == 500, "confirmation required")
	shop.confirm.canceled.emit()
	shop.confirm.confirmed.emit()
	check(data.pouch == expected and data.favors == 500, "cancel does not charge")
	remove.pressed.emit()
	manager.pay(Vector2i(500, 0), F)
	shop.confirm.confirmed.emit()
	check(data.pouch == expected and data.favors == 0 and remove.disabled, "re-check funds at confirmation")
	shop.payment.money_button.pressed.emit()
	manager.earn_money(50)
	shop.rounds.select(0)
	shop.rounds.item_selected.emit(0)
	remove.pressed.emit()
	shop.confirm.confirmed.emit()
	shop.confirm.confirmed.emit()
	expected.remove_at(0)
	check(data.pouch == expected and data.expedition_cash == 0, "single removal paid in money")
	shop.payment.favors_button.pressed.emit()
	manager.add_favors(500)
	var balance := data.favors
	while expected.size() > BountyRun.MIN_POUCH:
		shop.rounds.select(0)
		shop.rounds.item_selected.emit(0)
		remove.pressed.emit()
		shop.confirm.confirmed.emit()
		expected.remove_at(0)
		balance -= 5
		check(data.pouch == expected and data.favors == balance, "single atomic removal")
	check(remove.disabled and not manager.try_remove_ammunition(expected[0], F, shop), "nine-round minimum")
	check(not manager.try_remove_ammunition(BulletDefinition.new(), F, shop), "unowned round rejected")
	check(manager.rng.state == rng_state, "transactions do not roll stock")
	# Trinket: both currencies, single sale.
	var item := data.shop_trinket
	data.favors = 11
	shop.trinket_requested.emit(F)
	check(not data.shop_trinket_sold, "insufficient Favors for Trinket")
	manager.earn_money(125)
	shop.trinket_requested.emit(M)
	shop.trinket_requested.emit(M)
	check(data.shop_trinket_sold and data.owned_trinkets == [item.id] and data.expedition_cash == 0 and data.favors == 11, "Trinket bought once with money")
	# Next encounter, refresh and defeat.
	town.navigation.current_tab = TownHub.Service.BOARD
	town.contract_selected.emit(manager.offered[0])
	var combat := manager.current as CombatScreen
	check(combat.duel.pouch == expected and data.shop_stock == stock, "next encounter uses edited pouch")
	combat.combat_finished.emit(true, 10, combat.duel.pouch)
	await process_frame
	var reward := manager.current as RewardScreen
	var refreshed: Array[AmmunitionOffer] = data.shop_stock.duplicate()
	check_stock(refreshed)
	reward.choice_requested.emit(AmmunitionRewards.SKIP)
	check(data.shop_stock == refreshed, "claim does not refresh again")
	town = manager.current as TownHub
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	shop = town.services.get_child(0) as Gunsmith
	check(not manager.try_buy_ammunition(stock[1], F, shop), "obsolete offer rejected")
	town.navigation.current_tab = TownHub.Service.BOARD
	town.contract_selected.emit(manager.offered[0])
	combat = manager.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame
	check(manager.current is RunResult and data.shop_stock == refreshed, "defeat preserves stock")
	game.free()
	fixture.clean()
	await process_frame
	print("Gunsmith failures: ", failures)
	quit(int(failures > 0))
