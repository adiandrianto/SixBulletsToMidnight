extends SceneTree

const C := BulletDefinition.Category
var failures := 0
var checks := 0
var duel := Duel.new()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func record(id: int, category: BulletDefinition.Category) -> ShotRecord:
	var shot := ShotRecord.new()
	shot.shot_id = id
	shot.category = category
	shot.misfire = category == C.MISFIRE
	return shot

func fresh(ids: Array[int], golden := false, target: EnemyDefinition = null) -> void:
	duel.pouch = DuelCatalog.starting_pouch()
	duel.start(target if target else DuelCatalog.ENEMIES[0], 40, 1)
	duel.enemy_hp = 100
	duel.trinkets.equipped.clear()
	var debug := DuelDebugPanel.new()
	for i in ids.size():
		duel.ammo.chambers[i].modifier = Chamber.Modifier.GOLDEN if golden else Chamber.Modifier.NORMAL
		debug.set_slot(duel.ammo, i, DuelCatalog.bullet_by_id(str(ids[i])) if ids[i] else null)
	duel.debug_next_chamber = 0
	duel.spin()
	duel.begin_shot_sequence()

func combo(mode: ComboDefinition.MatchMode, pattern: Array[int]) -> ComboDefinition:
	var definition := ComboDefinition.new()
	definition.id = StringName("T%d" % mode)
	definition.title = "Test %d" % mode
	definition.match_mode = mode
	definition.pattern.assign(pattern)
	return definition

const JAM := -1

## Fires categories in order (JAM = a jammed chamber); returns the shot that
## completed the combo, e.g. "shot 3", or "".
func matches(definition: ComboDefinition, categories: Array[int]) -> String:
	var resolver := ComboResolver.new()
	resolver.definitions = [definition]
	var fired := ""
	for i in categories.size():
		var shot := record(i + 1, C.MISFIRE if categories[i] == JAM else categories[i] as BulletDefinition.Category)
		shot.jammed = categories[i] == JAM
		var result := resolver.record_candidate(shot)
		if result.combo and resolver.claim(result):
			fired = "shot %d" % (i + 1)
	return fired

## Empty chambers occupy E slots, jams break combos, and Wild never fills E.
func misfire_and_wild_rules() -> void:
	var M := ComboDefinition.MatchMode
	var pair := combo(M.ORDERED, [C.ATTACK, C.ATTACK])
	check(matches(pair, [C.ATTACK, C.MISFIRE, C.ATTACK]) == "", "An Empty interrupts A → A")
	check(matches(pair, [C.ATTACK, JAM, C.ATTACK]) == "", "Jam between two Attacks breaks A → A")
	check(matches(pair, [JAM, C.ATTACK, C.ATTACK]) == "shot 3", "A jam before the sequence does not block it")
	check(matches(pair, [C.ATTACK, C.ATTACK, JAM]) == "shot 2", "A jam after a completed combo keeps it")
	var triple := combo(M.ORDERED, [C.GUARD, C.ATTACK, C.ATTACK])
	check(matches(triple, [C.GUARD, JAM, C.ATTACK]) == "", "Jam inside a triple breaks it")
	var resolver := ComboResolver.new()
	resolver.record_candidate(record(1, C.ATTACK))
	check(resolver.evaluate(C.MISFIRE).combo == null, "An unmatched Empty does not complete a combo")
	resolver.record_candidate(record(2, C.MISFIRE))
	check(resolver.history.size() == 2 and resolver.history[1].category == C.MISFIRE, "Empty occupies a shot in combo history")
	var jam := record(3, C.MISFIRE)
	jam.jammed = true
	resolver.record_candidate(jam)
	check(resolver.history.is_empty(), "Jam clears the combo history")
	for mode in [M.ORDERED, M.RAW_ORDERED]:
		check(matches(combo(mode, [C.GUARD, C.ATTACK, C.ATTACK]), [C.WILD, C.ATTACK, C.ATTACK]) == "shot 3", "Wild fills an ordered slot (mode %d)" % mode)
		check(matches(combo(mode, [C.WILD, C.WILD, C.WILD]), [C.WILD, C.WILD, C.WILD]) == "shot 3", "Three Wilds match W → W → W (mode %d)" % mode)
		check(matches(combo(mode, [C.WILD, C.WILD, C.WILD]), [C.ATTACK, C.WILD, C.WILD]) == "", "A Wild slot still needs a Wild (mode %d)" % mode)
	var same := combo(M.SAME_CATEGORY, [10, 10, 10])
	check(matches(same, [C.ATTACK, C.WILD, C.ATTACK]) == "shot 3", "Wild completes any-category triple")
	check(matches(same, [C.WILD, C.WILD, C.WILD]) == "shot 3", "Three Wilds are a same-category triple")
	check(matches(same, [C.ATTACK, C.WILD, C.GUARD]) == "", "Two different categories are not the same category")
	var one_pair := combo(M.ONE_PAIR, [10, 10, 11])
	check(matches(one_pair, [C.ATTACK, C.ATTACK, C.WILD]) == "shot 3", "Wild becomes the odd category for a pair")
	check(matches(one_pair, [C.ATTACK, C.GUARD, C.WILD]) == "shot 3", "Wild completes the pair")
	check(matches(one_pair, [C.ATTACK, C.ATTACK, C.ATTACK]) == "", "Three of one category is not one pair")
	check(matches(one_pair, [C.ATTACK, C.GUARD, C.RECOVERY]) == "", "Three different categories are not one pair")
	var distinct := combo(M.DISTINCT, [10, 11, 12])
	check(matches(distinct, [C.ATTACK, C.GUARD, C.WILD]) == "shot 3", "Wild fills a missing category")
	# A combo the shots match exactly outranks one they complete only via a Wild.
	var exact := combo(M.ORDERED, [C.WILD, C.ATTACK, C.ATTACK])
	exact.id = &"EXACT"
	var substituted := combo(M.ORDERED, [C.GUARD, C.ATTACK, C.ATTACK])
	substituted.id = &"SUBSTITUTED"
	var both := ComboResolver.new()
	both.definitions = [substituted, exact]
	both.record_candidate(record(1, C.WILD))
	both.record_candidate(record(2, C.ATTACK))
	check(both.record_candidate(record(3, C.ATTACK)).combo == exact, "Exact matches beat Wild substitutions")

