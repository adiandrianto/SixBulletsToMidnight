class_name BountyData
extends Resource

enum ContractType { REGULAR = 0, LIEUTENANT = 2, BOSS = 3 }

@export var id: StringName
@export var enemy: EnemyDefinition
## Enemies fought alongside the main enemy, in order (a twin, a boss's
## bodyguards). An encounter holds at most three enemies.
@export var escorts: Array[EnemyDefinition] = []
## Name shown for the whole group (e.g. "Silver Tongue & Quicksilver").
## Empty uses the main enemy's title.
@export var group_name := ""
@export var difficulty: String
## Retained for legacy resources. Lieutenant loot is configured on the reward profile.
@export_storage var grants_trinket := false
# Legacy contracts can still deserialize their numeric role. An assigned enemy
# always supplies the gameplay tier.
var contract_type := ContractType.REGULAR:
	get:
		if enemy:
			match enemy.tier:
				EnemyDefinition.Tier.ELITE: return ContractType.LIEUTENANT
				EnemyDefinition.Tier.BOSS: return ContractType.BOSS
				_: return ContractType.REGULAR
		return contract_type
	set(value):
		contract_type = ContractType.REGULAR if int(value) == 1 else value
@export var reward_profile: RewardProfile = preload("uid://c0w6legynksv8")  # res://run/rewards/balanced.tres
## Earliest stage where the bounty can appear
@export var first_stage := 1
## Latest stage where the bounty can appear
@export var last_stage := 0
@export var selection_weight := 1.0

@export_group("Lieutenant")
## Relative lieutenant threat. The lower-threat lieutenant takes the first
## lieutenant hunt; ties are broken by the run seed.
@export_range(0, 100, 1, "or_greater") var threat_rating := 0
## Added to the enemy's action amounts, slot by slot, when this lieutenant is
## fielded as a Veteran. Empty or zero slots keep the base amounts.
@export var veteran_amount_bonus: Array[int] = []

var display_name: String:
	get: return group_name if not group_name.is_empty() else enemy.title

## Main enemy first, then escorts, capped at the three-enemy limit.
func group(main: EnemyDefinition = null) -> Array[EnemyDefinition]:
	var members: Array[EnemyDefinition] = [main if main else enemy]
	for escort in escorts:
		if escort and members.size() < 3:
			members.append(escort)
	return members

func awards_ammunition() -> bool:
	return contract_type == ContractType.REGULAR or (contract_type == ContractType.LIEUTENANT and (not reward_profile or reward_profile.lieutenant_ammunition))

func awards_trinket() -> bool:
	return contract_type == ContractType.LIEUTENANT and reward_profile and reward_profile.lieutenant_trinket
