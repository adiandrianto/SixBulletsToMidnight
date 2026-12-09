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
	check(board.get_node("%Cards").get_child_count() == seeded.size(), "refresh replaces offers")
	check(board.get_node("%Lieutenants").get_child_count() == data.lieutenants.size(), "refresh replaces lieutenants")
	check(board.leader_button.disabled, "boss locked initially")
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
	town.contract_selected.emit(manager.offered[0])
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
