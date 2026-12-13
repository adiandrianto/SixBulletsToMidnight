extends SceneTree

const C := BulletDefinition.Category
var failures := 0
var checks := 0
var d := Duel.new()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 16:
			printerr(why)

func fresh(seed_value := 1, opponent := 0) -> void:
	d.pouch = DuelCatalog.starting_pouch()
	var definition := DuelCatalog.ENEMIES[opponent].duplicate() as EnemyDefinition
	definition.actions.assign([definition.actions[0]])
	d.start(definition, 40, seed_value)

func fire_bullet(id: int, index := 1) -> ShotRecord:
	force_sequence(index, [id, 0, 0])
	d.spin()
	d.resolve_spin()
	return d.combos.recent.front()

func check_ownership(initial: Array[RoundInstance]) -> void:
	var now := d.ammo.draw_pile.duplicate()
	now.append_array(d.ammo.discard)
	for slot in d.ammo.chambers:
		if slot.bullet:
			now.append(slot.bullet)
	for bullet in d.ammo.hand:
		if bullet:
			now.append(bullet)
	var ok := now.size() == initial.size()
	for bullet in initial:
		ok = ok and now.count(bullet) == 1
	check(ok, "Every permanent instance belongs to one container")

func replay(seed_value: int, outcomes: Dictionary) -> Array[String]:
	fresh(seed_value)
	var transcript: Array[String] = []
	var all := d.ammo.draw_pile.duplicate()
	all.append_array(d.ammo.hand)
	for chamber in d.ammo.chambers:
		all.append(chamber.bullet)
	while d.state == Duel.State.PLAYER_PREPARATION and d.turn < 100:
		check_ownership(all)
		var state_before := d.rng.state
		for index in Ammunition.CHAMBER_COUNT:
			d.preview_sequence(index)
		check(state_before == d.rng.state, "Preview is RNG-neutral")
		d.spin()
		var chosen := d.selected
		outcomes[chosen] = true
		d.use_skill(preload("uid://cljnwtte56686"))  # res://data/tricks/eject.tres
		check(not d.spin() and d.state == Duel.State.SPINNING and d.selected == chosen, "Commit locks input")
		d.resolve_spin()
		var lethal := d.state in [Duel.State.VICTORY, Duel.State.DEFEAT]
		check((d.combos.recent.size() == 3 or (lethal and d.combos.recent.size() <= 3)) and d.combos.history.is_empty(), "Three shots (fewer only on a lethal volley) and a turn-local combo chain")
		for offset in d.combos.recent.size():
			check(d.combos.recent[offset].chamber_index == (chosen + offset) % Ammunition.CHAMBER_COUNT, "Clockwise order")
		check_ownership(all)
		transcript.append("%d/%d/%d/%d/%s" % [chosen, d.hp, d.enemy_hp, d.tp, d.logs.back()])
	return transcript

