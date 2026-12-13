class_name EnemyAction
extends EnemyActionEffect

## These effects accompany the primary effect whenever the slot chooses this action.
@export var additional_effects: Array[EnemyActionEffect] = []

func effects() -> Array[EnemyActionEffect]:
	var result: Array[EnemyActionEffect] = [self]
	result.append_array(additional_effects)
	return result
