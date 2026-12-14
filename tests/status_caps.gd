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
	check(status.add_poison(4) == 2 and status.poison == DuelStatuses.POISON_CAP, "Poison stops at %d" % DuelStatuses.POISON_CAP)
	check(status.add_poison(3) == 0 and status.poison == DuelStatuses.POISON_CAP, "More Poison at the cap adds nothing")
	status.poison = 2
	check(status.add_poison(9) == 4 and status.poison == DuelStatuses.POISON_CAP, "Poison tops back up to the cap as it ticks down")
	check(status.add_burn(6) == 6 and status.add_burn(6) == 4 and status.burn == DuelStatuses.BURN_CAP, "Burn stops at %d" % DuelStatuses.BURN_CAP)
	check(status.add_poison(-3) == 0 and status.poison == DuelStatuses.POISON_CAP, "Negative amounts never remove stacks")
	check("Poison 6 (max)" in status.labels() and "Burn 10 (max)" in status.labels(), "Labels mark a capped status")
	check(DuelStatuses.poison_potential(DuelStatuses.POISON_CAP) == 21 and DuelStatuses.burn_potential(DuelStatuses.BURN_CAP) == 18,
		"Capped totals: Poison 21, Burn 18")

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
	check(prices[BulletDefinition.Rarity.COMMON] == 7 and prices[BulletDefinition.Rarity.UNCOMMON] == 15 and prices[BulletDefinition.Rarity.RARE] == 25, "Round prices $7 / $15 / $25")
	var trinket := TrinketData.new()
	var expected := {BulletDefinition.Rarity.COMMON: 25, BulletDefinition.Rarity.UNCOMMON: 35, BulletDefinition.Rarity.RARE: 45}
	for rarity in expected:
		trinket.rarity = rarity
		check(economy.price_of_trinket(trinket) == expected[rarity], "Trinket price by rarity: $%d" % expected[rarity])
	check(economy.price_of_trinket(null) == 0, "No trinket costs nothing")
	print("Status caps: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
