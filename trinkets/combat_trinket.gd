class_name CombatTrinket
extends PanelContainer

@onready var artwork: TextureRect = $Icon

func display(item: TrinketData) -> void:
	artwork.texture = item.icon if item else null
	tooltip_text = "%s · %s\n%s" % [item.title, BulletDefinition.Rarity.keys()[item.rarity].capitalize(), item.description] if item else "Empty Trinket slot"