func effects() -> void:
	fresh()
	var terminal := {"win":0,"lose":0,"enemy":0}
	var observe := func(state: Duel.State) -> void:
		if state == Duel.State.VICTORY: terminal.win += 1
		if state == Duel.State.DEFEAT: terminal.lose += 1
		if state == Duel.State.ENEMY_TURN: terminal.enemy += 1
	d.state_changed.connect(observe)
	d.enemy_hp = 1
	fire_bullet(1)
	d.resolve_spin()
	check(terminal.win == 1 and terminal.enemy == 0 and d.hp == 40, "Lethal shot skips enemy and wins once")
	fresh()
	d.hp = 1
	fire_bullet(0)
	d.resolve_spin()
	check(terminal.lose == 1 and d.state == Duel.State.DEFEAT, "Defeat once")
	d.state_changed.disconnect(observe)
	fresh()
	d.player_status.loaded = 50
	var misfire := fire_bullet(0)
	var first_attack: int = d.enemy.amount_at(0) * d.enemy.hits_at(0)
	check(misfire.misfire and d.player_status.loaded == 50 and d.hp == 40 - first_attack, "Misfire leaves Loaded intact and takes one enemy attack")
	var shot := fire_bullet(-1, 0)
	check(shot.values.get("damage") == 24 and d.combos.recent.size() == 3 and d.player_status.loaded == 0, "Golden Loaded Ricochet records one shot")
	fresh()
	d.hp = 39
	d.tp = 4
	fire_bullet(8,0)
	check(d.hp == 40 - d.enemy.amount_at(0) * d.enemy.hits_at(0), "Healing capped before attack")
	fire_bullet(6,0)
	check(d.tp == 5, "TP capped")
	fresh()
	var counter_round := test_round(20)
	var attack: int = d.enemy.amount_at(0) * d.enemy.hits_at(0)
	fire_bullet(20)
	check(d.hp == 40 - maxi(0, attack - counter_round.amount) and d.enemy_hp == d.enemy.max_hp - counter_round.secondary and d.block == 0 and d.player_status.counter == 0, "Counter and block expire")
	fresh()
	d.block = 4
	d.player_status.burn = 3
	d.player_status.poison = 2
	d.tick_status(true)
	check(d.hp == 38 and d.block == 1 and d.player_status.poison == 1 and d.player_status.burn == 1, "Burn respects block and Poison bypasses")
	fresh(1,1)
	check(d.enemy_block == 10, "Sheriff opens with block before player input")
	d.enemy.actions.assign([EnemyActionSlot.new([preload("res://data/enemy_actions/attack_8.tres")])])
	fire_bullet(0)
	check(d.enemy_block == 0, "Unused guard expires after its own attack window")
	fire_bullet(1)
	check(d.enemy_hp == d.enemy.max_hp - 3 and d.enemy_block == 0 and d.hp == 32, "Next attack turn has no guard")
	fresh(1,3)
	d.enemy_hp = 20
	d.enemy.low_health_attack_bonus = 8
	d.enemy.actions.assign([EnemyActionSlot.new([preload("res://data/enemy_actions/attack_8.tres")])])
	d.turn = 3
	d.begin_turn()
	check(d.intent_amount == 16, "Enraged intent")
	fire_bullet(0)
	check(d.hp == 24, "Enraged intent executed")
	fresh()
	d.player_status.insurance = true
	fire_bullet(0)
	check(not d.player_status.insurance and d.combos.history.is_empty(), "Misfire consumes insurance")
	fresh()
	var first := fire_bullet(1)
	var second := fire_bullet(1)
	check(first.shot_id < second.shot_id and second.combo == null and d.combos.history.is_empty(), "Volley clears history each turn")
	fresh()
	check(d.can_use(preload("uid://p841mij68rn2")), "A full cylinder can reroll a loaded chamber")  # res://data/tricks/chamber_reroll.tres
	d.ammo.eject(0)
	d.ammo.eject(1)
	d.use_skill(preload("uid://dca6hn2e6ba88"))  # res://data/tricks/switcheroo.tres
	d.target(false, 0)
	d.target(false, 1)
	check(d.tp == 3 and d.state == Duel.State.SELECT_SKILL_TARGET, "Two empty targets invalid")
	d.cancel_target()
	d.tp = 0
	d.use_skill(preload("uid://cljnwtte56686"))  # res://data/tricks/eject.tres
	check(d.state == Duel.State.PLAYER_PREPARATION, "Insufficient TP blocked")
	fresh()
	d.ammo.eject(1)
	var hand_round := d.ammo.hand[0]
	var other := d.ammo.hand[1]
	d.use_skill(preload("uid://c8f0xa0an3xxw"))  # res://data/tricks/quick_load.tres
	d.target(true,0)
	d.target(false,1)
	check(d.ammo.chambers[1].bullet == hand_round and not d.ammo.hand[0], "Quick Load into empty")
	fire_bullet(0,2)
	check(d.ammo.hand[0] != null and d.ammo.hand[1] == other, "Reserve refill keeps occupied slots")