func empty_combo_rules() -> void:
	var M := ComboDefinition.MatchMode
	var breath := combo(M.ORDERED, [C.MISFIRE, C.ATTACK])
	breath.id = &"BREATH"
	check(matches(breath, [C.MISFIRE, C.ATTACK]) == "shot 2", "A real empty completes E → A")
	check(matches(breath, [C.WILD, C.ATTACK]) == "", "Wild cannot fill E")
	check(matches(breath, [JAM, C.ATTACK]) == "", "A jam cannot fill E")
	check(matches(breath, [C.MISFIRE, JAM, C.ATTACK]) == "", "A jam breaks E history")
	check(matches(breath, [C.MISFIRE, C.GUARD, C.ATTACK]) == "", "E patterns include intervening shots")
	var ends_empty := combo(M.ORDERED, [C.ATTACK, C.MISFIRE])
	check(matches(ends_empty, [C.ATTACK, C.MISFIRE]) == "shot 2", "An Empty shot can complete an E-ending combo")
	var ending_resolver := ComboResolver.new()
	ending_resolver.definitions = [ends_empty]
	ending_resolver.record_candidate(record(1, C.ATTACK))
	check(ending_resolver.evaluate(C.MISFIRE).combo == ends_empty, "Preview can show an E-ending combo")
	var bridge := combo(M.ORDERED, [C.ATTACK, C.MISFIRE, C.ATTACK])
	bridge.id = &"BRIDGE"
	check(matches(bridge, [C.ATTACK, C.MISFIRE, C.ATTACK]) == "shot 3", "A → E → A matches across a real empty")
	var roulette := combo(M.ORDERED, [C.MISFIRE, C.MISFIRE, C.ATTACK])
	check(matches(roulette, [C.MISFIRE, C.MISFIRE, C.ATTACK]) == "shot 3", "E → E → A matches two empties")
	var attack_pair := combo(M.ORDERED, [C.ATTACK, C.ATTACK])
	attack_pair.id = &"DOUBLE"
	attack_pair.priority = 400
	breath.priority = 300
	var resolver := ComboResolver.new()
	resolver.definitions = [breath, attack_pair]
	resolver.record_candidate(record(1, C.ATTACK))
	resolver.record_candidate(record(2, C.MISFIRE))
	check(resolver.record_candidate(record(3, C.ATTACK)).combo == breath, "A → E → A completes E → A, not the test pair")
	resolver = ComboResolver.new()
	resolver.definitions = [bridge, attack_pair]
	resolver.record_candidate(record(1, C.ATTACK))
	resolver.record_candidate(record(2, C.MISFIRE))
	var result := resolver.record_candidate(record(3, C.ATTACK))
	check(result.combo == bridge and result.contributors[1].misfire and result.shot.matched_categories == [C.ATTACK, C.MISFIRE, C.ATTACK], "Longer E pattern wins and keeps its empty contributor")
	check(matches(attack_pair, [C.ATTACK, C.MISFIRE, C.ATTACK]) == "", "Ordinary combos cannot bridge an Empty")
	fresh([0, 1])
	var breath_hold: ComboDefinition = preload("uid://by5ygruqvboir")  # res://data/combos/EA.tres
	var hp_before := duel.enemy_hp
	duel.fire_next_shot()
	duel.fire_next_shot()
	var final_shot := duel.combos.recent[1]
	check(final_shot.combo == breath_hold and duel.enemy_hp == hp_before - final_shot.direct_damage - floori(final_shot.direct_damage * 0.5), "Breath Hold adds half the Attack's direct damage")

