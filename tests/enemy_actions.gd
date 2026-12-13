extends Node

const DOUBLE := preload("res://data/enemy_actions/attack_5x2.tres")
const SINGLE := preload("res://data/enemy_actions/attack_7.tres")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func validate_enemies(directory: String) -> void:
	for file in ResourceLoader.list_directory(directory):
		var path := directory.path_join(file)
		if file.ends_with("/"):
			validate_enemies(path)
		elif file.ends_with(".tres"):
			var enemy := load(path) as EnemyDefinition
			if enemy:
				check(enemy.validate().is_empty(), path)

func check_slot_options() -> void:
	var slot := EnemyActionSlot.new([
		preload("res://data/enemy_actions/attack_5.tres"),
		preload("res://data/enemy_actions/poison_3.tres"),
		preload("res://data/enemy_actions/block_3.tres"),
	])
	var enemy := EnemyDefinition.new()
	enemy.max_hp = 30
	enemy.actions = [slot]
	var duel := Duel.new()
	var seen := {}
	for seed_value in 32:
		duel.start(enemy, 30, seed_value)
		var option := duel.focus.intent_option
		var move := slot.options[option]
		seen[option] = true
		var state := duel.rng.state
		var preview := EnemyIntentData.from_duel(duel, {})[0]
		duel.focus.select_action(duel.turn, duel.rng)
		check(duel.intent == 0 and duel.focus.intent_option == option and duel.rng.state == state, "Option stays locked during the turn")
		check(preview.category == EnemyIntentData.category_for(move.action_type, 1) and preview.amount == move.amount, "Preview shows the chosen option")
		var blocking := move.action_type == EnemyAction.Type.BLOCK
		check(duel.enemy_block == (3 if blocking else 0), "Only the Block option resolves in preparation")
		duel.phase(Duel.State.COMBO_RESOLUTION)
		duel.resolve_enemy_turn(true)
		check(duel.hp == (25 if move.action_type == EnemyAction.Type.ATTACK else 30), "Only Attack deals damage")
		check(duel.player_status.poison == (3 if move.action_type == EnemyAction.Type.POISON else 0), "Only Poison applies stacks")
		duel.start(enemy, 30, seed_value)
		check(duel.focus.intent_option == option, "Seed reproduces the option")
	check(seen.size() == 3, "All three options are reachable in one slot")
	var objective := BountyObjectiveData.new()
	objective.required_enemy_actions = [EnemyAction.Type.POISON]
	check(objective.eligible(enemy, DuelCatalog.starting_pouch(), duel), "Objectives see secondary options")
	duel.free()

## Enemy Burn lands on the hunter and ticks like any Burn; Quickdraw now opens with a normal hit.
func check_burn_action() -> void:
	var burn := preload("res://data/enemy_actions/burn_3.tres") as EnemyAction
	check(burn.action_type == EnemyAction.Type.BURN and burn.amount == 3, "Burn 3 is a Burn action")
	var enemy := EnemyDefinition.new()
	enemy.max_hp = 30
	enemy.actions = [EnemyActionSlot.new([burn])]
	var duel := Duel.new()
	duel.start(enemy, 30, 1)
	var preview := EnemyIntentData.from_duel(duel, {})[0]
	check(preview.category == EnemyIntentData.Category.BURN and preview.amount == 3 and "Burn" in preview.details, "Burn intent previews as Burn 3")
	duel.phase(Duel.State.COMBO_RESOLUTION)
	duel.resolve_enemy_turn(true)
	check(duel.player_status.burn == 3 and duel.hp == 30, "Enemy Burn adds stacks without direct damage")
	duel.free()
	var quickdraw := preload("res://data/enemies/chapter 1/quickdraw.tres") as EnemyDefinition
	check(quickdraw.opening_action == 0 and quickdraw.action_at(0) == EnemyAction.Type.ATTACK, "Quickdraw's first slot is Attack")
	var opened := {}
	var later := {}
	for seed_value in 24:
		var d := Duel.new()
		d.start(quickdraw, 30, seed_value)
		opened[d.focus.action()] = true
		var plain := quickdraw.duplicate() as EnemyDefinition
		plain.opening_action = -1
		var reference := Duel.new()
		reference.start(plain, 30, seed_value)
		later[seed_value] = d.rng.state == reference.rng.state
		d.free()
		reference.free()
	check(opened.keys() == [EnemyAction.Type.ATTACK], "Quickdraw always opens with Attack")
	check(later.values().all(func(same: bool) -> bool: return same), "An opening move leaves later rolls unchanged")
	var broken := EnemyDefinition.new()
	broken.max_hp = 10
	broken.actions = [EnemyActionSlot.new([burn])]
	broken.opening_action = 3
	check(not broken.validate().is_empty(), "An opening action past the slots is diagnosed")

