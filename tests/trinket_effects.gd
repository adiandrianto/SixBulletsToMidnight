extends Node

var failures := 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr(label)

func _ready() -> void:
	var duel := Duel.new()
	add_child(duel)
	duel.pouch = DuelCatalog.starting_pouch()
	duel.trinkets.equipped.assign([&"watch", &"bandolier", &"cylinder"])
	duel.start(DuelCatalog.ENEMIES[0], 30, 12)
	check(duel.tp == mini(duel.max_tp, duel.starting_tp + 2), "Pocket Watch starting TP")
	check(duel.ammo.hand.size() == duel.revolver.reserve_capacity + 1, "Bandolier reserve capacity")
	var golden := 0
	for chamber in duel.ammo.chambers:
		golden += int(chamber.modifier == Chamber.Modifier.GOLDEN)
	check(golden == duel.revolver.golden_indices.size() + 1, "Polished Cylinder adds one Golden chamber")
	duel.start(DuelCatalog.ENEMIES[0], 30, 12)
	check(duel.ammo.hand.size() == duel.revolver.reserve_capacity + 1, "Bandolier resets each combat")

	duel.trinkets.equipped.assign([&"medal", &"fang", &"tooth"])
	duel.start(DuelCatalog.ENEMIES[0], 30, 17)
	duel.hp = duel.max_hp - 1
	duel.convert_excess_healing(4)
	check(duel.block == 4, "Doctor's Medal converts excess healing")
	duel.apply_poison(3)
	duel.apply_poison(3)
	check(duel.foe_status.poison == 8, "Snake Fang adds two stacks once")
	duel.enemy_block = 3
	duel.player_attack(3)
	check(duel.trinkets.available(&"tooth", duel.turn), "Vulture's Tooth waits for HP damage")
	duel.enemy_block = 3
	var hp_before := duel.enemy_hp
	duel.player_attack(4)
	check(hp_before - duel.enemy_hp == 4 and not duel.trinkets.available(&"tooth", duel.turn), "Vulture's Tooth adds three to the first damaging hit")

	duel.trinkets.equipped.assign([&"spur", &"casing", &"ace"])
	var selected_tricks: Array[TrickDefinition] = [
		preload("uid://dca6hn2e6ba88"),  # res://data/tricks/switcheroo.tres
		preload("uid://c8f0xa0an3xxw")]  # res://data/tricks/quick_load.tres
	duel.tricks = selected_tricks
	duel.start(DuelCatalog.ENEMIES[0], 30, 20)
	var swap := selected_tricks[0]
	var quick_load := selected_tricks[1]
	check(duel.trick_cost(swap) == 0 and duel.trick_cost(quick_load) == 0, "Spur and Casing show zero TP")
	duel.use_skill(swap)
	duel.target(false, 0)
	duel.target(false, 1)
	check(not duel.trinkets.available(&"spur", duel.turn), "Spur consumed on successful swap")
	duel.use_skill(quick_load)
	duel.target(true, 0)
	duel.target(false, 0)
	check(not duel.trinkets.available(&"casing", duel.turn), "Casing consumed on successful load")
	duel.free()

	var run_data := RunData.new()
	run_data.max_trinket = 2
	run_data.owned_trinkets.assign([&"watch", &"bandolier", &"cylinder"])
	check(TrinketManager.equip(run_data, &"watch", 0), "first trinket equips")
	check(TrinketManager.equip(run_data, &"bandolier", 1), "second trinket equips")
	check(not TrinketManager.equip(run_data, &"cylinder", 2) and run_data.equipped_trinkets.size() == 2,
		"cannot equip beyond max trinket")

	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	var screen_duel := screen.get_node("Duel") as Duel
	screen_duel.max_trinket = 2
	add_child(screen)
	check(screen.trinket_slots.size() == 2 and screen_duel.trinkets.equipped.size() == 2,
		"direct scene caps trinkets and shows matching slots")
	check(screen.trinket_slots[0].artwork.texture == TrinketManager.ITEMS[&"bandolier"].icon and
		screen.trinket_slots[1].artwork.texture == TrinketManager.ITEMS[&"flask"].icon,
		"starting trinkets appear in combat UI")
	check(screen.trinket_slots[0].custom_minimum_size == Vector2(24, 24) and
		screen.trinket_slots[0].focus_mode == Control.FOCUS_NONE,
		"equipped trinket is a passive icon")
	await get_tree().process_frame
	var viewport_rect := screen.get_viewport_rect()
	for card in screen.trinket_slots:
		check(card.is_visible_in_tree() and card.size.x > 0 and card.size.y > 0 and
			viewport_rect.intersects(card.get_global_rect()), "trinket card is visible in the combat viewport")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = screen.trinket_slots[0].get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = click.position
	get_viewport().push_input(motion, true)
	check(get_viewport().gui_get_hovered_control() == screen.trinket_slots[0] and
		screen.trinket_slots[0].tooltip_text.contains("Bandolier"),
		"hovering a combat trinket exposes its tooltip")
	click.pressed = true
	get_viewport().push_input(click, true)
	click.pressed = false
	get_viewport().push_input(click, true)
	check(screen.dialog == null, "clicking a combat trinket has no action")
	screen.free()

	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	add_child(game)
	var manager := game.get_node("RunManager") as RunManager
	check(manager.data.max_trinket == 3, "run uses Duel's configured trinket limit")
	var contract := preload("uid://be6vbjdfpj18c")  # res://run/contracts/sheriff.tres
	manager.data.current_offers.assign([contract])
	(manager.current as TownHub).contract_selected.emit(contract)
	var campaign_screen := manager.current as CombatScreen
	check(campaign_screen.duel.starting_trinkets.is_empty() and campaign_screen.duel.trinkets.equipped.is_empty(),
		"campaign combat only uses equipped inventory trinkets")
	game.free()
	fixture.clean()
	print("Trinket effect failures: ", failures)
	get_tree().quit(int(failures > 0))
