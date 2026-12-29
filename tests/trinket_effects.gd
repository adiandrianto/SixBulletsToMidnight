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
	duel.trinkets.equipped.assign([&"watch", &"bandolier"])
	duel.start(DuelCatalog.ENEMIES[0], 30, 12)
	check(duel.tp == mini(duel.max_tp, duel.starting_tp + 2), "Pocket Watch starting TP")
	check(duel.ammo.hand.size() == duel.revolver.reserve_capacity + 1, "Bandolier reserve capacity")
	var golden := 0
	for chamber in duel.ammo.chambers:
		golden += int(chamber.modifier == Chamber.Modifier.GOLDEN)
	check(golden == duel.revolver.golden_indices.size(), "Only native Golden chambers remain")
	duel.start(DuelCatalog.ENEMIES[0], 30, 12)
	check(duel.ammo.hand.size() == duel.revolver.reserve_capacity + 1, "Bandolier resets each combat")

	duel.trinkets.equipped.assign([&"medal", &"fang"])
	duel.start(DuelCatalog.ENEMIES[0], 30, 17)
	duel.hp = duel.max_hp - 1
	duel.convert_excess_healing(4)
	check(duel.block == 4, "Doctor's Medal converts excess healing")
	duel.apply_poison(2)
	duel.apply_poison(2)
	check(duel.foe_status.poison == 6, "Snake Fang adds two stacks once")
	for id in ["casing", "medal", "badge", "horseshoe", "flask", "spur"]:
		check(TrinketManager.ITEMS[id].rarity == BulletDefinition.Rarity.COMMON, "%s is Common" % id)
	for id in ["tooth", "cylinder", "resolve"]:
		check(not TrinketManager.ITEMS.has(id), "%s removed from catalog" % id)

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
	check(duel.trinkets.available(&"spur", duel.turn + 1), "Spur refreshes next turn")
	duel.trinkets.equipped.assign([&"coin", &"ledger", &"second_chance"])
	var elite := DuelCatalog.ENEMIES[0].duplicate() as EnemyDefinition
	elite.tier = EnemyDefinition.Tier.ELITE
	elite.max_hp = 100
	duel.start(elite, 10, 42)
	duel.max_hp = 20
	duel.enemy_block = 2
	duel.player_attack(2)
	duel.player_attack(1, false)
	check(duel.player_attack(1) == 5 and duel.player_attack(1) == 1, "Shot bonuses stack once after blocked and combo hits")
	duel.turn += 1
	duel.hp = 11
	check(duel.player_attack(1) == 3, "Ledger alone above half HP")
	var revived := false
	var missed := false
	for seed_value in 60:
		duel.start(elite, 10, seed_value)
		duel.max_hp = 21
		duel.hurt_player(99, true)
		if duel.hp == 11:
			revived = true
			check(not duel.trinkets.available(&"second_chance", duel.turn), "Only one spin per combat")
			duel.hurt_player(99, true)
		else:
			missed = true
		check(duel.hp == 0, "Empty chamber or second lethal hit defeats hunter")
		if revived and missed:
			break
	check(revived and missed, "Both roulette outcomes reachable")
	duel.trinkets.equipped.assign([&"horseshoe"])
	duel.start(elite, 10, 17)
	var expected := RandomNumberGenerator.new()
	expected.state = duel.rng.state
	var payouts := 0
	for i in 100:
		duel.tp = 0
		duel.turn += 1
		duel.combos.clear_turn()
		duel.resolving_shot = true
		duel.state = Duel.State.SHOT_RESOLUTION
		var candidate := ComboResolver.MatchResult.new()
		candidate.combo = ComboDefinition.new()
		candidate.combo.reward = ComboDefinition.Reward.BLOCK
		candidate.shot = ShotRecord.new()
		duel.activate_combo(candidate)
		check(duel.tp == int(expected.randf() < 0.33), "Horseshoe rolls independently per combo")
		payouts += duel.tp
	check(payouts > 0 and payouts < 100, "Horseshoe can hit or miss")
	duel.free()
	check(TrinketManager.ITEMS[&"badge"].amount == 50, "Badge pays fifty dollars")
	check(SaveManager.new().migrate_trinkets(["blood_money", "badge"]) == ["badge"], "Old trinkets merge without duplicate badges")

	var run_data := RunData.new()
	run_data.max_trinket = 2
	run_data.owned_trinkets.assign([&"watch", &"bandolier", &"flask"])
	check(TrinketManager.equip(run_data, &"watch", 0), "first trinket equips")
	check(TrinketManager.equip(run_data, &"bandolier", 1), "second trinket equips")
	check(not TrinketManager.equip(run_data, &"flask", 2) and run_data.equipped_trinkets.size() == 2,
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
	screen.spin_seconds = 0
	screen_duel.trinkets.equipped.assign([&"second_chance"])
	screen_duel.hurt_player(999, true)
	check(screen.spinning_for_life, "Lethal damage opens Second Chance")
	await get_tree().create_timer(1.1).timeout
	check(not screen.spinning_for_life and screen.can_process(), "Spin returns control")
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
	manager.data.owned_trinkets.assign([&"blood_money", &"badge", &"tooth", &"cylinder"])
	manager.data.equipped_trinkets.assign([&"blood_money", &"cylinder", &"tooth"])
	var snapshot := manager.campaign.data.duplicate(true) as CampaignData
	snapshot.campaign.checkpoint = manager.run_snapshot({}, &"")
	snapshot.profile.discovered_combo_ids = PackedStringArray(["AA", "PP", "BB", "AAA"])
	snapshot.campaign.checkpoint.combos = {"PP": 2, "C15": 1}
	snapshot.campaign.checkpoint.owned_trinkets.append(&"resolve")
	snapshot.campaign.chapter_checkpoint = snapshot.campaign.checkpoint.duplicate(true)
	var storage := SaveManager.new(fixture.path)
	check(storage.save_campaign(snapshot) == OK, "Write legacy trinket fixture")
	var current := storage.read_campaign(fixture.path)
	check(current.profile.discovered_combo_ids == PackedStringArray(["AA", "PP", "BB", "AAA"]), "Current saves keep two-round combo discoveries")
	check(current.campaign.chapter_checkpoint.combos.get("PP") == 2, "Current saves keep two-round combo totals")
	# The same save written by an older build, where those IDs meant removed combos.
	var fields: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture.path))
	fields.save_version = 9
	var legacy := FileAccess.open(fixture.path, FileAccess.WRITE)
	legacy.store_string(JSON.stringify(fields))
	legacy.close()
	var migrated := storage.read_campaign(fixture.path)
	check(migrated.profile.discovered_combo_ids == PackedStringArray(["FPP", "FBB", "AAA"]), "Keep status combo discoveries")
	check(migrated.campaign.chapter_checkpoint.combos == {"FPP": 2}, "Update saved combo totals")
	check(migrated != null and migrated.campaign.checkpoint.get("owned_trinkets") == ["badge"] and migrated.campaign.checkpoint.get("equipped_trinkets") == ["badge"], "Campaign save merges Blood Money into equipped Badge")
	manager.data.owned_trinkets.assign([&"badge"])
	manager.data.equipped_trinkets.assign([&"badge"])
	campaign_screen.duel.trinkets.equipped.assign([&"badge"])
	var original_money := manager.data.money
	var payout := manager.data.contract_reward(contract)
	campaign_screen.combat_finished.emit(true, 20, campaign_screen.duel.pouch)
	await get_tree().process_frame
	check(manager.data.money == original_money + payout + 50, "Badge adds fifty dollars to victory payout")
	game.free()
	fixture.clean()
	print("Trinket effect failures: ", failures)
	get_tree().quit(int(failures > 0))
