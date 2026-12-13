class_name EnemyIntentData
extends RefCounted

# Presentation categories include future actions without changing combat's action enum.
enum Category { ATTACK, MULTI_ATTACK, BLOCK, COUNTER, HEAL, POISON, BURN, BUFF, DISRUPTION, JAM }
enum Timing { PENDING, ACTIVE, RESOLVED, SPENT, SKIPPED }

var key: StringName
var category: Category
var amount: int
var hits := 1
var timing := Timing.PENDING
var details: String

func title() -> String:
	return Category.keys()[category].capitalize().replace("_", " ")

func value_text() -> String:
	return "%d\u00d7%d" % [amount, hits] if category == Category.MULTI_ATTACK else str(amount)

func timing_text() -> String:
	return ["Ready", "Active", "Done", "Spent", "Skipped"][timing]

static func entry(id: StringName, kind: Category, value: int, description: String) -> EnemyIntentData:
	var item := EnemyIntentData.new()
	item.key = id
	item.category = kind
	item.amount = value
	item.details = description
	return item

static func category_for(action: int, hit_count: int) -> Category:
	match action:
		EnemyDefinition.Action.ATTACK: return Category.MULTI_ATTACK if hit_count > 1 else Category.ATTACK
		EnemyDefinition.Action.BLOCK: return Category.BLOCK
		EnemyDefinition.Action.COUNTER: return Category.COUNTER
		EnemyDefinition.Action.HEAL: return Category.HEAL
		EnemyDefinition.Action.POISON: return Category.POISON
		EnemyDefinition.Action.BURN: return Category.BURN
		EnemyDefinition.Action.JAM: return Category.JAM
	return Category.DISRUPTION

static func modifier_category(modifier: BossModifierData) -> Category:
	match modifier.effect:
		BossModifierData.Effect.POISON: return Category.POISON
		BossModifierData.Effect.BURN: return Category.BURN
		BossModifierData.Effect.JAM: return Category.JAM
		BossModifierData.Effect.COUNTER: return Category.COUNTER
		BossModifierData.Effect.HEAL: return Category.HEAL
	return Category.BUFF


## Intent of the duel's focused enemy (see Duel focus accessors).
static func from_duel(duel: Duel, executed: Dictionary[StringName, bool]) -> Array[EnemyIntentData]:
	return from_enemy(duel, duel.focus, executed)


