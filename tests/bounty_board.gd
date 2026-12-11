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
	var board := town.services.get_child(0) as BountyBoard
	for tab in [1, 2, 3, 0]:
		town.navigation.current_tab = tab
	check(manager.offered == seeded, "navigation preserves offers")
	board = town.services.get_child(0)
	board.display(data, manager.offered, data.chapter.gang_leader)
	check(board.get_node("%NormalRows").get_child_count() == seeded.size(), "refresh replaces offers")
	check(board.get_node("%EliteRows").get_child_count() == data.lieutenants.size(), "refresh replaces lieutenants")
	check(town.start_hunt.disabled, "Select a contract before starting")
	town.start_hunt.pressed.emit()
	board.get_node("%BossRows").get_child(0).pressed.emit()
	check(board.card.bounty == data.chapter.gang_leader and board.card.accept_button.disabled, "locked boss can be previewed")
	board.card.accept_button.pressed.emit()
	check(manager.current == town, "locked preview cannot start combat")
	board.get_node("%NormalRows").get_child(1).pressed.emit()
	board.display(data, manager.offered, data.chapter.gang_leader)
	check(board.card.bounty == seeded[1] and not board.card.accept_button.disabled, "refresh keeps selected normal bounty")
	board.card.accept_button.pressed.emit()
	board.preview(seeded[0])
	check(town.chosen_contract == seeded[1] and manager.current == town, "Browsing preserves the taken contract")
	town.navigation.current_tab = TownHub.Service.LOADOUT
	town.navigation.current_tab = TownHub.Service.BOARD
	board = town.services.get_child(0)
	check(board.card.bounty == seeded[1] and board.card.accept_button.disabled, "Returning to board shows the chosen contract")
	board.preview(seeded[0])
	board.card.accept_button.pressed.emit()
	check(town.chosen_contract == seeded[0], "Taking a different contract replaces the choice")
	await check_layout(data, manager.offered)
	var prefab := preload("uid://ctec7cyga7aum").instantiate() as BountyCard
	prefab.display(seeded[0], 2)
	get_tree().root.add_child(prefab)
	check(prefab.name_label.text == seeded[0].display_name and prefab.accept_button.disabled, "prefab configured before ready")
	var selections: Array[BountyData] = []
	prefab.selected.connect(func(contract: BountyData) -> void: selections.append(contract))
	prefab.accept_button.pressed.emit()
	check(selections.is_empty(), "locked card cannot select")
	prefab.display(seeded[1])
	prefab.accept_button.pressed.emit()
	check(selections == [seeded[1]], "reused card selects current contract once")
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
	var already_chosen := town.chosen_contract == expected
	board.card.accept_button.pressed.emit()
	check(accepted == ([] if already_chosen else [expected]), "Only a new choice emits selection")
	check(manager.current == town and town.chosen_contract == expected, "Taking a replacement stays in town")
	town.navigation.current_tab = TownHub.Service.LOADOUT
	town.start_hunt.pressed.emit()
	check(data.active_contract == expected, "Start Hunt launches the chosen bounty from another tab")
	var combat := manager.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await get_tree().process_frame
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
	long_offer.fighting_style = "Keeps a loaded chamber in reserve. ".repeat(80)
	board.display(data, [long_offer], data.chapter.gang_leader)
	board.preview(long_offer)
	for dimensions in [Vector2i(480, 270), Vector2i(640, 360)]:
		viewport.size = dimensions
		await get_tree().process_frame
		await get_tree().process_frame
		var list: Rect2 = board.get_node("%Roster").get_global_rect()
		var card := board.card.get_global_rect()
		var button := board.card.accept_button.get_global_rect()
		check(list.end.x <= card.position.x and card.end.x <= dimensions.x, "Both panels fit at %s" % dimensions)
		check(list.position.y >= hub.hud.get_global_rect().end.y and button.end.y <= hub.navigation_row.position.y, "HUD and navigation clear the board at %s" % dimensions)
		check(card.encloses(button), "Accept stays inside detail card")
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
	viewport.free()
