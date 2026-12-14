class_name EconomyData
extends Resource

@export var ammunition_prices: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 7,
	BulletDefinition.Rarity.UNCOMMON: 15,
	BulletDefinition.Rarity.RARE: 25,
}
@export var removal_price := 4
## Gunsmith trinket price by the trinket's rarity.
@export var trinket_prices: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 25,
	BulletDefinition.Rarity.UNCOMMON: 35,
	BulletDefinition.Rarity.RARE: 45,
}

## Price of a trinket at the Gunsmith (0 for none).
func price_of_trinket(trinket: TrinketData) -> int:
	return trinket_prices.get(trinket.rarity, trinket_prices[BulletDefinition.Rarity.UNCOMMON]) if trinket else 0

@export_group("After a bounty")
## Heal the hunter automatically after each regular bounty. Off: HP carries
## over and only the Doctor or items heal (the Medicine Flask still works).
@export var bounty_recovery_enabled := false
@export_range(0, 100, 1, "suffix:HP") var bounty_recovery_hp := 5
