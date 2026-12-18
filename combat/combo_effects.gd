extends RefCounted

const Reward := ComboDefinition.Reward

static func apply(duel: Duel, combo: ComboDefinition, shot: ShotRecord, middle: ShotRecord) -> void:
	match combo.reward:
		Reward.FINAL_DAMAGE:
			# amount = percent of the final shot's direct damage; 0 means 100%.
			damage(duel, fraction(shot.direct_damage, combo.amount if combo.amount > 0 else 100))
		Reward.DAMAGE:
			damage(duel, combo.amount)
		Reward.BLOCK:
			duel.block += combo.amount
		Reward.HEAL:
			heal(duel, combo.amount)
		Reward.TP:
			duel.tp = mini(duel.max_tp, duel.tp + combo.amount)
		Reward.CLEANSE:
			heal(duel, combo.amount)
			duel.player_status.burn = 0
			duel.player_status.poison = 0
		Reward.FREE_TRICK:
			duel.player_status.free_trick = true
		Reward.REPEAT_STATUS:
			damage(duel, combo.amount)
			if middle:
				repeat_statuses(duel, middle, 100)
		Reward.PERCENTAGE_REPEAT:
			damage(duel, fraction(shot.direct_damage, combo.amount))
			duel.block += fraction(shot.values.get("block", 0), combo.amount)
			heal(duel, fraction(shot.values.get("healing", 0), combo.amount))
			repeat_statuses(duel, shot, combo.amount)
		Reward.POISON:
			duel.apply_poison(combo.amount)
		Reward.COUNTER:
			duel.player_status.counter += combo.amount
		Reward.BURN:
			duel.apply_burn(combo.amount)
	duel.block += combo.bonus_block
	duel.tp = mini(duel.max_tp, duel.tp + combo.bonus_tp)

static func damage(duel: Duel, amount: int) -> void:
	if amount > 0:
		duel.player_attack(amount, false)

static func heal(duel: Duel, amount: int) -> void:
	# Healing never revives a hunter who has already fallen.
	if duel.hp > 0:
		duel.convert_excess_healing(maxi(0, amount - (duel.max_hp - duel.hp)))
		duel.hp = mini(duel.max_hp, duel.hp + amount)

static func fraction(quantity: int, percent: int) -> int:
	return floori(quantity * percent / 100.0)

static func repeat_statuses(duel: Duel, shot: ShotRecord, percent: int) -> void:
	duel.apply_burn(fraction(shot.statuses.get("burn", 0), percent))
	duel.apply_poison(fraction(shot.statuses.get("poison", 0), percent))
	if percent == 100:
		if shot.statuses.has("counter"):
			duel.player_status.counter = shot.statuses["counter"]
		if shot.statuses.has("loaded_percent"):
			duel.player_status.loaded = shot.statuses["loaded_percent"]
		if shot.statuses.has("insurance"):
			duel.player_status.insurance = true
	else:
		duel.player_status.counter += fraction(shot.statuses.get("counter", 0), percent)
		duel.player_status.loaded += fraction(shot.statuses.get("loaded_percent", 0), percent)
