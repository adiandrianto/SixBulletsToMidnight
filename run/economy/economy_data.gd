class_name EconomyData
extends Resource

@export var ammunition_prices: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 70,
	BulletDefinition.Rarity.UNCOMMON: 150,
	BulletDefinition.Rarity.RARE: 250,
}
@export var removal_price := 40
## Gunsmith trinket price by the trinket's rarity.
@export var trinket_prices: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 250,
	BulletDefinition.Rarity.UNCOMMON: 350,
	BulletDefinition.Rarity.RARE: 450,
}

## Engraving at the Gunsmith: +1 to one round's value (RunData.MAX_ENGRAVING per round).
@export_range(0, 2000, 1, "or_greater") var engraving_price := 450

## Price of a trinket at the Gunsmith (0 for none).
func price_of_trinket(trinket: TrinketData) -> int:
	return trinket_prices.get(trinket.rarity, trinket_prices[BulletDefinition.Rarity.UNCOMMON]) if trinket else 0

@export_group("Retry help")
## Defeats in one chapter before the Doctor helps on the next retry (0 = never).
@export_range(0, 20, 1, "or_greater") var retry_help_deaths := 3
## Extra Max HP (and as much HP) the Doctor gives, for that chapter only.
@export_range(0, 50, 1, "suffix:HP") var retry_help_max_hp := 5
## Times the help can come in one chapter: again after every retry_help_deaths
## further defeats, adding up.
@export_range(1, 10) var retry_help_times := 3

@export_group("After a bounty")
## Heal the hunter automatically after each regular bounty. Off: HP carries
## over and only the Doctor or items heal (the Medicine Flask still works).
@export var bounty_recovery_enabled := false
@export_range(0, 100, 1, "suffix:HP") var bounty_recovery_hp := 5
