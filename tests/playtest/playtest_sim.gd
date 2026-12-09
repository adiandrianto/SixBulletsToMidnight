class_name PlaytestSim
extends RefCounted
## One simulated duel with the default starting build. Shared by the CLI
## runner and the Combo Lab so both produce the same numbers for a seed.

## Stable per-battle seed: same inputs, same battle.
## Optional Trick loadout for experiments (empty = the starting Tricks).
static var trick_loadout: Array[TrickDefinition] = []

static func battle_seed(master: int, label: String, encounter: String, index: int) -> int:
	return hash("%d|%s|%s|%d" % [master, label, encounter, index]) & 0x7fffffff

## Plays one encounter. A non-empty combos list replaces the active combos for
## this duel only (and for the bot's combo forecasting); nothing is saved.
static func duel(profile: PlaytestProfile, encounter: String, enemies: Array, seed_value: int,
		log_turns := true, start_hp := 40, combos: Array[ComboDefinition] = []) -> PlaytestBattle:
	var duel := Duel.new()
	duel.max_hp = 40
	duel.revolver = DuelCatalog.DEFAULT_REVOLVER
	if trick_loadout.is_empty():
		duel.tricks = DuelCatalog.STARTING_TRICKS.duplicate()
	else:
		duel.max_trick = maxi(duel.max_trick, trick_loadout.size())
		duel.tricks = trick_loadout.duplicate()
	duel.pouch = DuelCatalog.starting_pouch()
	var group: Array[EnemyDefinition] = []
	group.assign(enemies)
	duel.start_group(group, clampi(start_hp, 1, duel.max_hp), seed_value, true)
	if not combos.is_empty():
		duel.combos.definitions = combos
	var battle := PlaytestBattle.new()
	battle.profile = profile
	battle.encounter = encounter
	battle.seed_value = seed_value
	battle.attach(duel)
	var bot := PlaytestBot.new(profile, seed_value ^ 0x2545F491)
	if not combos.is_empty():
		bot.forecaster.combos.definitions = combos
	PlaytestDriver.play(duel, bot, battle, log_turns)
	bot.dispose()
	duel.free()
	return battle
