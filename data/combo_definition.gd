class_name ComboDefinition
extends Resource

enum MatchMode { ORDERED, RAW_ORDERED, SAME_CATEGORY, ONE_PAIR, DISTINCT }
## Keep serialized reward values stable. 7 was Repeat Effect and 9 was Blood Money.
enum Reward {
	FINAL_DAMAGE, ## Deal Amount percent of the final shot's direct damage before block. Zero means 100%.
	DAMAGE, ## Deal Amount as flat bonus damage.
	BLOCK, ## Gain Amount block.
	HEAL, ## Restore up to Amount HP.
	TP, ## Gain up to Amount TP.
	CLEANSE, ## Restore up to Amount HP and clear the hunter's Poison and Burn.
	FREE_TRICK, ## Make the hunter's next Trick free.
	REPEAT_STATUS = 8, ## Deal Amount damage and repeat the previous matching shot's supported statuses.
	PERCENTAGE_REPEAT = 10, ## Repeat Amount percent of the final shot's damage, block, healing, and supported statuses.
	POISON = 11, ## Apply Amount Poison to the current enemy.
	BURN = 12, ## Apply Amount Burn to the current enemy.
	COUNTER = 13, ## Add Amount to the next retaliation this turn.
}

enum PatternSlot {
	ATTACK = BulletDefinition.Category.ATTACK,
	GUARD = BulletDefinition.Category.GUARD,
	RECOVERY = BulletDefinition.Category.RECOVERY,
	FOCUS = BulletDefinition.Category.FOCUS,
	SPECIAL = BulletDefinition.Category.SPECIAL,
	WILD = BulletDefinition.Category.WILD,
	EMPTY = BulletDefinition.Category.MISFIRE,
	POISON = BulletDefinition.Category.POISON,
	BURN = BulletDefinition.Category.BURN,
	DISRUPTION = BulletDefinition.Category.DISRUPTION,
}

@export var id: StringName
@export var title: String
## Shot order for Ordered combos. A Wild shot counts toward any non-E slot in every mode
## (Raw Ordered now behaves like Ordered and is kept for older resources).
## E matches only a real empty chamber. Empty chambers occupy a shot in every
## pattern; a jam breaks the sequence without occupying a slot.
@export var pattern: Array[PatternSlot]
@export var match_mode: MatchMode
@export var priority: int
## [b]Final Damage[/b] adds a percentage of the final shot's direct damage before block. Zero means 100%.[br]
## [b]Damage[/b] deals flat bonus damage.[br]
## [b]Block[/b] grants block. [b]Heal[/b] restores HP. [b]TP[/b] grants TP.[br]
## [b]Cleanse[/b] restores HP and clears the hunter's Poison and Burn.[br]
## [b]Free Trick[/b] makes the next Trick free.[br]
## [b]Repeat Status[/b] deals flat damage and reapplies supported statuses from the previous matching shot.[br]
## [b]Percentage Repeat[/b] repeats a percentage of the final shot's damage, block, healing, and supported statuses.[br]
## [b]Poison[/b] applies stacks that ignore Block and lose one stack per tick.[br]
## [b]Burn[/b] applies stacks that consume Block first and halve each tick, rounded down.
@export var reward: Reward
## Percentage for Final Damage and Percentage Repeat. Flat quantity for the other rewards that use Amount.
@export var amount: int
@export var bonus_block: int
@export var bonus_tp: int
# Legacy resource field. Duel keeps history through activations and clears it at turn end.
@export var consume_history := true
@export var description: String

func get_id() -> StringName:
	return id
