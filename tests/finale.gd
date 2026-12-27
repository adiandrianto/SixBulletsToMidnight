extends Node
## Tobias Vane: set pattern, life drain and Midnight.
## godot --headless --path . res://tests/finale.tscn

const VANE := preload("res://data/bosses/final_undertaker/final_undertaker.tres")
const A := EnemyDefinition.Action
var checks := 0
var failures := 0

func _ready() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + what)

func duel_with(enemy: EnemyDefinition, seed_value := 1) -> Duel:
	var duel := Duel.new()
	duel.max_hp = 200
	duel.pouch = DuelCatalog.starting_pouch()
	duel.starting_trinkets.clear()
	duel.start(enemy, 200, seed_value)
	return duel

## The enemy's half of a turn, without the player firing.
func turn_once(duel: Duel) -> void:
	duel.state = Duel.State.COMBO_RESOLUTION
	duel.resolve_enemy_turn()

func run() -> void:
	var phases: Array[EnemyDefinition] = [VANE, VANE.next_phase, VANE.next_phase.next_phase]
	check(phases[2].next_phase == null, "Three phases")
	for phase in phases:
		check(phase.fixed_order and phase.actions.size() == 4, "%s has a set pattern" % phase.title)
	# The same order whatever the seed.
	for phase in phases:
		var seen := {}
		for seed_value in [1, 2, 3]:
			var foe := EnemyCombatant.new(phase, 0)
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var order := []
			for turn in range(1, 9):
				foe.select_action(turn, rng)
				order.append([foe.action(), foe.base_amount(), foe.hit_count()])
			seen[str(order)] = true
			check(order.slice(0, 4) == order.slice(4, 8), "%s repeats its pattern" % phase.title)
		check(seen.size() == 1, "%s ignores luck" % phase.title)
	for phase: EnemyDefinition in [phases[1], phases[2]]:
		var opener := EnemyCombatant.new(phase, 0)
		opener.select_action(1, RandomNumberGenerator.new())
		check(opener.acts_in_preparation(0), "%s opens with a move that spares the turn of the change" % phase.title)
	# Rising: the first slot is shown, and still comes first on the next turn.
	var foe := EnemyCombatant.new(phases[1], 0)
	var rng := RandomNumberGenerator.new()
	for turn in [1, 2, 3]:
		foe.select_action(turn, rng)
	foe.enter_phase(phases[2], 3, rng)
	check(foe.action() == A.JAM and foe.turns_to_named_move() == 1, "The third phase opens on Jam with Midnight next")
	foe.select_action(4, rng)
	check(foe.action() == A.JAM, "Jam is not used up by the change")
	foe.select_action(5, rng)
	check(foe.turns_to_named_move() == 0 and foe.named_move() == "Midnight", "Then Midnight")
	# Drain heals by the HP lost, and Block denies it.
	for blocked in [false, true]:
		var duel := duel_with(phases[0])
		for i in 4:
			if not duel.focus.selected_effects[0].drain:
				turn_once(duel)
		duel.focus.hp = 10
		duel.block = 100 if blocked else 0
		var amount := duel.intent_amount
		var entries := EnemyIntentData.from_enemy(duel, duel.focus)
		check(entries[0].title() == "Drain", "The intent says Drain")
		duel.resolve_enemy_intent(duel.focus)
		check(duel.focus.hp == (10 if blocked else 10 + amount), "Drain %s" % ("denied by Block" if blocked else "heals Vane"))
		duel.free()
	# Combos weaken Midnight, and only Midnight.
	var duel := duel_with(phases[2])
	var entries := EnemyIntentData.from_enemy(duel, duel.focus)
	check(entries.size() == 1 and entries[0].note == "Midnight in 1", "The turn before announces it")
	turn_once(duel)
	entries = EnemyIntentData.from_enemy(duel, duel.focus)
	check(entries[0].title() == "Midnight" and "combo" in entries[0].note.to_lower(), "Midnight is named, with its answer")
	var full := duel.intent_amount
	var relief: int = duel.focus.selected_effects[0].combo_weakens
	duel.focus.combos_taken = 1
	check(relief > 0 and duel.intent_amount == full - relief, "One combo takes %d off" % relief)
	duel.focus.combos_taken = 9
	check(duel.intent_amount == 0, "Never below zero")
	duel.focus.combos_taken = 1
	var struck := []
	duel.named_move_resolved.connect(func(title: String) -> void: struck.append(title))
	var before := duel.hp
	duel.block = 0
	turn_once(duel)
	check(before - duel.hp == full - relief and struck == ["Midnight"], "The weakened blow lands once")
	check(duel.focus.combos_taken == 0 and duel.intent_amount_for(duel.focus) > 0, "Next turn starts fresh")
	duel.focus.combos_taken = 3
	check(duel.combo_relief_for(duel.focus) == 0, "Combos do not weaken his other attacks")
	duel.free()
	# A real combo counts.
	duel = duel_with(phases[2])
	var landed := [0, 0]
	var fight := duel
	duel.combo_resolved.connect(func(_c: ComboDefinition) -> void:
		landed[0] += 1
		landed[1] = fight.focus.combos_taken)
	for i in 60:
		if landed[0] > 0:
			break
		duel.focus.combos_taken = 0
		if duel.state == Duel.State.PLAYER_PREPARATION:
			duel.hp = 200
			duel.focus.hp = duel.focus.definition.max_hp
			duel.spin()
		while duel.state in [Duel.State.SPINNING, Duel.State.SHOT_RESOLUTION]:
			if duel.state == Duel.State.SPINNING:
				duel.resolve_spin()
			else:
				duel.continue_volley()
		if duel.state == Duel.State.COMBO_RESOLUTION and landed[0] == 0:
			duel.resolve_enemy_turn()
		while duel.state == Duel.State.TURN_END:
			duel.complete_turn()
		while duel.state == Duel.State.TURN_START:
			duel.prepare_turn()
	check(landed[0] > 0 and landed[1] > 0, "Combos landed on Vane are counted (%d, %d)" % landed)
	duel.free()
	# Everyone else keeps drawing at random.
	check(not (load("res://data/enemies/drifter.tres") as EnemyDefinition).fixed_order if ResourceLoader.exists("res://data/enemies/drifter.tres") else true, "Other enemies are unchanged")
	print("Finale: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
