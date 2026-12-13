class_name EnemyActionSlot
extends Resource

## One move is chosen with equal probability. All its effects are used.
@export var options: Array[EnemyAction] = []

func _init(moves: Array[EnemyAction] = []) -> void:
	options.assign(moves)
