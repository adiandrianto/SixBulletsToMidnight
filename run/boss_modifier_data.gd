class_name BossModifierData
extends Resource

## A Gang Leader's advantage. Passive effects apply for the whole showdown;
## periodic ones fire every `interval` turns through the first living enemy.
## Jam and Counter fire at the start of the hunter's turn, before the volley;
## Poison, Heal and Burn fire after the enemies' own actions.
enum Effect { START_BLOCK, ATTACK_BONUS, POISON, HEAL, BURN, JAM, COUNTER }

@export var id: StringName
@export var title: String
@export_multiline var description: String
## Placeholder art: replace with a dedicated icon whenever you have one.
@export var icon: Texture2D
@export var effect: Effect
@export var amount: int
@export_range(1, 99) var interval := 3


func is_periodic() -> bool:
	return effect not in [Effect.START_BLOCK, Effect.ATTACK_BONUS]


## Jam and Counter act in the hunter's preparation, before shots are fired.
func acts_in_preparation() -> bool:
	return effect in [Effect.JAM, Effect.COUNTER]


func due(turn: int) -> bool:
	return is_periodic() and turn > 0 and turn % interval == 0


## The enemy action this modifier resembles, for presentation signals.
## Burn has no enemy action of its own and reports -1.
func as_action() -> int:
	match effect:
		Effect.POISON: return EnemyDefinition.Action.POISON
		Effect.HEAL: return EnemyDefinition.Action.HEAL
		Effect.JAM: return EnemyDefinition.Action.JAM
		Effect.COUNTER: return EnemyDefinition.Action.COUNTER
	return -1