## A two-round combo always pays less than the three-round combo above it.
func tiers() -> void:
	var at := {}
	for definition: ComboDefinition in ComboResolver.ACTIVE_COMBOS.combos:
		at[definition.id] = definition
	for pair_id: StringName in [&"AA", &"GG", &"RR", &"FF", &"PP", &"BB", &"GA", &"FA", &"EA"]:
		check(at.has(pair_id), "%s is active" % pair_id)
	for ids: Array in [[&"GG", &"GGG"], [&"RR", &"RRR"], [&"PP", &"FPP"], [&"BB", &"FBB"], [&"FA", &"FAA"]]:
		check(at[ids[0]].amount < at[ids[1]].amount, "%s pays less than %s" % ids)
	check(at[&"FF"].amount < at[&"FFF"].bonus_tp and at[&"GA"].amount < at[&"GAA"].bonus_block, "Clear Head and Cover Fire stay below Perfect Focus and Counter Draw")
	# Both add to a shot's own damage, so compare over real Attack values.
	for damage in range(3, 14):
		var critical := floori(damage * at[&"AAA"].amount / 100.0)
		var breath := floori(damage * at[&"EA"].amount / 100.0)
		check(at[&"AA"].amount < critical and breath < critical and breath < at[&"EAA"].amount, "Pairs stay below Critical Shot and Ambush on a %d-damage shot" % damage)

func empty_rewards() -> void:
	fresh([0, 1, 1])
	var preview := duel.preview_sequence(0)
	check(preview.combo_chances.size() == 2 and preview.any_combo_chance == 1.0, "EAA previews both combos in one volley")
	duel.fire_next_shot()
	duel.fire_next_shot()
	check(duel.enemy_hp == 96, "Breath Hold adds half of the first Standard, rounded down")
	duel.fire_next_shot()
	check(duel.enemy_hp == 86, "Ambush adds seven on top of the second Standard")
	fresh([0, 4, 4])
	duel.tp = 0
	for i in 3: duel.fire_next_shot()
	check(duel.block == 12 and duel.tp == 1, "Take Cover adds six Block and one TP")
	fresh([0, 8, 8])
	duel.hp = 5
	duel.player_status.poison = 4
	duel.player_status.burn = 3
	for i in 3: duel.fire_next_shot()
	check(duel.hp == 14 and duel.player_status.poison == 0 and duel.player_status.burn == 0, "Catch Your Breath heals three beyond the two Recovery rounds and cleanses both statuses")
	fresh([1, 1, 1])
	duel.ammo.chambers[0].jammed = true
	check(duel.preview_sequence(0).combo_chances.keys().map(func(c: ComboDefinition) -> StringName: return c.id) == [&"AA"], "Jams cannot start Empty combos")
	for i in 3: duel.fire_next_shot()
	check(duel.combos.activated.keys() == [&"AA"], "A jam does not trigger Breath Hold or Ambush")

