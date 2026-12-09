extends SceneTree

## Midnight clock: hour math, the six boss clocks, the new boss modifier
## effects (Burn, Jam, Counter), boss phases, and the bounty board display.

const BOSSES := ["grave_rider", "sister_mercy", "laughing_jackal", "marshal_of_ash", "pale_deputy", "final_undertaker"]
const CHAPTER := preload("uid://cxx0jvg3xf7ix")  # res://campaign/chapters/chapter_01.tres
const BOARD := preload("uid://cykjsi76vneyp")  # res://run/bounty_board.tscn
const ECONOMY := preload("uid://cwqhm18bsmpaj")  # res://run/economy/default_economy.tres

var failures := 0
var checks := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	check_hours()
	check_bosses()
	check_effects()
	check_phases()
	check_board()
	print("Midnight clock: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func run_at(stage: int) -> RunData:
	var data := RunData.new()
	data.chapter = CHAPTER
	data.economy = ECONOMY
	data.total_hunt_stages = 6
	data.hunt_stage = stage
	return data


func check_hours() -> void:
	var clock := CHAPTER.midnight_clock
	check(CHAPTER.has_midnight_clock() and clock.hours.size() == 6, "Chapter I has a six-hour clock")
	check(CHAPTER.gang_leader.enemy.title == "The Grave Rider", "The Grave Rider leads Chapter I")
	for stage in range(1, 8):
		var data := run_at(stage)
		var passed := mini(stage - 1, 6)
		check(data.hours_passed == passed and data.hours_left == 6 - passed, "Hunt %d: %d hours passed" % [stage, passed])
		check(data.midnight_modifiers() == clock.hours.slice(0, passed), "Hunt %d: the first %d hours are active" % [stage, passed])
		check(data.early_showdown_bonus() == clock.early_bonus_per_hour() * (6 - passed), "Hunt %d: early bonus for %d hours left" % [stage, 6 - passed])
		var expected_next: BossModifierData = clock.hours[passed] if passed < 6 else null
		check(CHAPTER.next_midnight_modifier(passed) == expected_next, "Hunt %d: next hour" % stage)
	var plain := ChapterData.new()
	var data := run_at(3)
	data.chapter = plain
	check(not data.midnight_clock and data.midnight_modifiers().is_empty() and data.early_showdown_bonus() == Vector2i.ZERO, "A chapter without a clock has no modifiers or bonus")


func check_bosses() -> void:
	for id in BOSSES:
		var folder := "res://data/bosses/%s/" % id
		var boss := load(folder + id + ".tres") as EnemyDefinition
		var contract := load(folder + id + "_contract.tres") as BountyData
		var clock := load(folder + id + "_clock.tres") as MidnightClockData
		check(boss != null and boss.validate().is_empty(), "%s validates" % id)
		check(contract != null and contract.enemy == boss and contract.contract_type == BountyData.ContractType.BOSS, "%s contract fields the boss" % id)
		check(clock != null and clock.hours.size() == 6 and not clock.hours.has(null), "%s has six hours" % id)
		check(clock.early_money_per_hour > 0 and clock.early_xp_per_hour > 0, "%s pays an early bonus" % id)
		for hour in clock.hours:
			check(hour.icon != null and not hour.title.is_empty() and not hour.description.is_empty(), "%s: %s is complete" % [id, hour.id])
	var undertaker := load("uid://cpp3ntj04xlgn") as EnemyDefinition  # res://data/bosses/final_undertaker/final_undertaker.tres
	var phases := 1
	var phase := undertaker.next_phase
	while phase:
		phases += 1
		phase = phase.next_phase
	check(phases == 3, "The Undertaker fights in three phases")


func foe(actions: Array[int], amount := 5) -> EnemyDefinition:
	var enemy := EnemyDefinition.new()
	enemy.title = "Test Boss"
	enemy.max_hp = 60
	enemy.actions.assign(actions)
	var amounts: Array[int] = []
	var hits: Array[int] = []
	for i in actions.size():
		amounts.append(amount)
		hits.append(1)
	enemy.amounts.assign(amounts)
	enemy.hits.assign(hits)
	return enemy


func hour(effect: BossModifierData.Effect, amount: int, interval := 1) -> BossModifierData:
	var modifier := BossModifierData.new()
	modifier.title = BossModifierData.Effect.keys()[effect]
	modifier.effect = effect
	modifier.amount = amount
	modifier.interval = interval
	return modifier


func duel_with(enemy: EnemyDefinition, modifiers: Array[BossModifierData]) -> Duel:
	var d := Duel.new()
	d.pouch = DuelCatalog.starting_pouch()
	d.boss_modifiers.assign(modifiers)
	d.start(enemy, 40, 7)
	return d


func check_effects() -> void:
	var attacker := foe([EnemyDefinition.Action.ATTACK])
	var d := duel_with(attacker, [hour(BossModifierData.Effect.START_BLOCK, 3), hour(BossModifierData.Effect.START_BLOCK, 4)])
	check(d.enemies[0].block == 7, "Starting Block hours add up")
	d.free()

	d = duel_with(foe([EnemyDefinition.Action.BLOCK]), [hour(BossModifierData.Effect.JAM, 1)])
	var jammed := 0
	for chamber in d.ammo.chambers:
		jammed += int(chamber.jammed)
	check(d.state == Duel.State.PLAYER_PREPARATION and jammed == 1, "A Jam hour jams one chamber before the volley")
	d.free()

	d = duel_with(foe([EnemyDefinition.Action.BLOCK]), [hour(BossModifierData.Effect.COUNTER, 6)])
	check(d.enemies[0].status.counter == 6, "A Counter hour arms the boss before the volley")
	d.free()

	d = duel_with(foe([EnemyDefinition.Action.BLOCK]), [hour(BossModifierData.Effect.BURN, 3)])
	d.spin()
	d.resolve_spin()
	check(d.turn == 2 and d.hp == 37 and d.player_status.burn == DuelStatuses.burn_after_tick(3), "A Burn hour burns the hunter after the enemy turn (hp %d)" % d.hp)
	d.free()

	d = duel_with(foe([EnemyDefinition.Action.BLOCK]), [hour(BossModifierData.Effect.BURN, 3, 2)])
	d.spin()
	d.resolve_spin()
	check(d.hp == 40 and d.player_status.burn == 0, "A periodic hour waits for its turn")
	d.free()


func check_phases() -> void:
	var last := foe([EnemyDefinition.Action.ATTACK])
	last.title = "Last Phase"
	last.max_hp = 20
	last.phase_line = "The boss rises."
	var first := foe([EnemyDefinition.Action.BLOCK])
	first.next_phase = last
	var d := duel_with(first, [])
	var risen: Array[int] = []
	d.enemy_phase_changed.connect(func(index: int) -> void: risen.append(index))
	d.hurt_enemy(d.enemies[0], 999)
	check(d.enemies[0].definition == last and d.enemies[0].hp == 20 and not d.all_defeated(), "A fallen boss rises as its next phase")
	check(risen == [0] and d.logs.back() == "The boss rises.", "The phase change is announced")
	d.hurt_enemy(d.enemies[0], 999)
	check(d.all_defeated(), "The last phase stays down")
	d.free()
	var loop := foe([EnemyDefinition.Action.ATTACK])
	loop.next_phase = loop
	check(not loop.validate().is_empty(), "A phase chain that loops is reported")


func check_board() -> void:
	var board := BOARD.instantiate() as BountyBoard
	root.add_child(board)
	var data := run_at(4)
	var offers: Array[BountyData] = [CHAPTER.contract_pool[0], CHAPTER.contract_pool[1]]
	board.display(data, offers, CHAPTER.gang_leader)
	var clock := board.midnight_clock
	check(clock.visible and clock.hours_left_label.text == "3", "Board clock shows 3 hours left")
	check((clock.hour_slots[2].get_node("Frame") as TextureRect).texture == clock.passed_frame, "Hour 3 is drawn as passed")
	check((clock.hour_slots[3].get_node("Frame") as TextureRect).texture == clock.next_frame, "Hour 4 is drawn as next")
	check((clock.hour_slots[4].get_node("Frame") as TextureRect).texture == clock.ahead_frame, "Hour 5 is drawn as ahead")
	check((clock.hour_slots[0].get_node("Icon") as TextureRect).texture == CHAPTER.midnight_clock.hours[0].icon, "Each hour shows its modifier icon")
	check(board.get_node("%Leader").text.contains("midnight in 3"), "Heading counts down to midnight")
	var next := CHAPTER.midnight_clock.hours[3]
	check(board.clock_next.visible and board.clock_next.text.contains(next.title), "Board names the next hour")
	var card := board.get_node("%Cards").get_child(0) as BountyCard
	check(card.tooltip_text.contains(next.title), "Each contract shows the hour it costs")
	check(board.leader_button.tooltip_text.contains("Win before midnight"), "Showdown tooltip shows the early bonus")
	data.chapter = ChapterData.new()
	data.chapter.gang_leader = CHAPTER.gang_leader
	data.chapter.lieutenant_hunt_stages = CHAPTER.lieutenant_hunt_stages
	board.display(data, offers, CHAPTER.gang_leader)
	check(not clock.visible and not board.clock_next.visible, "No clock on a chapter without one")
	board.free()
