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
	var count := definition.actions.size()
	intent = rng.randi_range(0, count - 1) if count > 1 else 0
	# The draw above still happens, so an opening move leaves later turns' rolls unchanged.
	if turn == 1 and definition.opening_action >= 0 and definition.opening_action < count:
		intent = definition.opening_action
	var slot := definition.actions[intent] if count > 0 else null
	var option_count := slot.options.size() if slot else 0
	intent_option = rng.randi_range(0, option_count - 1) if option_count > 1 else 0


func action() -> int:
	return definition.action_at(intent, intent_option)


func base_amount() -> int:
	return definition.amount_at(intent, intent_option)


func hit_count() -> int:
	return definition.hits_at(intent, intent_option)


func acts_in_preparation() -> bool:
	return action() in [EnemyDefinition.Action.BLOCK, EnemyDefinition.Action.COUNTER, EnemyDefinition.Action.JAM]
