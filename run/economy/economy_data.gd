class_name EconomyData
extends Resource

@export var ammunition_prices: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 5,
	BulletDefinition.Rarity.UNCOMMON: 9,
	BulletDefinition.Rarity.RARE: 15,
}
@export var removal_price := 4
@export var trinket_price := 18

@export_group("After a bounty")
## Heal the hunter automatically after each regular bounty. Off: HP carries
## over and only the Doctor or items heal (the Medicine Flask still works).
@export var bounty_recovery_enabled := false
@export_range(0, 100, 1, "suffix:HP") var bounty_recovery_hp := 5