func riposte_rewards() -> void:
	fresh([6, 4, 4])
	for i in 3: duel.fire_next_shot()
	check(duel.player_status.counter == 4 and duel.block == 6, "Riposte grants four Counter alongside Guard Block")
	duel.finish_shot_sequence()
	check(duel.player_status.counter == 0, "Unused Counter expires after the enemy phase")
	var target := EnemyDefinition.new()
	target.max_hp = 100
	var attack := EnemyAction.new()
	attack.amount = 2
	attack.hits = 2
	target.actions = [EnemyActionSlot.new([attack])]
	fresh([6, 4, 20], false, target)
	for i in 3: duel.fire_next_shot()
	check(duel.player_status.counter == 7, "Riposte stacks with Counter Round")
	var before := duel.hp
	duel.finish_shot_sequence()
	check(duel.hp == before and duel.enemy_hp == 93 and duel.player_status.counter == 0, "A blocked attack triggers Riposte once")

func examples() -> void:
	# Bullet ids: 1 Standard (A), 4 Guard (G), 8 Recovery (R), 6 Focus (F),
	# 10 Wild (W), 11 Venom (P), 0 empty chamber.
	var cases: Array[Array] = [
		[[1, 1, 1], ["", "Double Tap", "Critical Shot"]],
		[[6, 1, 1], ["", "Take Aim", "Deadeye"]],
		[[6, 4, 4], ["", "", "Riposte"]],
		[[4, 4, 4], ["", "Brace", "Iron Fortress"]],
		[[8, 8, 8], ["", "Patch Up", "Miracle Cure"]],
		[[6, 6, 6], ["", "Clear Head", "Perfect Focus"]],
		[[4, 1, 1], ["", "Cover Fire", "Counter Draw"]],
		# Three different categories only pay for a pair inside them.
		[[1, 4, 8], ["", "", ""]],
		[[8, 4, 1], ["", "", "Cover Fire"]],
		[[4, 1, 4], ["", "Cover Fire", ""]],
		# An Empty takes its own slot; the final Attack can complete E → A.
		[[1, 0, 1], ["", "", "Breath Hold"]],
		[[0, 1, 1], ["", "Breath Hold", "Ambush"]],
		[[0, 4, 4], ["", "", "Take Cover"]],
		[[0, 8, 8], ["", "", "Catch Your Breath"]],
		[[0, 4, 10], ["", "", "Take Cover"]],
		[[0, 8, 4], ["", "", ""]],
		[[1, 1, 0], ["", "Double Tap", ""]],
		# Wild counts toward any combo; real Wilds make Jackpot.
		[[10, 10, 10], ["", "Double Tap", "Jackpot"]],
		[[10, 1, 1], ["", "Double Tap", "Critical Shot"]],
		[[1, 8, 10], ["", "", "Patch Up"]],
		[[8, 8, 10], ["", "Patch Up", "Miracle Cure"]],
		[[8, 10, 11], ["", "Patch Up", "Seep"]],
		[[6, 11, 11], ["", "", "Toxic"]],
		[[6, 14, 14], ["", "", "Ignition"]],
		[[6, 10, 11], ["", "Take Aim", "Toxic"]],
		[[1, 11, 11], ["", "", "Seep"]],
		[[1, 14, 14], ["", "", "Kindle"]],
		[[6, 10, 1], ["", "Take Aim", "Deadeye"]],
		# Higher priority wins a tie: Iron Fortress (400) over Counter Draw (300).
		[[4, 10, 10], ["", "Cover Fire", "Iron Fortress"]],
		[[1, 11, 1], ["", "", ""]],
	]
	for test_case in cases:
		var ids: Array[int] = []
		ids.assign(test_case[0])
		fresh(ids)
		var activations: Array[String] = []
		var listener := func(combo: ComboDefinition) -> void: activations.append(combo.title)
		duel.combo_resolved.connect(listener)
		var seen: Dictionary[StringName, bool] = {}
		for index in ids.size():
			var before := activations.size()
			duel.fire_next_shot()
			var shot := duel.combos.recent[index]
			var expected: String = test_case[1][index]
			check((shot.combo.title if shot.combo else "") == expected, "%s shot %d activation %s" % [ids, index + 1, expected])
			check(activations.size() == before + int(not expected.is_empty()), "At most one immediate event per successful shot")
			if shot.combo:
				check(not seen.has(shot.combo.id), "Each unique combo activates once per turn")
				seen[shot.combo.id] = true
			check(duel.combos.history.size() == index + 1, "Each shot, including Empty, occupies combo history")
		var before := activations.size()
		duel.finish_shot_sequence(true)
		duel.finish_shot_sequence(true)
		check(activations.size() == before, "Volley end never pays combos again")
		check(duel.combos.history.size() == 3, "History remains available until turn end")
		duel.resolve_enemy_turn(true)
		check(duel.combos.history.is_empty() and duel.combos.activated.is_empty(), "Turn end clears history and activation tracking")
		duel.combo_resolved.disconnect(listener)

