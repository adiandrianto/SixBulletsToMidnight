class_name BountyData
extends Resource

enum ContractType { REGULAR = 0, LIEUTENANT = 2, BOSS = 3 }

@export var id: StringName
@export var enemy: EnemyDefinition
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
@export var fighting_style: String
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
	get: return enemy.title

func awards_ammunition() -> bool:
	return contract_type == ContractType.REGULAR or (contract_type == ContractType.LIEUTENANT and (not reward_profile or reward_profile.lieutenant_ammunition))

func awards_trinket() -> bool:
	return contract_type == ContractType.LIEUTENANT and reward_profile and reward_profile.lieutenant_trinket
