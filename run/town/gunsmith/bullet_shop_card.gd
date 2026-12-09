class_name BulletShopCard
extends BulletCard

var offer: AmmunitionOffer

func display(item: AmmunitionOffer) -> void:
	offer = item
	# The transaction plays its own sound (see RunManager.sound).
	set_meta(&"sfx", &"")
	setup(item.bullet)

func refresh(available: bool) -> void:
	%FavorLabel.text = str(offer.price[0])
	%MoneyLabel.text = str(offer.price[1])
	set_context("· Sold" if offer.sold else "")
	set_action("SOLD" if offer.sold else "BUY", "" if offer.sold else EconomyData.describe(offer.price))
	disabled = not available
