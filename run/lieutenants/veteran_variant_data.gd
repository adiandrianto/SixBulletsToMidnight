class_name VeteranVariantData
extends Resource

## The Veteran variant fielded by a chapter's last lieutenant in its own
## dedicated hunt. Showdowns always field lieutenants at base stats, so an early
## Gang Showdown is never made harder by this variant.
##
## Per-lieutenant ability tuning lives on each lieutenant contract
## (BountyData.veteran_amount_bonus); this resource holds the shared rules.

@export var title_prefix := "Veteran"
## Extra maximum HP, as a percentage of the lieutenant's base maximum HP.
@export_range(0, 500, 1, "suffix:%") var max_hp_bonus_percent := 25
## x = Favors, y = permanent money. Replaces the standard lieutenant payout.
@export var reward := Vector2i(8, 50)
## Replaces CampaignManager.lieutenant_xp for the Veteran hunt.
@export_range(0, 1000, 1, "or_greater") var xp := 75
## Difficulty labels in ascending order; the Veteran shows its base label
## raised by difficulty_step, capped at the last tier.
@export var difficulty_tiers := PackedStringArray(["Easy", "Medium", "Hard"])
@export_range(0, 5, 1) var difficulty_step := 1

func max_hp_for(base: int) -> int:
	return roundi(base * (100 + max_hp_bonus_percent) / 100.0)

## A new EnemyDefinition with the Veteran HP and the contract's configured
## action amount bonuses. The base resource is never modified.
func build_enemy(contract: BountyData) -> EnemyDefinition:
	var base := contract.enemy
	var veteran := base.duplicate(true) as EnemyDefinition
	veteran.base_definition = base
	veteran.title = "%s %s" % [title_prefix, base.title] if not title_prefix.is_empty() else base.title
	veteran.max_hp = max_hp_for(base.max_hp)
	for slot in mini(contract.veteran_amount_bonus.size(), veteran.amounts.size()):
		veteran.amounts[slot] = maxi(0, veteran.amounts[slot] + contract.veteran_amount_bonus[slot])
	return veteran

func difficulty_for(contract: BountyData) -> String:
	var tier := difficulty_tiers.find(contract.difficulty)
	if tier < 0 or difficulty_tiers.is_empty():
		return contract.difficulty
	return difficulty_tiers[mini(tier + difficulty_step, difficulty_tiers.size() - 1)]

## Short player-facing summary of what the Veteran changes.
func describe(contract: BountyData) -> String:
	var parts := PackedStringArray(["HP %d→%d" % [contract.enemy.max_hp, max_hp_for(contract.enemy.max_hp)]])
	var enemy := contract.enemy
	for slot in mini(contract.veteran_amount_bonus.size(), enemy.amounts.size()):
		var bonus := contract.veteran_amount_bonus[slot]
		if bonus != 0 and slot < enemy.actions.size():
			var action: String = EnemyDefinition.Action.keys()[enemy.actions[slot]].capitalize()
			parts.append("%s %d→%d" % [action, enemy.amounts[slot], maxi(0, enemy.amounts[slot] + bonus)])
	return "%s · %s" % [title_prefix, ", ".join(parts)]
