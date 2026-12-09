class_name BountyData
extends Resource

enum ContractType { REGULAR, ASSOCIATE, LIEUTENANT, BOSS }

@export var id: StringName
@export var enemy: EnemyDefinition
@export var difficulty: String
@export var grants_trinket := false
@export var contract_type := ContractType.REGULAR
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
