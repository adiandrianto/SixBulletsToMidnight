extends Node

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	for cost in [1, 2]:
		var loadout: Array[TrickDefinition] = DuelCatalog.STARTING_TRICKS.duplicate()
		var wild := DuelCatalog.WILD_CARD.duplicate() as TrickDefinition
		wild.cost = cost
		loadout.append(wild)
		PlaytestSim.trick_loadout = loadout
		for label in ["expert/combo/tricks", "expert/balanced/tricks", "random/none/tricks"]:
			var profile := PlaytestProfile.parse(label)
			for encounter in ["drifter", "saboteur"]:
				var enemies: Array = [PlaytestEncounters.enemy(encounter)]
				var totals := {"battles": 24, "wins": 0, "turns": 0, "breath_hold": 0, "jams": 0, "empties": 0, "eject": 0, "wild_card": 0, "invalid": 0}
				for i in 24:
					var seed := PlaytestSim.battle_seed(20261202, label, encounter, i)
					var battle := PlaytestSim.duel(profile, encounter, enemies, seed, false)
					totals.wins += int(battle.won)
					totals.turns += battle.turns
					totals.breath_hold += battle.combos.get(&"EA", 0)
					totals.jams += battle.jams
					totals.empties += battle.misfires - battle.jams
					totals.eject += battle.trick_counts.get("Eject", 0)
					totals.wild_card += battle.trick_counts.get("Wild Card", 0)
					totals.invalid += battle.invalid_actions
				print("PROBE ", JSON.stringify({"cost": cost, "profile": label, "encounter": encounter, "totals": totals}))
	PlaytestSim.trick_loadout.clear()
	get_tree().quit()
