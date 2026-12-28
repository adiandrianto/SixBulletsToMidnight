extends Node
## Poison and Burn stop stacking at their caps, for the hunter and enemies
## alike; Gunsmith prices follow rarity for rounds and trinkets.

var checks := 0
var failures := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _ready() -> void:
	var status := DuelStatuses.new()
	check(status.add_poison(4) == 4 and status.poison == 4, "Poison adds below the cap")
	check(status.add_poison(4) == DuelStatuses.POISON_CAP - 4 and status.poison == DuelStatuses.POISON_CAP, "Poison stops at %d" % DuelStatuses.POISON_CAP)
	check(status.add_poison(3) == 0 and status.poison == DuelStatuses.POISON_CAP, "More Poison at the cap adds nothing")
	status.poison = 2
	check(status.add_poison(9) == DuelStatuses.POISON_CAP - 2 and status.poison == DuelStatuses.POISON_CAP, "Poison tops back up to the cap as it ticks down")
	check(status.add_burn(6) == 6 and status.add_burn(6) == 4 and status.burn == DuelStatuses.BURN_CAP, "Burn stops at %d" % DuelStatuses.BURN_CAP)
	check(status.add_poison(-3) == 0 and status.poison == DuelStatuses.POISON_CAP, "Negative amounts never remove stacks")
	check("Poison %d (max)" % DuelStatuses.POISON_CAP in status.labels() and "Burn 10 (max)" in status.labels(), "Labels mark a capped status")
	check(DuelStatuses.poison_potential(DuelStatuses.POISON_CAP) == 28 and DuelStatuses.burn_potential(DuelStatuses.BURN_CAP) == 18,
		"Capped totals: Poison 28, Burn 18")

	var duel := Duel.new()
	add_child(duel)
	var foes: Array[EnemyDefinition] = [load("res://data/enemies/chapter 2/snakebite.tres")]
	duel.start_group(foes, 40, 1)
	duel.apply_enemy_support(EnemyDefinition.Action.POISON, 5)
	duel.apply_enemy_support(EnemyDefinition.Action.POISON, 5)
	check(duel.player_status.poison == DuelStatuses.POISON_CAP, "Enemy Poison on the hunter is capped")
	duel.apply_poison(4)
	duel.apply_poison(4)
	duel.apply_burn(7)
	duel.apply_burn(7)
	check(duel.enemies[0].status.poison == DuelStatuses.POISON_CAP and duel.enemies[0].status.burn == DuelStatuses.BURN_CAP, "Round Poison and Burn on an enemy are capped")
	duel.queue_free()

	var economy := EconomyData.new()
	var prices := economy.ammunition_prices
	check(prices[BulletDefinition.Rarity.COMMON] == 70 and prices[BulletDefinition.Rarity.UNCOMMON] == 150 and prices[BulletDefinition.Rarity.RARE] == 250, "Round prices $70 / $150 / $250")
	var trinket := TrinketData.new()
	var expected := {BulletDefinition.Rarity.COMMON: 250, BulletDefinition.Rarity.UNCOMMON: 350, BulletDefinition.Rarity.RARE: 450}
	for rarity in expected:
		trinket.rarity = rarity
		check(economy.price_of_trinket(trinket) == expected[rarity], "Trinket price by rarity: $%d" % expected[rarity])
	check(economy.price_of_trinket(null) == 0, "No trinket costs nothing")
	# Later chapters hit harder through damage_bonus_percent, the final boss included. Chapter 4 eases new players in.
	var marshal := load("res://data/bosses/marshal_of_ash/marshal_of_ash.tres") as EnemyDefinition
	check(marshal.damage_bonus_percent == 0, "Chapter 4 has no damage bonus")
	var crowe := load("res://data/bosses/pale_deputy/pale_deputy.tres") as EnemyDefinition
	check(crowe.damage_bonus_percent == 12 and crowe.scaled_amount(EnemyAction.Type.ATTACK, 9) == 10 and crowe.scaled_amount(EnemyAction.Type.BLOCK, 10) == 10,
		"Damage bonus raises Attack (9 -> 10) and leaves Block alone")
	check(crowe.scaled_amount(EnemyAction.Type.COUNTER, 6) == 7, "Damage bonus raises Counter (6 -> 7)")
	var vane := load("res://data/bosses/final_undertaker/final_undertaker.tres") as EnemyDefinition
	check(vane.damage_bonus_percent == 35, "Tobias Vane hits harder than anyone else")
	var early := load("res://data/enemies/chapter 3/silver_tongue.tres") as EnemyDefinition
	check(early.damage_bonus_percent == 0, "Chapter 3 enemies are unchanged")
	print("Status caps: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
