class_name BountyObjectiveData
extends Resource

## RETIRED_LUCKY belonged to a removed combo objective. The slot stays
## so objectives saved as numbers keep their meaning (DISTINCT_COMBOS = 7).
enum Metric { COMBOS, TURNS, BLOCK, HP_LOSS, GOLDEN, TRICKS, RETIRED_LUCKY, DISTINCT_COMBOS }
@export var id: StringName
@export var title: String
@export_multiline var description: String
@export var metric: Metric
@export var target: int
@export var bonus_money: int
@export var required_enemy_actions: Array[int]
@export var required_bullet_effects: Array[int]
@export var min_distinct_categories := 0
@export var min_shots := 1
@export var requires_tricks := false
@export var requires_golden := false

## Compatibility form reading the loadout from a configured Duel.
func eligible(enemy: EnemyDefinition, pouch: Array[BulletDefinition], duel: Duel) -> bool:
	var rules := DuelConfig.new()
	rules.shots_per_turn = duel.shots_per_turn
	rules.max_trick = duel.max_trick
	return eligible_for(enemy, pouch, duel.revolver, duel.tricks, rules)


## Whether this objective can be completed with the given loadout and rules.
func eligible_for(enemy: EnemyDefinition, pouch: Array[BulletDefinition], revolver: RevolverData,
		tricks: Array[TrickDefinition], rules: DuelConfig) -> bool:
	if pouch.is_empty() or rules.shots_per_turn < min_shots:
		return false
	if requires_golden and revolver.golden_indices.is_empty():
		return false
	if requires_tricks and Trick.limit_loadout(tricks, rules.max_trick).is_empty():
		return false
	var categories: Array[int] = []
	var effect_ok := required_bullet_effects.is_empty()
	for bullet in pouch:
		if bullet.category != BulletDefinition.Category.WILD and bullet.category not in categories:
			categories.append(bullet.category)
		if bullet.effect in required_bullet_effects:
			effect_ok = true
	if categories.size() < min_distinct_categories or not effect_ok:
		return false
	for slot in enemy.actions:
		if slot:
			for move in slot.options:
				if move and move.action_type in required_enemy_actions:
					return true
	return required_enemy_actions.is_empty()
