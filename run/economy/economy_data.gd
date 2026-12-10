class_name EconomyData
extends Resource

@export var bounty_rewards: Dictionary[String, int] = {
	"Easy": 3, "Medium": 5, "Hard": 7, "Lieutenant": 6, "Gang Leader": 300,
}
@export var ammunition_prices: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 4,
	BulletDefinition.Rarity.UNCOMMON: 7,
	BulletDefinition.Rarity.RARE: 12,
}
@export var removal_price := 5
@export var trinket_price := 12

@export_group("After a bounty")
## Heal the hunter automatically after each regular bounty. Off: HP carries
## over and only the Doctor or items heal (the Medicine Flask still works).
@export var bounty_recovery_enabled := false
@export_range(0, 100, 1, "suffix:HP") var bounty_recovery_hp := 5

func reward_for(contract: BountyData, chapter: ChapterData) -> int:
	var role := contract.difficulty
	if contract == chapter.gang_leader or contract.contract_type == BountyData.ContractType.BOSS:
		role = "Gang Leader"
	elif contract in chapter.lieutenant_pool or contract.contract_type == BountyData.ContractType.LIEUTENANT:
		role = "Lieutenant"
	return maxi(0, bounty_rewards.get(role, 0))
