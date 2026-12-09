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
## Turn-based action counter; intent = action_index % action count.
var action_index := 0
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
func select_action(turn: int) -> void:
	action_index = turn - 1
	var count := definition.actions.size()
	intent = action_index % count if count > 0 else 0


func action() -> int:
	return definition.action_at(intent)


func base_amount() -> int:
	return definition.amount_at(intent)


func hit_count() -> int:
	return definition.hits_at(intent)


func acts_in_preparation() -> bool:
	return definition.acts_in_preparation(intent)