# Legacy effects still supported by the resolver but absent from the current pouch.
func test_round(id: int) -> BulletDefinition:
	if id >= 0:
		return DuelCatalog.bullet_by_id(str(id))
	var bullet := BulletDefinition.new()
	bullet.id = id
	bullet.category = C.SPECIAL
	match id:
		-1:
			bullet.effect = BulletDefinition.Effect.DOUBLE_HIT
			bullet.amount = 4
			bullet.secondary = 2
		-2: bullet.effect = BulletDefinition.Effect.INSURE
		-3: bullet.effect = BulletDefinition.Effect.TRANSMUTE
	return bullet

func force_sequence(start: int, ids: Array[int]) -> void:
	var debug := DuelDebugPanel.new()
	for offset in ids.size():
		var index := (start + offset) % Ammunition.CHAMBER_COUNT
		var id := ids[offset]
		debug.set_slot(d.ammo, index, test_round(id))
	d.debug_next_chamber = start

func roulette() -> void:
	fresh()
	d.ammo.chambers[0].modifier = Chamber.Modifier.NORMAL
	check(d.trick_cost(preload("uid://p841mij68rn2")) == 1, "Chamber Reroll costs 1 TP")  # res://data/tricks/chamber_reroll.tres
	force_sequence(5, [1, 1, 1])
	var available_before := d.ammo.draw_pile.size() + d.ammo.discard.size()
	var returned := 0
	for index in [5, 0, 1]:
		if not d.ammo.chambers[index].bullet.temporary:
			returned += 1
	var observed := {"enemy_turns": 0, "combos": 0, "shots": 0}
	var observe := func(state: Duel.State) -> void:
		if state == Duel.State.ENEMY_TURN:
			observed.enemy_turns += 1
			observed.shots = d.combos.recent.size()
	var observe_combo := func(_title: String) -> void:
		observed.combos += 1
	d.state_changed.connect(observe)
	d.combo_triggered.connect(observe_combo)
	d.spin()
	d.resolve_spin()
	var final: ShotRecord = d.combos.recent.back()
	var double_tap: ComboDefinition = preload("uid://dqqokh0ilws3j")  # res://data/combos/AA.tres
	var critical: ComboDefinition = preload("uid://q54503neh1bf")  # res://data/combos/AAA.tres
	var critical_bonus := roundi(final.direct_damage * (critical.amount if critical.amount > 0 else 100) / 100.0)
	check(final.combo == critical and final.direct_damage == 3 and d.enemy_hp == d.enemy.max_hp - 3 * 3 - double_tap.amount - critical_bonus, "Critical Shot uses the rebalanced final shot")
	check(d.combos.recent[0].chamber_index == 5 and d.combos.recent[1].chamber_index == 0 and final.chamber_index == 1, "Sequence wraps from chamber six to one")
	check(observed.enemy_turns == 1 and observed.shots == 3 and observed.combos == 2, "Pair and triple activate before one enemy action")
	check(d.combos.recent[1].combo == double_tap and d.combos.history.is_empty(), "Double Tap extends into Critical Shot and history clears at turn end")
	var available_after := d.ammo.draw_pile.size() + d.ammo.discard.size()
	check(d.tp == 4 and d.ammo.loaded_count() == 6 and available_after == available_before + returned - 3, "Three rounds spent, three refilled and 1 TP restored")
	fresh()
	force_sequence(1, [4, 4, 1])
	d.spin()
	d.resolve_spin()
	check(d.combos.recent[1].combo == preload("uid://cslgilitgkaax") and d.combos.recent[2].combo == null, "Prefix pair survives an unmatched third category")  # res://data/combos/GG.tres
	fresh()
	force_sequence(1, [4, 0, 1])
	d.spin()
	d.resolve_spin()
	check(d.combos.recent[1].misfire and d.combos.recent[2].bullet_id == 1 and d.combos.recent[2].combo == preload("uid://by5ygruqvboir") and d.enemy_hp == d.enemy.max_hp - 2 * DuelCatalog.BULLETS[0].amount, "Empty then Attack triggers Breath Hold")  # res://data/combos/EA.tres
	fresh()
	force_sequence(1, [-2, 0, 11])
	d.spin()
	d.resolve_spin()
	check(not d.combos.recent[1].protected and not d.player_status.insurance and d.best_match.combo == null, "Obsolete Insurance does not create a Special pair")
	fresh()
	d.hp = 31
	d.enemy_hp = 1
	force_sequence(1, [1, 4, 3])
	var enemy_turns: int = observed.enemy_turns
	d.spin()
	d.resolve_spin()
	check(d.state == Duel.State.VICTORY and d.combos.recent.size() == 1 and d.hp == 31 and observed.enemy_turns == enemy_turns and d.ammo.loaded_count() == 5, "Lethal first shot ends the volley and skips later shots, the enemy and reload")
	d.state_changed.disconnect(observe)
	d.combo_triggered.disconnect(observe_combo)
	fresh()
	force_sequence(5, [4, 4, 0])
	d.spin()
	d.resolve_spin()
	check(d.combos.recent.size() == 3 and d.combos.recent[1].chamber_index == 0 and d.combos.recent[1].combo.id == &"C15", "Three-shot volley wraps and can award a pair")