func check_combined_slot() -> void:
	var attack := EnemyAction.new()
	attack.amount = 5
	var heal := EnemyAction.new()
	heal.action_type = EnemyAction.Type.HEAL
	heal.amount = 4
	var jam := EnemyAction.new()
	jam.action_type = EnemyAction.Type.JAM
	jam.amount = 1
	attack.additional_effects = [heal, jam]
	var slot := EnemyActionSlot.new([attack, SINGLE])
	var enemy := EnemyDefinition.new()
	enemy.max_hp = 30
	enemy.actions = [slot]
	var duel := Duel.new()
	duel.start(enemy, 30, 1)
	var seen := {}
	for seed_value in 32:
		duel.start(enemy, 30, seed_value)
		seen[duel.focus.intent_option] = true
		if duel.focus.intent_option == 1:
			check(EnemyIntentData.from_duel(duel, {}).size() == 1, "Single move excludes combo effects")
	check(seen.size() == 2, "The slot rolls both single and combined actions")
	while duel.focus.intent_option != 0:
		duel.start(enemy, 30, duel.rng.randi())
	var preview := EnemyIntentData.from_duel(duel, {})
	check(preview.size() == 3, "Combined slot previews all three moves")
	check(preview[0].amount == 5 and preview[1].amount == 4 and preview[2].amount == 1, "Combined amounts match")
	check(preview[2].timing == EnemyIntentData.Timing.RESOLVED and preview[0].timing == EnemyIntentData.Timing.PENDING, "Jam resolves before attack and heal")
	check(duel.focus.resolved_effects.size() == 1 and duel.focus.resolved_effects.has(2), "Only Jam resolves in preparation")
	duel.focus.hp = 20
	duel.phase(Duel.State.COMBO_RESOLUTION)
	duel.resolve_enemy_turn(true)
	check(duel.hp == 25 and duel.enemy_hp == 24, "Combined slot attacks and heals in the same turn")
	duel.resolve_enemy_actions(duel.focus, false)
	check(duel.hp == 25 and duel.enemy_hp == 24, "Combined actions cannot resolve twice")
	duel.free()

func _ready() -> void:
	check_combined_slot()
	check_slot_options()
	check_burn_action()
	validate_enemies("res://data/enemies")
	for folder in ResourceLoader.list_directory("res://data/bosses"):
		var name := folder.trim_suffix("/")
		var boss := load("res://data/bosses/%s/%s.tres" % [name, name]) as EnemyDefinition
		while boss:
			check(boss.validate().is_empty(), boss.resource_path)
			boss = boss.next_phase
	var enemy := EnemyDefinition.new()
	enemy.actions.assign([null])
	check("empty action slot 0" in enemy.validate(), "Null action slots are diagnosed")
	enemy.max_hp = 100
	enemy.actions = [EnemyActionSlot.new([DOUBLE]), EnemyActionSlot.new([SINGLE]), EnemyActionSlot.new([DOUBLE])]
	var duel := Duel.new()
	duel.max_hp = 1000
	var first_picks := {}
	var sequences := []
	for seed_value in range(1, 9):
		for replay in 2:
			duel.start(enemy, 1000, seed_value)
			first_picks[duel.intent] = true
			var picks := []
			for i in 12:
				var slot := duel.intent
				picks.append(slot)
				var state := duel.rng.state
				var displayed := EnemyIntentData.from_duel(duel, {})[0]
				duel.focus.select_action(duel.turn, duel.rng)
				check(duel.intent == slot and duel.rng.state == state, "Same turn keeps the draw")
				var move := enemy.move_at(slot, duel.focus.intent_option)
				check(displayed.amount == move.amount and displayed.hits == move.hits, "Preview matches selected move")
				var hp_before := duel.hp
				duel.phase(Duel.State.COMBO_RESOLUTION)
				duel.resolve_enemy_turn(true)
				check(duel.hp == hp_before - move.amount * move.hits, "Executed damage matches preview")
				duel.complete_turn()
			if replay == 0:
				sequences.append(picks)
			else:
				check(sequences.back() == picks, "Seeded replay")
	check(first_picks.size() > 1, "First turn is random")
	var repeated := false
	for picks: Array in sequences:
		for i in range(1, picks.size()):
			repeated = repeated or picks[i] == picks[i - 1]
	check(repeated, "Consecutive repeats allowed")
	var phase_two := EnemyDefinition.new()
	phase_two.max_hp = 30
	phase_two.actions = [EnemyActionSlot.new([SINGLE])]
	enemy.next_phase = phase_two
	duel.advance_phase(duel.focus)
	check(duel.focus.definition == phase_two and duel.intent == 0 and duel.intent_amount == SINGLE.amount, "Phase draws its own intent")
	var state := duel.rng.state
	for turn in range(2, 10):
		duel.focus.select_action(turn, duel.rng)
		check(duel.intent == 0 and duel.rng.state == state, "Single move always plays")
	var contract := BountyData.new()
	contract.enemy = enemy
	contract.veteran_amount_bonus = [2, 0, 4]
	var veteran := VeteranVariantData.new().build_enemy(contract)
	check(veteran.amount_at(0) == 7 and veteran.amount_at(2) == 9 and DOUBLE.amount == 5, "Veteran bonuses are per slot and leave shared moves intact")
	duel.free()
	print("Enemy action failures: ", failures)
	get_tree().quit(int(failures > 0))
