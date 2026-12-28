class_name EffectResolver
extends RefCounted

const E := BulletDefinition.Effect
const WILD := preload("uid://7afod163w7m5")  # res://data/bullets/wild.tres

static func apply(d: Duel, bullet: BulletDefinition, shot: ShotRecord, scale: float) -> void:
	if bullet.effect == E.COPY:
		if d.previous and d.previous.effect != E.COPY:
			shot.add("copied_id", d.previous.id)
			var copied := d.previous
			var bonus := RunData.engraving(bullet)
			if bonus > 0 and RunData.supports_engraving(copied):
				copied = RunData.boosted_round(copied, bonus)
			apply(d, copied, shot, 1.0)
		return
	var base := bullet.amount
	if bullet.effect in [E.LUCKY, E.RANDOM_TP]:
		base = d.rng.randi_range(bullet.amount, bullet.secondary)
	var amount := roundi(base * scale)
	match bullet.effect:
		E.DAMAGE, E.LUCKY, E.DOUBLE_HIT, E.JACKPOT:
			var count := bullet.secondary if bullet.effect == E.DOUBLE_HIT else 1
			for hit in count:
				shot.direct_damage += amount
				shot.add("damage", d.player_attack(amount))
			if bullet.effect == E.JACKPOT:
				shot.add("conditional_tp", bullet.secondary)
		E.BLOCK, E.COUNTER:
			d.block += amount
			shot.add("block", amount)
			if bullet.effect == E.COUNTER:
				var counter := roundi(bullet.secondary * scale)
				d.player_status.counter += counter
				shot.add_status("counter", counter)
		E.HEAL, E.CLEANSE:
			if d.hp > 0:
				var healed := mini(amount, d.max_hp - d.hp)
				shot.add("healing", healed)
				d.convert_excess_healing(amount - healed)
				d.hp = mini(d.max_hp, d.hp + amount)
			if bullet.effect == E.CLEANSE:
				d.player_status.poison = 0
				d.player_status.burn = 0
		E.TP, E.RANDOM_TP:
			var gained := base
			shot.add("tp", mini(gained, d.max_tp - d.tp))
			d.tp = mini(d.max_tp, d.tp + gained)
		E.BURN:
			shot.add_status("burn", d.apply_burn(amount))
		E.POISON:
			shot.add_status("poison", d.apply_poison(amount))
		E.INSURE:
			d.log_event("Insurance requires redesign: combo preservation is obsolete.")
		E.LOAD:
			d.player_status.loaded = base
			shot.add_status("loaded_percent", base)
		E.TRANSMUTE:
			var candidates: Array[Chamber] = []
			for chamber in d.ammo.chambers:
				if chamber.bullet and chamber.index != shot.chamber_index:
					candidates.append(chamber)
			if not candidates.is_empty():
				var chosen := candidates[d.rng.randi_range(0, candidates.size() - 1)]
				d.ammo.eject(chosen.index)
				chosen.bullet = RoundInstance.new(WILD, true)
				shot.add("transformed_chamber", chosen.index + 1)