func defensive_intents() -> void:
	var enemy := DuelCatalog.ENEMIES[1].duplicate() as EnemyDefinition
	enemy.actions.assign([EnemyActionSlot.new([preload("res://data/enemy_actions/block_5.tres")])])
	d.start(enemy, 40, 1, true)
	d.prepare_turn()
	force_sequence(1, [1, 1, 0])
	d.spin()
	d.begin_shot_sequence()
	d.fire_next_shot()
	check(d.enemy_block == 2 and d.enemy_hp == enemy.max_hp, "First shot consumes three block")
	d.fire_next_shot()
	check(d.enemy_block == 0 and d.enemy_hp == enemy.max_hp - 4, "Second shot consumes remaining block then applies Double Tap")
	d.fire_next_shot()
	d.finish_shot_sequence(true)
	d.resolve_enemy_turn(true)
	d.resolve_enemy_turn(true)
	check(d.turn == 1 and d.state == Duel.State.TURN_END and d.enemy_block == 0 and d.hp == 40, "Block consumes one action")
	enemy.actions.assign([EnemyActionSlot.new([preload("res://data/enemy_actions/counter_4.tres")])])
	d.complete_turn()
	check(d.foe_status.counter == 4, "Counter armed before input")
	d.block = 2
	force_sequence(1, [0, -1, 1])
	d.spin()
	d.begin_shot_sequence()
	d.fire_next_shot()
	check(d.foe_status.counter == 4 and d.hp == 40, "Misfire leaves Counter armed")
	d.fire_next_shot()
	check(d.hp == 38 and d.block == 0 and d.foe_status.counter == 0, "Multi-hit shot triggers one blockable counter")
	d.fire_next_shot()
	d.finish_shot_sequence(true)
	d.resolve_enemy_turn(true)
	enemy.actions.assign([EnemyActionSlot.new([preload("res://data/enemy_actions/attack_8.tres")])])
	d.complete_turn()
	check(d.turn == 3 and d.hp == 38 and d.foe_status.counter == 0, "Later shots and enemy phase do not repeat Counter")
	force_sequence(1, [0, 0, 0])
	d.spin()
	d.begin_shot_sequence()
	for i in 3:
		d.fire_next_shot()
	d.finish_shot_sequence(true)
	d.resolve_enemy_turn(true)
	enemy.actions.assign([EnemyActionSlot.new([preload("res://data/enemy_actions/block_5.tres")])])
	d.complete_turn()
	check(d.hp == 30 and d.turn == 4 and d.enemy_block == 5, "Attack follows volley and next guard arms")
	d.enemy_block = 2
	d.begin_turn()
	check(d.enemy_block == 2, "Reentering preparation does not replenish guard")
	force_sequence(1, [0, 0, 0])
	d.spin()
	d.resolve_spin()
	force_sequence(1, [0, 0, 0])
	d.spin()
	d.resolve_spin()
	check(d.foe_status.counter == 0 and d.hp == 30, "Unused Counter expires")

