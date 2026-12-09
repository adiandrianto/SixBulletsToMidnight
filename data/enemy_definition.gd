class_name EnemyDefinition
extends Resource

## JAM marks random loaded chambers at the start of the player's turn; their
## rounds remain beneath the jam (amount = chambers). Append new actions at the end:
## resources store these as numbers.
enum Action { ATTACK, BLOCK, POISON, HEAL, COUNTER, JAM }
@export var title: String
@export var max_hp: int
@export var bounty: int
## Attack	0	Damage per hit
## BLOCK	1	Block gained
## POISON	2	Poison applied
## HEAL	3	HP recovered
## COUNTER	4
## JAM	5	Chambers jammed
@export var actions: Array[int]
@export var amounts: Array[int]
## How many times
@export var hits: Array[int]
@export var low_health_attack_bonus: int
@export var counter_block: int
@export var portrait: Texture2D = preload("uid://kf1s42trfo17")  # res://ui/portrait_siluet.png
## Combat poses. Leave empty to use the shared combat art.
@export_group("Combat poses")
@export var pose_idle: Texture2D
@export var pose_hurt: Texture2D
@export var pose_attack: Texture2D
@export_group("")

@export_group("Phases")
## When this enemy falls it rises again as this definition, at full HP.
## Chain definitions for a boss with several phases.
@export var next_phase: EnemyDefinition
## Combat log line when this definition takes over as a new phase.
@export var phase_line: String
@export_group("")

## Set on runtime variants (e.g. a Veteran lieutenant) built from a base resource.
var base_definition: EnemyDefinition

func get_id() -> StringName:
	if base_definition:
		return base_definition.get_id()
	return resource_path.get_file().get_basename()

func acts_in_preparation(intent: int) -> bool:
	return action_at(intent) in [Action.BLOCK, Action.COUNTER, Action.JAM]


## The action list is read by index everywhere; out-of-range slots fall back to
## a harmless value instead of crashing mid-fight. validate() reports them.
func action_at(intent: int) -> int:
	return actions[intent] if intent >= 0 and intent < actions.size() else Action.ATTACK


func amount_at(intent: int) -> int:
	return amounts[intent] if intent >= 0 and intent < amounts.size() else 0


func hits_at(intent: int) -> int:
	return hits[intent] if intent >= 0 and intent < hits.size() else 1


## Problems that would break combat. Empty when the definition is usable.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if actions.is_empty():
		problems.append("no actions")
	if amounts.size() != actions.size():
		problems.append("%d amounts for %d actions" % [amounts.size(), actions.size()])
	if hits.size() != actions.size():
		problems.append("%d hit counts for %d actions" % [hits.size(), actions.size()])
	for action in actions:
		if action < 0 or action >= Action.size():
			problems.append("unknown action %d" % action)
	for count in hits:
		if count < 1:
			problems.append("hit count %d below 1" % count)
	if max_hp <= 0:
		problems.append("max_hp %d" % max_hp)
	var phase := next_phase
	for i in 8:
		if phase == null:
			break
		if phase == self:
			problems.append("phase chain loops back to itself")
			break
		phase = phase.next_phase
	return problems
