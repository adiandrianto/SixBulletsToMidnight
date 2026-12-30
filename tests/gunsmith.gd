extends Node
## Gunsmith shelf: stock and prices, select/deselect, running total, buying the
## whole selection at once, copy limits, trinkets, a full bandolier, stale
## shops, saves and the restock after the next fight.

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
		check(offer.price == EconomyData.new().ammunition_prices[offer.bullet.rarity] and not offer.sold, "fresh rarity price and availability")
	check(counts == [3, 2, 1], "stock rarity distribution")

func item_for(shop: Gunsmith, offer: AmmunitionOffer) -> ShelfItem:
	for item in shop.items:
		if item.offer == offer:
			return item
	return null

func trinket_item(shop: Gunsmith) -> ShelfItem:
	for item in shop.items:
		if item.trinket:
			return item
	return null

func set_money(manager: RunManager, amount: int) -> void:
	manager.pay(manager.data.money)
	manager.earn_money(amount)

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
	# Chapter 1 sells no Rare rounds; Chapter 4 allows every rarity.
	check(manager.data.shop_stock.all(func(o: AmmunitionOffer) -> bool: return o.bullet.rarity <= BulletDefinition.Rarity.UNCOMMON), "Chapter 1 Gunsmith sells no Rare rounds")
	manager.start_chapter(manager.campaign.find_chapter(&"chapter_04"))
	var data := manager.data
	var town := manager.current as TownHub
	var stock: Array[AmmunitionOffer] = data.shop_stock.duplicate()
	var rng_state := manager.rng.state
	check_stock(stock)
	town.select_service(TownHub.Service.GUNSMITH)
	var shop := town.services.get_child(0) as Gunsmith
	await get_tree().process_frame

	# Three shelves: Common rounds, Uncommon and Rare rounds, trinkets.
	check(shop.get_node("%Common").find_children("*", "ShelfItem", true, false).size() == 3, "Common shelf holds the three Common rounds")
	check(shop.get_node("%Fine").find_children("*", "ShelfItem", true, false).size() == 3, "Fine shelf holds the Uncommon and Rare rounds")
	check(shop.get_node("%Trinkets").find_children("*", "ShelfItem", true, false).size() == (1 if data.shop_trinket else 0), "Trinket shelf holds the trinket")
	check(not shop.has_node("%Tabs") and not shop.has_node("%RemoveButton"), "No Buy/Remove tabs")
	check(shop.get_node("%Placeholder").visible, "Cabinet placeholder shows until a texture is set")
	check(shop.get_node("%Cabinet").get_global_rect().end.y <= 246, "Cabinet clears the town navigation")

	# Nothing selected at first.
	set_money(manager, 0)
	shop.refresh()
	check(shop.selected_items().is_empty() and shop.buy.disabled and shop.get_node("%Total").text == "$0", "Starts with nothing selected")

	# Select and deselect.
	var common := item_for(shop, stock[0])
	check(common.button.tooltip_text == common.title() and common.tag.text == "$%d" % common.price, "Price stays on the tag and out of the tooltip")
	common.button.pressed.emit()
	check(common.selected and shop.total() == stock[0].price and shop.get_node("%Count").text == "1 item selected", "Click selects an item")
	check(shop.buy.disabled and shop.buy.text == "Not enough money" and shop.get_node("%After").text.begins_with("Need $"), "Can't buy what you can't afford")
	common.button.pressed.emit()
	check(not common.selected and shop.total() == 0 and shop.get_node("%Count").text == "Nothing selected", "Click again deselects it")

	# Buy two rounds at once.
	var second := item_for(shop, stock[3])
	common.button.pressed.emit()
	second.button.pressed.emit()
	var price := stock[0].price + stock[3].price
	check(shop.total() == price, "Total adds the selection")
	set_money(manager, price)
	shop.refresh()
	check(not shop.buy.disabled and shop.get_node("%After").text == "Money after: $0", "Affordable selection can be bought")
	var expected := data.pouch.duplicate()
	shop.buy.pressed.emit()
	shop.buy.pressed.emit()
	expected.append_array([stock[0].bullet, stock[3].bullet])
	check(stock[0].sold and stock[3].sold and data.pouch == expected and data.money == 0, "One payment buys the whole selection, once")
	check(shop.selected_items().is_empty() and shop.get_node("%Count").text.begins_with("Bought 2 items"), "Selection clears and the purchase is confirmed")
	check(town.hud.get_node("%MoneyLabel").text == "0", "updated HUD")
	common.button.pressed.emit()
	check(not common.selected and common.button.disabled and common.get_node("%Sold").visible, "A sold item can't be selected")
	check(not manager.try_buy_ammunition(stock[0], shop), "sold offer cannot be bought again")
	check(SaveManager.new(fixture.path).load_campaign().campaign.checkpoint.money == 0, "purchase saved in the checkpoint")

	# Campaign purchases remain available even with duplicate rares.
	var rare_offer: AmmunitionOffer = stock.filter(func(o: AmmunitionOffer) -> bool: return o.bullet.rarity == BulletDefinition.Rarity.RARE).front()
	var rare := item_for(shop, rare_offer)
	data.pouch.append_array([rare_offer.bullet, rare_offer.bullet])
	shop.refresh()
	rare.button.pressed.emit()
	check(rare.selected and manager.selection_allowed([rare_offer], false), "Campaign allows a third Rare copy")
	rare.button.pressed.emit()
	data.pouch.erase(rare_offer.bullet)
	data.pouch.erase(rare_offer.bullet)
	shop.refresh()
	check(not rare.button.disabled, "Deselected offer stays available")
	check(not manager.selection_allowed([stock[1], stock[1]], false), "An offer can't be bought twice in one selection")

	# A round and the trinket together; a full bandolier still buys.
	while data.loadout_rounds().size() < data.pouch_capacity:
		data.pouch.append(DuelCatalog.starting_pouch()[0])
	var packed_before := data.loadout_rounds().size()
	var trinket := trinket_item(shop)
	var round_item := item_for(shop, stock[1])
	if trinket:
		var bundle := stock[1].price + data.economy.price_of_trinket(data.shop_trinket)
		set_money(manager, bundle)
		shop.refresh()
		round_item.button.pressed.emit()
		trinket.button.pressed.emit()
		check(shop.total() == bundle and not shop.buy.disabled, "Round and trinket total together")
		var item := data.shop_trinket
		shop.buy.pressed.emit()
		check(stock[1].sold and data.shop_trinket_sold and item.id in data.owned_trinkets and data.money == 0, "Round and trinket bought in one go")
		check(data.loadout_rounds().size() == packed_before and stock[1].bullet in data.loadout_rounds(true), "Past a full bandolier the new round waits in town")
		check(trinket.button.disabled and trinket.get_node("%Sold").visible, "Trinket shows sold")

	# A stale shop is refused; stock and RNG persist across navigation.
	set_money(manager, 500)
	shop.purchase_requested.emit([stock[2]] as Array[AmmunitionOffer], false)
	check(stock[2].sold, "the open shop can buy")
	town.select_service(TownHub.Service.LOADOUT)
	stock[4].sold = false
	shop.purchase_requested.emit([stock[4]] as Array[AmmunitionOffer], false)
	check(not stock[4].sold, "stale shop rejected")
	town.select_service(TownHub.Service.GUNSMITH)
	shop = town.services.get_child(0) as Gunsmith
	check(data.shop_stock == stock and manager.rng.state == rng_state, "persistent stock across navigation")
	check(shop.selected_items().is_empty(), "Reopening starts with nothing selected")

	# Next encounter restocks the shelf.
	town.select_service(TownHub.Service.BOARD)
	town.contract_selected.emit(manager.offered[0])
	var combat := manager.current as CombatScreen
	check(combat != null, "next encounter starts")
	if combat:
		combat.combat_finished.emit(true, 10, combat.duel.pouch)
		await get_tree().process_frame
		var reward := manager.current as RewardScreen
		var refreshed: Array[AmmunitionOffer] = data.shop_stock.duplicate()
		check_stock(refreshed)
		if reward:
			reward.choice_requested.emit(AmmunitionRewards.SKIP)
		check(data.shop_stock == refreshed, "claim does not refresh again")
		town = manager.current as TownHub
		town.select_service(TownHub.Service.GUNSMITH)
		shop = town.services.get_child(0) as Gunsmith
		check(not manager.try_buy_ammunition(stock[1], shop), "obsolete offer rejected")
	game.free()
	fixture.clean()
	print("Gunsmith failures: %d" % failures)
	get_tree().quit(int(failures > 0))
