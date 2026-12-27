class_name EnemyDefinition
extends Resource

## JAM marks random loaded chambers at the start of the player's turn; their
## rounds remain beneath the jam (amount = chambers). Append new actions at the end:
## resources store these as numbers.
const Action = EnemyAction.Type
enum Tier { NORMAL, ELITE, BOSS }
@export var tier := Tier.NORMAL
## Regular bounty victories in this chapter needed to hunt this Elite.
@export_range(0, 100, 1, "or_greater") var required_bounty_wins := 1
@export var title: String
## Brief bounty card hint for loadout planning. Reuse wording for matching fighting styles.
@export_multiline var description: String
@export var max_hp: int
@export var bounty: int
## Picks one slot each turn. The slot chooses one action with all its effects.
@export var actions: Array[EnemyActionSlot] = []
## Slot this enemy always opens with on turn 1 (an intro move, such as
## Snakebite's Poison). -1 picks turn 1 at random like every other turn.
@export var opening_action := -1
## Plays the slots in order and repeats, instead of picking one at random, so
## the player can learn and plan around the pattern. Rising into a phase never
## uses up its first slot: put a Block, Counter or Jam there and the turn of the
## change is a breather.
@export var fixed_order := false
## Runtime Veteran bonuses by slot; shared EnemyAction resources stay reusable.
var action_amount_bonuses: Array[int] = []
## Raises this enemy's Attack and Counter values by this percent, rounded
## (e.g. 12 turns Attack 9 into 10). Lets later chapters hit harder while the
## shared EnemyAction resources stay unchanged.
@export_range(0, 100, 1, "or_greater") var damage_bonus_percent := 0
@export var low_health_attack_bonus: int
@export var counter_block: int
@export var portrait: Texture2D = preload("uid://drg1mkpdwkm52")  # res://assets/icons/bounty_portrait_01.png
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

func move_at(slot: int, option: int = 0) -> EnemyAction:
	if slot < 0 or slot >= actions.size() or not actions[slot]:
		return null
	var options := actions[slot].options
	return options[option] if option >= 0 and option < options.size() else null


func action_at(slot: int, option: int = 0) -> int:
	var move := move_at(slot, option)
	return move.action_type if move else Action.ATTACK


func amount_at(slot: int, option: int = 0) -> int:
	var move := move_at(slot, option)
	if not move:
		return 0
	var bonus := action_amount_bonuses[slot] if slot < action_amount_bonuses.size() else 0
	return maxi(0, scaled_amount(move.action_type, move.amount) + bonus)

## A move's amount with damage_bonus_percent applied (Attack and Counter only).
func scaled_amount(action_type: int, amount: int) -> int:
	if damage_bonus_percent <= 0 or action_type not in [Action.ATTACK, Action.COUNTER]:
		return amount
	return roundi(amount * (1.0 + damage_bonus_percent / 100.0))


func hits_at(slot: int, option: int = 0) -> int:
	var move := move_at(slot, option)
	return move.hits if move else 1


## Problems that would break combat. Empty when the definition is usable.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if actions.is_empty():
		problems.append("no actions")
	for i in actions.size():
		var slot := actions[i]
		if not slot or slot.options.is_empty():
			problems.append("empty action slot %d" % i)
			continue
		for j in slot.options.size():
			var move := slot.options[j]
			if not move:
				problems.append("invalid action in slot %d option %d" % [i, j])
				continue
			for effect in move.effects():
				if not effect or effect.hits < 1 or effect.amount < 0 or effect.action_type not in Action.values():
					problems.append("invalid effect in slot %d option %d" % [i, j])
	if opening_action >= actions.size():
		problems.append("opening_action %d has no slot" % opening_action)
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
