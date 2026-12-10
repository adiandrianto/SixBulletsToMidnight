class_name BulletDefinition
extends Resource

## Append categories to preserve serialized resource and save values.
enum Category { ATTACK, GUARD, RECOVERY, FOCUS, SPECIAL, WILD, MISFIRE, POISON, BURN, DISRUPTION }
enum Effect { DAMAGE, BLOCK, HEAL, TP, LUCKY, COUNTER, BURN, POISON, DOUBLE_HIT, CLEANSE, RANDOM_TP, INSURE, LOAD, COPY, JACKPOT, TRANSMUTE }
enum Rarity { COMMON, UNCOMMON, RARE }

@export var id: int
@export var title: String
@export var category: Category
@export var effect: Effect
@export var rarity: Rarity
## Base stack count for Burn and Poison.
@export var amount: int
@export var secondary: int
@export_multiline var description: String

@export var minimum_hunter_rank: HunterRankData
@export var requires_redesign := false
## Permanent unlock rule. Empty: legacy rule from minimum_hunter_rank and the starting pouch.
@export var unlock: UnlockRule

@export_group("Presentation")
## Seconds to hold after firing this round before moving to the next chamber.
## -1 uses the volley animation timing. 0 starts the next chamber move immediately.
@export_range(-1.0, 5.0, 0.01, "or_greater", "suffix:s") var next_shot_delay := -1.0

@export_group("Starting pouch")
@export var starting_loadout_eligible := true
## Leave at -1 to use the rarity cost (Common 1, Uncommon 2, Rare 3).
@export_range(-1, 10, 1, "or_greater") var loadout_cost := -1
## Most copies allowed in the starting pouch. Leave at -1 to use the rarity limit
## (Common 3, Uncommon 2, Rare 1). A type never drops below its default-pouch count.
@export_range(-1, 12, 1) var starting_copy_limit := -1

func replacement_cost() -> int:
	return loadout_cost if loadout_cost >= 0 else rarity + 1
