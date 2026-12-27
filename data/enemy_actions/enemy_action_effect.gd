class_name EnemyActionEffect
extends Resource

# New types go at the end: saved resources store the number.
enum Type { ATTACK, BLOCK, POISON, HEAL, COUNTER, JAM, BURN }

@export var action_type := Type.ATTACK
## Attack damage per hit, Block gained, Poison stacks, HP restored,
## Counter damage, chambers jammed, or Burn stacks, according to the action type.
@export_range(0, 100, 1, "or_greater") var amount := 0
@export_range(1, 20, 1, "or_greater") var hits := 1
## Attack only: this enemy heals by the HP each hit takes. Block denies it.
@export var drain := false
## Attack only: every combo landed on this enemy this turn lowers each hit by
## this much (0 = combos don't affect it).
@export_range(0, 50, 1, "or_greater") var combo_weakens := 0
