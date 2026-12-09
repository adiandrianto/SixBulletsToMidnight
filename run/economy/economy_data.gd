class_name EconomyData
extends Resource

## Run currency (Favors) and permanent currency (money). Every price and
## reward is a Vector2i: x = Favors, y = money. A transaction pays one of the
## two amounts in full; there is no split payment or conversion.
enum Currency { FAVORS, MONEY }

const LIEUTENANT := "Lieutenant"
const GANG_LEADER := "Gang Leader"
const SHOWDOWN_LIEUTENANT := "Showdown Lieutenant"

## Bounty rewards by difficulty or role. XP lives with CampaignManager.
@export var bounty_rewards: Dictionary[String, Vector2i] = {
	"Easy": Vector2i(3, 10),
	"Medium": Vector2i(5, 15),
	"Hard": Vector2i(7, 25),
	LIEUTENANT: Vector2i(6, 30),
	GANG_LEADER: Vector2i(0, 300),
	SHOWDOWN_LIEUTENANT: Vector2i(0, 150),
}
@export var ammunition_prices: Dictionary[BulletDefinition.Rarity, Vector2i] = {
	BulletDefinition.Rarity.COMMON: Vector2i(4, 40),
	BulletDefinition.Rarity.UNCOMMON: Vector2i(7, 75),
	BulletDefinition.Rarity.RARE: Vector2i(12, 125),
}
@export var removal_price := Vector2i(5, 50)
@export var trinket_price := Vector2i(12, 125)

@export_group("Expedition budget")
## Most savings a run may take along. No rank-based increases.
@export_range(0, 100000, 10, "or_greater", "suffix:$") var expedition_budget_cap := 100
## Allocation increment on the Hideout budget selector.
@export_range(1, 1000, 1, "suffix:$") var expedition_budget_step := 10

@export_group("After a bounty")
## Heal the hunter automatically after each regular bounty. Off: HP carries
## over and only the Doctor or items heal (the Medicine Flask still works).
@export var bounty_recovery_enabled := false
@export_range(0, 100, 1, "suffix:HP") var bounty_recovery_hp := 5

static func amount(price: Vector2i, currency: Currency) -> int:
	return price.x if currency == Currency.FAVORS else price.y

static func describe(price: Vector2i) -> String:
	return "%dF / $%d" % [price.x, price.y]

static func label(currency: Currency) -> String:
	return "Favors" if currency == Currency.FAVORS else "Money"

func reward_role(contract: BountyData, chapter: ChapterData, showdown_member := false) -> String:
	if showdown_member:
		return SHOWDOWN_LIEUTENANT
	if contract == chapter.gang_leader or contract.contract_type == BountyData.ContractType.BOSS:
		return GANG_LEADER
	if contract in chapter.lieutenant_pool or contract.contract_type == BountyData.ContractType.LIEUTENANT:
		return LIEUTENANT
	return contract.difficulty

func reward_for(contract: BountyData, chapter: ChapterData, showdown_member := false) -> Vector2i:
	return bounty_rewards.get(reward_role(contract, chapter, showdown_member), Vector2i.ZERO)
