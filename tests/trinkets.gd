extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var data := manager.data
	var town := manager.current as TownHub
	town.select_service(TownHub.Service.GUNSMITH)
	var shop := town.services.get_child(0) as Gunsmith
	var offer := data.shop_trinket
	var item: ShelfItem = shop.items.filter(func(i: ShelfItem) -> bool: return i.trinket != null).front()
	item.button.pressed.emit()
	shop.buy.pressed.emit()
	check(data.owned_trinkets.is_empty() and shop.buy.disabled, "insufficient funds")
	manager.earn_money(50)
	shop.refresh()
	shop.buy.pressed.emit()
	shop.buy.pressed.emit()
	check(data.money == 50 - manager.economy.price_of_trinket(offer) and data.owned_trinkets == [offer.id] and data.shop_trinket_sold, "one trinket transaction")
	town.select_service(TownHub.Service.LOADOUT)
	var inventory := town.services.get_child(0) as TownHub.Loadout
	inventory.get_node("%Tabs").current_tab = 1
	inventory.trinket_buttons[offer.id].pressed.emit()
	check(data.equipped_trinkets == [offer.id], "inventory equips")
	var saved_slots := data.max_trinket
	data.max_trinket = 1
	var second_id: StringName = &"ace" if offer.id != &"ace" else &"flask"
	data.owned_trinkets.append(second_id)
	town.select_service(TownHub.Service.BOARD)
	town.select_service(TownHub.Service.LOADOUT)
	inventory = town.services.get_child(0) as TownHub.Loadout
	check(inventory.trinket_buttons[second_id].disabled, "Full loadout disables Equip")
	inventory.trinket_buttons[offer.id].pressed.emit()
	check(not inventory.trinket_buttons[second_id].disabled, "Unequip frees a slot")
	data.max_trinket = saved_slots
	data.owned_trinkets.assign(TrinketManager.ITEMS.keys())
	data.equipped_trinkets.assign([&"ace", &"tooth", &"resolve"])
	TrinketManager.equip(data, &"flask", 1)
	check(data.equipped_trinkets == [&"ace", &"flask", &"resolve"] and &"tooth" in data.owned_trinkets, "replace retains ownership")
	check(TrinketManager.random_unowned(data, manager.rng) == null, "exhausted pool")
	data.owned_trinkets.erase(&"fang")
	data.equipped_trinkets.assign([&"blood_money", &"flask"])
	town.select_service(TownHub.Service.BOARD)
	var high := preload("uid://be6vbjdfpj18c")  # res://run/contracts/sheriff.tres
	data.current_offers.assign([high])
	town.contract_selected.emit(high)
	var screen := manager.current as CombatScreen
	check(not TrinketManager.equip(data, &"ace", 2), "combat equipment locked")
	screen.combat_finished.emit(true, 21, screen.duel.pouch)
	await process_frame
	check(manager.current is RewardScreen and data.money == 50 - manager.economy.price_of_trinket(offer) + data.contract_reward(high) + 3 and data.hp == 21 + manager.economy.bounty_recovery_hp * int(manager.economy.bounty_recovery_enabled) + 3, "lieutenant reward plus Blood Money and Flask")
	check(data.owned_trinkets.count(&"fang") == 1 and data.shop_trinket == null, "automatic unowned reward")
	(manager.current as RewardScreen).choice_requested.emit(-1)
	manager.start_run()
	check(manager.data.equipped_trinkets.is_empty() and manager.data.owned_trinkets.is_empty(), "new run clears trinkets")
	game.free()
	fixture.clean()
	check_duel()
	await process_frame
	print("Trinket failures: ", failures)
	quit(int(failures > 0))

func check_duel() -> void:
	var d := Duel.new()
	d.pouch = DuelCatalog.starting_pouch()
	d.trinkets.equipped.assign([&"spur", &"tooth", &"fang"])
	d.start(DuelCatalog.ENEMIES[0], 40, 1)
	var swap := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres
	d.use_skill(swap)
	d.cancel_target()
	check(d.trick_cost(swap) == 0, "cancel preserves spur")
	d.use_skill(swap)
	d.target(false, 0)
	d.target(false, 1)
	check(d.tp == d.starting_tp and d.trick_cost(swap) == swap.cost, "first completed switcheroo free")
	d.enemy_block = 12
	for i in 3:
		EffectResolver.apply(d, DuelCatalog.BULLETS[0], ShotRecord.new(), 2.0)
	check(d.enemy_hp == 21, "blocked attack preserves tooth and golden multiplier excludes bonus")
	for i in 2:
		EffectResolver.apply(d, DuelCatalog.BULLETS[9], ShotRecord.new(), 2.0)
	check(d.foe_status.poison == 22, "poison stacks once at flat strength")
	d.trinkets.equipped.assign([&"ace", &"horseshoe", &"resolve"])
	d.start(DuelCatalog.ENEMIES[0], 40, 5)
	var debug := DuelDebugPanel.new()
	debug.set_slot(d.ammo, 0, DuelCatalog.BULLETS[2])
	d.ammo.eject(1)
	debug.set_slot(d.ammo, 2, DuelCatalog.BULLETS[2])
	d.debug_next_chamber = 0
	d.tp = d.max_tp - 1
	d.spin()
	d.begin_shot_sequence()
	for i in 3:
		d.fire_next_shot()
	check(d.tp == d.max_tp and not d.trinkets.available(&"ace", d.turn), "golden shot restores capped TP")
	check(not d.combos.recent[1].protected and d.best_match.combo.id == &"C15", "dry fire preserves categories without horseshoe")
	var block_before := d.block
	d.finish_shot_sequence(true)
	check(d.block == block_before and d.block == 20, "Iron Wall already gained its flat bonus on the successful shot")
	d.resolve_enemy_turn()
	check(d.trinkets.available(&"ace", d.turn) and not d.trinkets.available(&"horseshoe", d.turn), "turn reset")
	d.start(DuelCatalog.ENEMIES[0], 40, 5)
	check(not d.trinkets.available(&"horseshoe", 1) and TrinketManager.ITEMS[&"horseshoe"].requires_redesign, "horseshoe explicitly retired")
	d.free()
