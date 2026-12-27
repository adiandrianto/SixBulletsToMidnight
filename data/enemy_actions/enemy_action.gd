class_name EnemyAction
extends EnemyActionEffect

## Name shown instead of the action type, for a signature move such as Midnight.
## On an enemy with fixed_order the HUD counts down to a named move.
@export var title := ""
## These effects accompany the primary effect whenever the slot chooses this action.
@export var additional_effects: Array[EnemyActionEffect] = []

func effects() -> Array[EnemyActionEffect]:
	var result: Array[EnemyActionEffect] = [self]
	result.append_array(additional_effects)
	return result