func guards_and_integration() -> void:
	var resolver := ComboResolver.new()
	resolver.record_candidate(record(1, C.MISFIRE))
	var pair := resolver.record_candidate(record(2, C.ATTACK))
	check(resolver.claim(pair) and not resolver.claim(pair), "Claim before effects prevents duplicate activations")
	check(resolver.record_candidate(pair.shot).combo == null and resolver.history.size() == 2, "Duplicate shot IDs cannot extend history")
	check(resolver.record_candidate(record(3, C.MISFIRE)).combo == null, "Unmatched Empty activates no combo")
	resolver.clear_turn()
	check(resolver.history.is_empty() and resolver.activated.is_empty(), "Resolver clears turn state")
	for golden in [false, true]:
		fresh([1, 1, 1], golden)
		duel.fire_next_shot()
		duel.fire_next_shot()
		var before := duel.enemy_hp
		duel.fire_next_shot()
		check(duel.enemy_hp == before - 2 * duel.combos.recent[2].direct_damage, "Critical Shot doubles final damage including Golden")
	fresh([1, 1, 1])
	var tracker := ObjectiveProgress.new()
	tracker.track(preload("uid://x1oao5h58t4a"), duel)  # res://objectives/combos.tres
	var recursive := func(_combo: ComboDefinition) -> void:
		var count := duel.combos.recent.size()
		duel.fire_next_shot()
		duel.activate_combo(duel.best_match)
		duel.finish_shot_sequence()
		duel.resolve_enemy_turn()
		check(duel.combos.recent.size() == count, "Combo callbacks cannot recursively fire or end the turn")
	duel.combo_resolved.connect(recursive)
	for i in 3: duel.fire_next_shot()
	check(tracker.progress == 2, "Bounty counts the pair and the triple")
	var combo_logs := 0
	for line in duel.logs:
		if " | " in line and "Critical Shot" in line: combo_logs += 1
	check(combo_logs == 1, "Playtest logger records each immediate activation")
	duel.combo_resolved.disconnect(recursive)
	duel.state_changed.disconnect(tracker.on_phase.bind(duel))
	duel.combo_resolved.disconnect(tracker.on_combo_resolved)
	var iron_fortress: ComboDefinition = preload("uid://smffciexp6j5")  # res://data/combos/GGG.tres
	fresh([4, 4, 4])
	duel.fire_next_shot()
	var block_before := duel.block
	duel.fire_next_shot()
	check(duel.block == block_before + duel.combos.recent[1].values.get("block", 0) + 2, "Two Guards add Brace's two Block")
	block_before = duel.block
	duel.fire_next_shot()
	check(duel.combos.recent[2].combo == iron_fortress and duel.block == block_before + duel.combos.recent[2].values.get("block", 0) + iron_fortress.amount + iron_fortress.bonus_block, "Iron Fortress adds its block on shot three")
	fresh([1, 1, 1])
	var damage := {"hp": 0, "wins": 0, "enemy": 0}
	var on_damage := func(player: bool, _absorbed: int, loss: int) -> void:
		if not player: damage.hp += loss
	var on_phase := func(state: Duel.State) -> void:
		if state == Duel.State.VICTORY: damage.wins += 1
		if state == Duel.State.ENEMY_TURN: damage.enemy += 1
	duel.damage_resolved.connect(on_damage)
	duel.state_changed.connect(on_phase)
	duel.enemy_hp = 9
	duel.fire_next_shot()
	duel.fire_next_shot()
	duel.fire_next_shot()
	check(duel.enemy_hp == 0 and duel.combos.recent[2].combo.title == "Critical Shot" and damage.wins == 0, "Lethal shot completes its combo before victory")
	duel.fire_next_shot()
	check(duel.combos.recent.size() == 3 and duel.pending_chambers.is_empty(), "No shot fires after the enemy falls")
	duel.finish_shot_sequence()
	duel.finish_shot_sequence()
	check(damage.hp == 9 and damage.wins == 1 and damage.enemy == 0, "Lethal volley reports actual damage and wins once without enemy action")
	check(duel.combos.history.is_empty() and duel.combos.activated.is_empty(), "Combat end clears turn tracking")
	duel.damage_resolved.disconnect(on_damage)
	duel.state_changed.disconnect(on_phase)
	# Two Recovery rounds and a lethal Wild complete Miracle Cure.
	var miracle_cure: ComboDefinition = preload("uid://d3e10j8yhsnxm")  # res://data/combos/RRR.tres
	var healed_hp: int = 18 + 2 * DuelCatalog.bullet_by_id("8").amount + miracle_cure.amount + 2  # Patch Up on the way
	fresh([8, 8, 10])
	duel.hp = 18
	duel.enemy_hp = 1
	for i in 3: duel.fire_next_shot()
	check(duel.enemy_hp == 0 and duel.hp == healed_hp and duel.resolved_combo == miracle_cure, "Lethal shot resolves healing combo before victory")
	duel.finish_shot_sequence()
	check(duel.state == Duel.State.VICTORY and duel.hp == healed_hp, "Victory preserves immediate healing reward")
	fresh([1, 0, 0])
	for i in 3: duel.fire_next_shot()
	duel.finish_shot_sequence(true)
	duel.resolve_enemy_turn(true)
	duel.complete_turn(true)
	check(duel.combos.history.is_empty() and duel.combos.activated.is_empty() and duel.resolved_combo == null, "New turn starts clean")
	duel.prepare_turn()
	var debug := DuelDebugPanel.new()
	for i in 3: debug.set_slot(duel.ammo, i, DuelCatalog.BULLETS[0])
	duel.debug_next_chamber = 0
	duel.spin()
	duel.begin_shot_sequence()
	duel.fire_next_shot()
	check(duel.combos.recent[0].combo == null, "No cross-turn matching")
	duel.fire_next_shot()
	duel.fire_next_shot()
	check(duel.combos.recent[2].combo.title == "Critical Shot", "Combo can activate again next turn")

