extends Node

const DEADEYE := preload("uid://bel46jn383dk8")  # res://data/bullets/attack++.tres

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise_run.call_deferred()

func exercise_run() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	get_tree().root.add_child(game)
	var manager: RunManager = game.get_node("RunManager")
	var data := manager.data
	manager.rng.seed = 91
	manager.generate_offers()
	var seeded := manager.offered.duplicate()
	manager.rng.seed = 91
	manager.generate_offers()
	check(manager.offered == seeded, "seeded offers")
	var town := manager.current as TownHub
	# The seeded offers replace the initial random selection.
	town.chosen_contract = null
	var board := town.services.get_child(0) as BountyBoard
	for service in [TownHub.Service.DOCTOR, TownHub.Service.GUNSMITH, TownHub.Service.LOADOUT, TownHub.Service.BOARD]:
		town.select_service(service)
		check(town.current_service == service, "Navigation opens service %d across decorative tabs" % service)
		check(not town.navigation.is_tab_disabled(town.navigation.current_tab), "The active service tab is enabled")
	check(manager.offered == seeded, "navigation preserves offers")
	board = town.services.get_child(0)
	board.display(data, manager.offered, data.chapter.gang_leader)
	check(board.get_node("%NormalRows").get_child_count() == seeded.size(), "refresh replaces offers")
	check(board.get_node("%EliteRows").get_child_count() == data.lieutenants.size(), "refresh replaces lieutenants")
	check(not town.start_hunt.disabled and town.chosen_contract == board.card.bounty and data.can_hunt(town.chosen_contract), "Opening the board takes the first huntable contract")
	board.get_node("%BossRows").get_child(0).pressed.emit()
	check(board.card.bounty == data.chapter.gang_leader and town.chosen_contract == null and town.start_hunt.disabled, "Clicking the locked boss previews it and clears the choice")
	town.start_hunt.pressed.emit()
	check(manager.current == town, "locked preview cannot start combat")
	check(not board.card.has_node("%AcceptButton"), "No separate Take Contract button")
	board.get_node("%NormalRows").get_child(1).pressed.emit()
	check(town.chosen_contract == seeded[1] and not town.start_hunt.disabled, "Clicking a row takes that contract")
	board.display(data, manager.offered, data.chapter.gang_leader)
	check(board.card.bounty == seeded[1], "refresh keeps selected normal bounty")
	board.preview(seeded[0])
	check(town.chosen_contract == seeded[1] and manager.current == town, "Previewing without a click preserves the taken contract")
	town.select_service(TownHub.Service.LOADOUT)
	town.select_service(TownHub.Service.BOARD)
	board = town.services.get_child(0)
	check(board.card.bounty == seeded[1] and town.chosen_contract == seeded[1], "Returning to board shows the chosen contract")
	board.get_node("%NormalRows").get_child(0).pressed.emit()
	check(town.chosen_contract == seeded[0], "Clicking a different row replaces the choice")
	await check_layout(data, manager.offered)
	var prefab := preload("uid://ctec7cyga7aum").instantiate() as BountyCard
	prefab.display(seeded[0], 2)
	get_tree().root.add_child(prefab)
	check(prefab.name_label.text == seeded[0].display_name and prefab.description_label.text == seeded[0].enemy.description, "prefab configured before ready")
	prefab.display(seeded[1])
	check(prefab.description_label.text == seeded[1].enemy.description, "Reused card shows current style")
	prefab.free()
	var chapter := data.chapter.duplicate() as ChapterData
	chapter.contract_pool.assign([chapter.contract_pool[0], chapter.contract_pool[0]])
	data.chapter = chapter
	manager.generate_offers()
	check(manager.offered.size() == 1, "small pool has no duplicate")
	data.defeated_enemies.append(manager.offered[0].enemy.get_id())
	manager.generate_offers()
	check(manager.offered.size() == 1, "small pool permits past enemies")
	board.display(data, manager.offered, data.chapter.gang_leader)
	board.get_node("%NormalRows").get_child(0).pressed.emit()
	var accepted: Array[BountyData] = []
	board.contract_selected.connect(func(contract: BountyData) -> void: accepted.append(contract))
	var expected := board.card.bounty
	board.select(expected)
	check(accepted == [expected], "A row selection emits the chosen contract once")
	check(manager.current == town and town.chosen_contract == expected, "Taking a replacement stays in town")
	while data.pouch.size() < data.pouch_capacity:
		data.pouch.append(data.pouch[0])
	town.select_service(TownHub.Service.LOADOUT)
	var loadout := town.services.get_child(0) as TownHub.Loadout
	check(town.services.get_child_count() == 1, "One loadout service")
	var round_type := data.pouch[0]
	var inventory_size := data.pouch.size()
	for bullet in data.pouch:
		(loadout.ammo_rows[bullet.id].get_node("%Decrease") as Button).pressed.emit()
	var bar := loadout.get_node("%AmmoBar") as ProgressBar
	check(bar.min_value == BountyRun.MIN_POUCH and bar.max_value == data.pouch_capacity, "Ammo bar uses run limits")
	check(data.loadout_rounds().size() == BountyRun.MIN_POUCH and bar.value == BountyRun.MIN_POUCH, "Unpacking stops at minimum")
	for row in loadout.ammo_rows.values():
		check(row.get_node("%Decrease").disabled, "Every minus button disables at minimum")
	for bullet in data.pouch:
		(loadout.ammo_rows[bullet.id].get_node("%Increase") as Button).pressed.emit()
	check(bar.value == data.pouch_capacity and not town.start_hunt.disabled, "Repacking fills the bar")
	for row in loadout.ammo_rows.values():
		check(row.get_node("%Increase").disabled, "Every plus button disables at capacity")
	var packed_before := data.packed_quantity(round_type)
	var checkpoint_ammo = manager.campaign.data.campaign.checkpoint.reserved_ammo.duplicate()
	var controls := loadout.ammo_rows[round_type.id]
	(controls.get_node("%Decrease") as Button).pressed.emit()
	check(data.packed_quantity(round_type) == packed_before - 1, "Unpack one copy")
	check(manager.campaign.data.campaign.checkpoint.reserved_ammo == checkpoint_ammo, "Loadout edits preserve the chapter checkpoint")
	town.start_hunt.pressed.emit()
	check(data.active_contract == expected, "Start Hunt launches the chosen bounty from another tab")
	var combat := manager.current as CombatScreen
	check(combat.duel.pouch.size() == data.pouch_capacity - 1, "Only packed rounds enter combat")
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await get_tree().process_frame
	check(data.pouch.size() == inventory_size and data.packed_quantity(round_type) == packed_before - 1, "Combat returns rounds alongside the reserved copy")
	check(manager.current is RunResult and data.hunt_stage == 1, "defeat does not advance")
	var profile := RewardProfile.new()
	profile.rarity_weights = [0.0, 0.0, 1.0]
	var reward_rng := RandomNumberGenerator.new()
	reward_rng.seed = 42
	var options := AmmunitionRewards.draw(reward_rng, profile)
	var rare_count := DuelCatalog.BULLETS.filter(func(b: BulletDefinition): return b.rarity == BulletDefinition.Rarity.RARE).size()
	for i in mini(options.size(), rare_count):
		check(options[i].rarity == BulletDefinition.Rarity.RARE, "weighted rare rounds precede fallback draws")
	profile.category_weights = {BulletDefinition.Category.ATTACK: 0.0}
	for bullet in AmmunitionRewards.draw(reward_rng, profile):
		check(bullet.category != BulletDefinition.Category.ATTACK, "category profile")
	game.free()
	fixture.clean()
	await get_tree().process_frame
	print("Bounty board failures: ", failures)
	get_tree().quit(int(failures > 0))

