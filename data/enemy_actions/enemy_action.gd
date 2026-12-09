class_name EnemyAction
extends Resource

enum Type { ATTACK, BLOCK, POISON, HEAL, COUNTER, JAM }

@export var action_type := Type.ATTACK
## Attack damage per hit, Block gained, Poison stacks, HP restored,
## Counter damage, or chambers jammed, according to the action type.
@export_range(0, 100, 1, "or_greater") var amount := 0
@export_range(1, 20, 1, "or_greater") var hits := 1