func special_rounds() -> void:
	fresh([1, 3, 18])
	var preview := duel.preview_sequence(0)
	check(preview.categories == [C.ATTACK, C.ATTACK, C.ATTACK] and preview.any_combo_chance == 1.0, "Preview counts Phantom as Attack")
	duel.fire_next_shot()
	duel.fire_next_shot()
	var copy := duel.fire_next_shot()
	check(copy.bullet_id == 18 and copy.category == C.ATTACK and copy.direct_damage == 7, "Phantom keeps its identity and copies Deadeye")
	check(copy.combo != null and copy.combo.id == &"AAA" and duel.enemy_hp == 74, "Phantom completes Critical Shot")
	fresh([8, 9, 18])
	duel.hp = 5
	duel.player_status.poison = 3
	duel.player_status.burn = 4
	duel.fire_next_shot()
	duel.fire_next_shot()
	check(duel.hp == 12 and duel.player_status.poison == 3 and duel.player_status.burn == 4, "Medic heals without cleansing")
	copy = duel.fire_next_shot()
	check(copy.combo != null and copy.combo.id == &"RRR" and duel.hp == 22 and duel.player_status.poison == 0 and duel.player_status.burn == 0, "Miracle Cure cleanses after Phantom copies Medic")
	for golden in [false, true]:
		fresh([17, 3, 18], golden)
		duel.fire_next_shot()
		check(duel.player_status.loaded == 100, "Loaded grants +100%")
		check(duel.fire_next_shot().direct_damage == (28 if golden else 14), "Loaded doubles Deadeye")
		check(duel.fire_next_shot().direct_damage == 7, "Phantom repeats base strength only")

func _initialize() -> void:
	misfire_and_wild_rules()
	empty_combo_rules()
	tiers()
	empty_rewards()
	riposte_rewards()
	examples()
	guards_and_integration()
	special_rounds()
	duel.free()
	print("Combo check ", failures == 0, " - ", checks, " checks")
	quit(int(failures > 0))