func check_layout(data: RunData, offers: Array[BountyData]) -> void:
	var viewport := SubViewport.new()
	add_child(viewport)
	var hub := preload("res://run/town/town_hub.tscn").instantiate() as TownHub
	viewport.add_child(hub)
	hub.display(data, offers, data.chapter.gang_leader, Callable())
	var board := hub.services.get_child(0) as BountyBoard
	var long_offer := offers[0].duplicate() as BountyData
	long_offer.enemy = offers[0].enemy.duplicate() as EnemyDefinition
	long_offer.enemy.title = "The Notorious Stranger from the Far Side of Midnight"
	long_offer.enemy.description = "Keeps a loaded chamber in reserve. ".repeat(80)
	board.display(data, [long_offer], data.chapter.gang_leader)
	board.preview(data.chapter.gang_leader)
	var hint := data.chapter.gang_leader.enemy.description
	check(not hint.is_empty() and board.card.description_label.text == hint and board.card.tooltip_text.count(hint) == 1, "Boss card shows its fighting style once")
	board.preview(long_offer)
	check(board.card.description_label.text == long_offer.enemy.description, "Preview replaces the boss hint")
	for dimensions in [Vector2i(480, 270), Vector2i(640, 360)]:
		viewport.size = dimensions
		await get_tree().process_frame
		await get_tree().process_frame
		var list: Rect2 = board.get_node("%Roster").get_global_rect()
		var card := board.card.get_global_rect()
		var scroll := board.card.get_node("%DetailScroll").get_global_rect() as Rect2
		check(list.end.x <= card.position.x and card.end.x <= dimensions.x, "Both panels fit at %s" % dimensions)
		check(list.position.y >= hub.hud.get_global_rect().end.y and card.end.y <= hub.navigation_row.position.y, "HUD and navigation clear the board at %s" % dimensions)
		check(card.encloses(scroll), "Description stays inside detail card")
		check(board.card.get_node("%DetailScroll").get_v_scroll_bar().visible, "Long details scroll at %s" % dimensions)
	var boss_row := board.get_node("%BossRows").get_child(0) as Button
	var motion := InputEventMouseMotion.new()
	motion.position = boss_row.get_global_rect().get_center()
	viewport.notify_mouse_entered()
	viewport.push_input(motion, true)
	check(viewport.gui_get_hovered_control() == boss_row, "Bounty rows receive hover on first opening town")
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = motion.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		viewport.push_input(click, true)
	check(board.card.bounty == data.chapter.gang_leader, "Click previews a bounty without switching tabs")
	hub.select_service(TownHub.Service.LOADOUT)
	hub.animation.advance(1.0)
	var loadout := hub.services.get_child(0) as TownHub.Loadout
	for dimensions in [Vector2i(480, 270), Vector2i(640, 360)]:
		viewport.size = dimensions
		for tab in 2:
			loadout.get_node("%Tabs").current_tab = tab
			await get_tree().process_frame
			await get_tree().process_frame
			var tabs: Rect2 = loadout.get_node("%Tabs").get_global_rect()
			var dashboard: Rect2 = loadout.get_node("MarginContainer/Columns/MarginContainer/Dashboard").get_global_rect()
			check(tabs.end.x <= dashboard.position.x and dashboard.end.x <= dimensions.x, "Loadout columns fit at %s" % dimensions)
			check(tabs.position.y >= hub.hud.get_global_rect().end.y and tabs.end.y <= hub.navigation_row.position.y, "Loadout at %s: tabs %s, HUD ends %s, nav starts %s" % [dimensions, tabs, hub.hud.get_global_rect().end.y, hub.navigation_row.position.y])
	viewport.free()