func transmutation_odds() -> void:
	fresh()
	force_sequence(0, [-3, 1, 1])
	force_sequence(3, [4, 0, 0])
	var rng_before := d.rng.state
	var forecast := d.preview_sequence(0)
	var double_tap: ComboDefinition = preload("uid://dqqokh0ilws3j")  # res://data/combos/AA.tres
	# Every branch ends in Double Tap: the Wild either joins the volley and
	# stands in for an Attack, or lands elsewhere and the two Attacks match.
	check(forecast.combo_chances.size() == 1 and is_equal_approx(forecast.combo_chances.get(double_tap, 0.0), 1.0), "Alchemist transmutation branches all end in Double Tap")
	check(d.rng.state == rng_before and d.ammo.chambers[1].bullet.definition.id == 1 and d.ammo.chambers[2].bullet.definition.id == 1, "Branching odds preserve the live cylinder and RNG")
	check(is_zero_approx(forecast.misfire_chance), "Transmutation never creates an empty chamber")

func automatic_reload() -> void:
	d.pouch.assign([DuelCatalog.BULLETS[0], DuelCatalog.BULLETS[2], DuelCatalog.BULLETS[4]])
	d.start(DuelCatalog.ENEMIES[0], 40, 31)
	var fired := d.ammo.chambers[0].bullet
	var unfired := d.ammo.chambers[1].bullet
	var reserve := d.ammo.chambers[2].bullet
	d.ammo.chambers[5].bullet = unfired
	d.ammo.chambers[1].bullet = null
	d.ammo.hand[1] = reserve
	d.ammo.chambers[2].bullet = null
	var observed := {"enemy": false, "refills": 0}
	var observe_enemy := func(state: Duel.State) -> void:
		if state == Duel.State.ENEMY_TURN and d.turn == 1:
			observed.enemy = d.ammo.chambers[0].bullet == null and d.ammo.discard.has(fired)
	var observe_refill := func(indices: Array[int]) -> void:
		observed.refills += 1
		check(indices == [0] and d.state == Duel.State.TURN_START, "Reload feedback occurs only at turn start")
	d.state_changed.connect(observe_enemy)
	d.automatic_reload.connect(observe_refill)
	d.debug_next_chamber = 0
	d.spin()
	d.resolve_spin()
	check(observed.enemy and observed.refills == 1, "The fired bullet is discarded through enemy action, then recycled")
	check(d.ammo.chambers[0].bullet == fired and d.ammo.chambers[0].modifier == Chamber.Modifier.GOLDEN, "The empty golden chamber gets the recycled round and keeps its modifier")
	check(d.ammo.chambers[5].bullet == unfired and d.ammo.hand[1] == reserve, "Unfired rounds and occupied reserve slots stay in place")
	check(d.ammo.hand[0] == null and d.ammo.chambers[1].bullet == null and d.ammo.draw_pile.is_empty() and d.ammo.discard.is_empty(), "Cylinder has first priority and an exhausted pouch leaves slots empty")
	check(d.combos.recent[1].misfire and d.combos.recent[2].misfire, "Automatic refill never interrupts the three shots")
	var original: Array[RoundInstance] = [fired, unfired, reserve]
	check_ownership(original)
	d.ammo.hand[1] = null
	d.ammo.discard.append(reserve)
	d.hp = 1
	d.debug_next_chamber = 1
	d.spin()
	d.resolve_spin()
	check(d.state == Duel.State.DEFEAT and observed.refills == 1 and d.ammo.discard.has(reserve), "Defeat skips automatic reload even with available ammunition")
	d.state_changed.disconnect(observe_enemy)
	d.automatic_reload.disconnect(observe_refill)
	fresh()
	d.ammo.eject(0)
	d.hp = 1
	d.player_status.poison = 1
	d.begin_turn()
	check(d.state == Duel.State.DEFEAT and d.ammo.chambers[0].bullet == null, "Lethal turn-start status skips reload")

func _initialize() -> void:
	var outcomes := {}
	for i in 48:
		var transcript := replay(i, outcomes)
		check(transcript == replay(i, outcomes), "Seeded replay mismatch")
	for i in 6:
		check(outcomes.has(i), "Roulette chamber %d reachable" % i)
	effects()
	roulette()
	defensive_intents()
	transmutation_odds()
	automatic_reload()
	d.free()
	print("Combat rules: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
