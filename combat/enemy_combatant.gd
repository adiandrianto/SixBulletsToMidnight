class_name EnemyCombatant
extends RefCounted

## One opponent in a Duel. Every field is owned by this enemy alone, so a
## volley that burns one target never touches another target's stacks or block.

var index := 0
var definition: EnemyDefinition
var hp := 0
var block := 0
var status := DuelStatuses.new()
## Position in definition.actions for the current turn.
var intent := 0
var intent_option := 0
var selected_turn := -1
var resolved_intent_turn := 0
var selected_effects: Array[EnemyActionEffect] = []
var resolved_effects: Dictionary[int, bool] = {}

var alive: bool:
	get: return hp > 0


func _init(enemy: EnemyDefinition, position: int) -> void:
	definition = enemy
	index = position
	hp = enemy.max_hp
	var problems := enemy.validate()
	if not problems.is_empty():
		push_error("Enemy '%s' is misconfigured: %s" % [enemy.title, "; ".join(problems)])


## Picks this turn's action. Re-entering preparation on the same turn selects
## the same action again rather than advancing.
func select_action(turn: int, rng: RandomNumberGenerator) -> void:
	if selected_turn == turn:
		return
	selected_turn = turn
	resolved_effects.clear()
	var count := definition.actions.size()
	intent = rng.randi_range(0, count - 1) if count > 1 else 0
	# The draw above still happens, so an opening move leaves later turns' rolls unchanged.
	if turn == 1 and definition.opening_action >= 0 and definition.opening_action < count:
		intent = definition.opening_action
	var slot := definition.actions[intent] if count > 0 else null
	var option_count := slot.options.size() if slot else 0
	intent_option = rng.randi_range(0, option_count - 1) if option_count > 1 else 0
	var move := definition.move_at(intent, intent_option)
	selected_effects = move.effects() if move else []


func action(effect_index: int = 0) -> int:
	return selected_effects[effect_index].action_type if not selected_effects.is_empty() else EnemyAction.Type.ATTACK


func base_amount(effect_index: int = 0) -> int:
	if selected_effects.is_empty():
		return 0
	var bonuses := definition.action_amount_bonuses
	var effect := selected_effects[effect_index]
	return maxi(0, definition.scaled_amount(effect.action_type, effect.amount) + (bonuses[intent] if intent < bonuses.size() else 0))


func hit_count(effect_index: int = 0) -> int:
	return selected_effects[effect_index].hits if not selected_effects.is_empty() else 1


func acts_in_preparation(effect_index: int = 0) -> bool:
	return action(effect_index) in [EnemyDefinition.Action.BLOCK, EnemyDefinition.Action.COUNTER, EnemyDefinition.Action.JAM]
