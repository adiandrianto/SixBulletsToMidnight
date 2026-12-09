class_name PlaytestInvariants
extends RefCounted
## Rule checks after every simulated step. Failures are recorded, never thrown,
## so one bad battle cannot hide the rest of a batch.

static func check(duel: Duel, battle: PlaytestBattle, permanent: int) -> void:
	if battle.invariant_failures.size() > 20:
		return
	var fail := func(why: String) -> void:
		battle.invariant_failures.append("T%d %s: %s" % [duel.turn, Duel.State.keys()[duel.state], why])
	if duel.hp < 0 or duel.hp > duel.max_hp:
		fail.call("player HP %d outside 0..%d" % [duel.hp, duel.max_hp])
	if duel.tp < 0 or duel.tp > duel.max_tp:
		fail.call("TP %d outside 0..%d" % [duel.tp, duel.max_tp])
	if duel.block < 0:
		fail.call("negative player block")
	for foe in duel.enemies:
		if foe.hp < 0 or foe.hp > foe.definition.max_hp:
			fail.call("%s HP %d outside 0..%d" % [foe.definition.title, foe.hp, foe.definition.max_hp])
		if foe.block < 0:
			fail.call("%s negative block" % foe.definition.title)
	# Every permanent round sits in exactly one place; temporary Wilds are extra.
	var seen := {}
	var count := 0
	var piles: Array[RoundInstance] = []
	piles.append_array(duel.ammo.draw_pile)
	piles.append_array(duel.ammo.discard)
	for round in duel.ammo.hand:
		if round:
			piles.append(round)
	for chamber in duel.ammo.chambers:
		if chamber.bullet:
			piles.append(chamber.bullet)
	for round in piles:
		if seen.has(round):
			fail.call("round %s in two places" % round.definition.title)
		seen[round] = true
		if not round.temporary:
			count += 1
	if count != permanent:
		fail.call("%d permanent rounds tracked, pouch has %d" % [count, permanent])