## Intent of one specific enemy, read without changing combat.
static func from_enemy(duel: Duel, foe: EnemyCombatant, executed: Dictionary[StringName, bool]) -> Array[EnemyIntentData]:
	var items: Array[EnemyIntentData] = []
	if foe == null or duel.state in [Duel.State.COMBAT_START, Duel.State.TURN_START]:
		return items
	var definition := foe.definition
	for effect_index in foe.selected_effects.size():
		var action := foe.action(effect_index)
		var amount := duel.intent_amount_for(foe, effect_index)
		var hit_count := foe.hit_count(effect_index)
		var primary := entry(&"primary" if effect_index == 0 else StringName("primary:%d" % effect_index), category_for(action, hit_count), amount, "")
		primary.hits = hit_count
		var resolved := foe.resolved_effects.has(effect_index)
		if action == EnemyDefinition.Action.BLOCK:
			primary.amount = foe.block
			primary.timing = Timing.ACTIVE if primary.amount > 0 else Timing.SPENT
			primary.details = "Already raised %d block during preparation. %d block remains; absorbs damage during this firing window." % [amount, foe.block]
		elif action == EnemyDefinition.Action.JAM:
			primary.timing = Timing.RESOLVED if resolved else Timing.PENDING
			primary.details = "Jams %d loaded chamber%s at the start of your turn. The round remains beneath the jam. Firing that chamber clears the jam but wastes the shot and breaks the combo. Eject, loading, swapping, and rerolling leave the jam in place; Grease clears one jam for 1 TP. A plain empty chamber counts as E in combos." % [amount, "" if amount == 1 else "s"]
		elif action == EnemyDefinition.Action.COUNTER:
			primary.amount = foe.status.counter
			primary.timing = Timing.ACTIVE if primary.amount > 0 else Timing.SPENT
			primary.details = "Already armed during preparation. Retaliates once for %d damage when damaged and still alive. %d damage remains ready; expires after the firing window." % [amount, primary.amount]
		else:
			primary.timing = Timing.RESOLVED if resolved else Timing.PENDING
			match action:
				EnemyDefinition.Action.ATTACK:
					primary.details = "%d damage per hit, %d hit(s), %d total before player block. Base %d, active bonuses +%d per hit." % [amount, hit_count, amount * hit_count, foe.base_amount(effect_index), duel.attack_bonus_for(foe, effect_index)]
					if definition.low_health_attack_bonus > 0:
						primary.details += " Low-health bonus +%d applies strictly below half HP (%s)." % [definition.low_health_attack_bonus, "active" if foe.hp * 2 < definition.max_hp else "inactive"]
					for modifier in duel.boss_modifiers:
						if modifier.effect == BossModifierData.Effect.ATTACK_BONUS:
							primary.details += " %s: +%d per hit." % [modifier.title, modifier.amount]
				EnemyDefinition.Action.HEAL:
					primary.details = "Heals up to %d enemy HP, capped at %d HP. Currently missing %d HP." % [amount, definition.max_hp, definition.max_hp - foe.hp]
				EnemyDefinition.Action.POISON:
					primary.details = "Adds %d Poison to the hunter. It ticks at the start of the hunter's turn. %s" % [amount, DuelStatuses.POISON_RULE]
				EnemyDefinition.Action.BURN:
					primary.details = "Adds %d Burn to the hunter. It ticks at the start of the hunter's turn, %d damage in all unless Block soaks it. %s" % [amount, DuelStatuses.burn_potential(amount), DuelStatuses.BURN_RULE]
			primary.details += " Executes after player firing and enemy status ticks, if both combatants survive."
		items.append(primary)
		# Counter's block and starting boss block share the same live block pool.
		var counter_block := action == EnemyDefinition.Action.COUNTER and definition.counter_block > 0
		var starting_block := duel.turn == 1 and duel.modifier_amount(BossModifierData.Effect.START_BLOCK) > 0
		if action != EnemyDefinition.Action.BLOCK and (counter_block or starting_block):
			var guard := entry(&"guard", Category.BLOCK, foe.block, "Already granted defensive block. %d total block remains in the shared enemy block pool; expires after the firing window." % foe.block)
			guard.timing = Timing.ACTIVE if guard.amount > 0 else Timing.SPENT
			items.append(guard)
		if starting_block:
			for item in items:
				if item.category == Category.BLOCK:
					item.details += " Includes %d starting block from active boss modifiers." % duel.modifier_amount(BossModifierData.Effect.START_BLOCK)
	# Periodic boss modifiers act through the first living enemy only.
	var modifiers: Array[BossModifierData] = []
	if foe.index == duel.first_living_index():
		modifiers = duel.boss_modifiers
	for modifier in modifiers:
		if not modifier.due(duel.turn):
			continue
		var id := StringName("modifier:%d" % modifier.get_instance_id())
		var kind := modifier_category(modifier)
		var when := "Acted at the start of your turn." if modifier.acts_in_preparation() else "Executes after the main action if both combatants survive."
		var item := entry(id, kind, modifier.amount, "%s: %s Every %d turns; due this turn. %s" % [modifier.title, modifier.description, modifier.interval, when])
		if kind == Category.POISON:
			item.details += " " + DuelStatuses.POISON_RULE
		elif kind == Category.BURN:
			item.details += " " + DuelStatuses.BURN_RULE
		item.timing = Timing.RESOLVED if executed.has(id) else Timing.PENDING
		items.append(item)
	if duel.state in [Duel.State.VICTORY, Duel.State.DEFEAT]:
		for item in items:
			if item.timing == Timing.PENDING:
				item.timing = Timing.SKIPPED
	return items
