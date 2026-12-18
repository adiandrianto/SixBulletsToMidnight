extends Node

const ENEMY := preload("uid://dyj3bjf1q5m24")  # res://data/enemies/chapter 1/drifter.tres
const RECOVERY := preload("uid://dmkn6jutc5r02")  # res://data/bullets/recovery.tres
const MEDIC := preload("uid://25h0pkf7th1d")  # res://data/bullets/recovery+.tres
const INCENDIARY := preload("uid://kyqb458xljy1")  # res://data/bullets/burn.tres
const VENOM := preload("uid://7sleu7nrb7tg")  # res://data/bullets/poison.tres

var checks := 0
var failures := 0

func _ready() -> void:
	var duel := Duel.new()
	add_child(duel)
	duel.pouch = DuelCatalog.starting_pouch()
	duel.trinkets.equipped.assign([&"fang", &"coin"])
	duel.start(ENEMY, 40, 1)
	var ticks: Array[String] = []
	duel.status_damage_resolved.connect(func(_hunter: bool, status: StringName, hp_damage: int) -> void:
		ticks.append("%s %d" % [status, hp_damage]))
	for hunter in [true, false]:
		var status := duel.player_status if hunter else duel.foe_status
		var hp_before := duel.hp if hunter else duel.enemy_hp
		status.poison = 5
		ticks.clear()
		for turn in 5:
			duel.tick_status(hunter)
		check(ticks == ["poison 5", "poison 4", "poison 3", "poison 2", "poison 1"] and status.poison == 0, "Poison tick sequence")
		status.burn = 5
		ticks.clear()
		for turn in 3:
			duel.tick_status(hunter)
		check(ticks == ["burn 5", "burn 2", "burn 1"] and status.burn == 0, "Burn tick sequence")
		if hunter:
			duel.block = 8
		else:
			duel.enemy_block = 8
		status.poison = 5
		duel.tick_status(hunter)
		check((duel.hp if hunter else duel.enemy_hp) == hp_before - 28
			and (duel.block if hunter else duel.enemy_block) == 8, "Poison preserves Block")
		status.poison = 0
		status.burn = 5
		duel.tick_status(hunter)
		check((duel.hp if hunter else duel.enemy_hp) == hp_before - 28
			and (duel.block if hunter else duel.enemy_block) == 3 and status.burn == 2, "Fully blocked Burn still decays")

	duel.start(ENEMY, 20, 1)
	duel.player_status.burn = 5
	duel.player_status.poison = 4
	var hp_before := duel.hp
	EffectResolver.apply(duel, RECOVERY, ShotRecord.new(), 1.0)
	check(duel.hp > hp_before and duel.player_status.burn == 5 and duel.player_status.poison == 4, "Ordinary hunter healing preserves statuses")
	hp_before = duel.hp
	duel.player_status.counter = 2
	EffectResolver.apply(duel, MEDIC, ShotRecord.new(), 1.0)
	check(duel.hp == hp_before + 4, "Medic restores 4 HP")
	check(duel.player_status.poison == 4 and duel.player_status.burn == 5, "Medic preserves Poison and Burn")
	check(duel.player_status.counter == 2, "Medic preserves Counter")
	duel.foe_status.burn = 5
	duel.foe_status.poison = 4
	duel.enemy_hp = 10
	duel.apply_enemy_support(EnemyDefinition.Action.HEAL, 3)
	check(duel.enemy_hp == 13 and duel.foe_status.burn == 5 and duel.foe_status.poison == 4, "Ordinary enemy healing preserves statuses")
	duel.foe_status.counter = 3
	duel.phase(Duel.State.SHOT_RESOLUTION)
	hp_before = duel.hp
	ticks.clear()
	duel.tick_status(false)
	check(ticks == ["burn 5", "poison 4"] and duel.hp == hp_before and duel.foe_status.counter == 3
		and duel.trinkets.available(&"coin", duel.turn), "Burn precedes Poison and status ticks skip Counter and Dead Man's Coin")
	duel.apply_poison(2)
	check(duel.foe_status.poison == 7, "Snake Fang applies to the first Poison application, independently of ticks")

	duel.start(ENEMY, 40, 1)
	duel.enemy_hp = 5
	duel.enemy_block = 8
	duel.foe_status.burn = 5
	duel.foe_status.poison = 4
	duel.phase(Duel.State.SHOT_RESOLUTION)
	duel.finish_shot_sequence(true)
	check(duel.enemy_block == 0 and duel.enemy_hp == 5, "Enemy Block expires before its status tick")
	ticks.clear()
	hp_before = duel.hp
	duel.resolve_enemy_turn(true)
	check(duel.state == Duel.State.VICTORY and duel.hp == hp_before and ticks == ["burn 5"]
		and duel.foe_status.poison == 4, "Lethal enemy Burn skips Poison and the enemy action")

	duel.start(ENEMY, 40, 1)
	duel.enemy_block = 5
	var shot := ShotRecord.new()
	EffectResolver.apply(duel, INCENDIARY, shot, 2.0)
	check(shot.direct_damage == 0 and duel.enemy_hp == ENEMY.max_hp and duel.enemy_block == 5
		and duel.foe_status.burn == mini(INCENDIARY.amount * 2, DuelStatuses.BURN_CAP),
		"Incendiary doubles its Burn stacks at 2x (up to the Burn cap) and leaves HP and Block unchanged until the tick")
	check(BulletPresentation.effect_values(INCENDIARY) == str(INCENDIARY.amount), "Incendiary displays a single stack amount")
	duel.trinkets.equipped.clear()
	duel.start(ENEMY, 40, 1)
	EffectResolver.apply(duel, VENOM, ShotRecord.new(), 1.0)
	check(duel.enemy_hp == ENEMY.max_hp and duel.foe_status.poison == VENOM.amount, "Venom applies Poison without direct damage")
	check(DuelStatuses.burn_potential(7) == 11 and DuelStatuses.poison_potential(4) == 10, "Simulation potentials match the tick rules")

	duel.start(ENEMY, 40, 1)
	duel.hp = 4
	duel.ammo.eject(0)
	duel.player_status.burn = 5
	duel.player_status.poison = 4
	ticks.clear()
	duel.begin_turn()
	check(duel.state == Duel.State.DEFEAT and ticks == ["burn 4"] and duel.player_status.poison == 4
		and duel.ammo.chambers[0].bullet == null, "Lethal hunter Burn skips Poison and preparation")
	print("Status damage: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr(label)
