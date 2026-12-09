class_name EnemyActionSlot
extends Resource

## When this slot is selected, one of these moves is chosen with equal probability.
@export var options: Array[EnemyAction] = []

func _init(moves: Array[EnemyAction] = []) -> void:
	options.assign(moves)
