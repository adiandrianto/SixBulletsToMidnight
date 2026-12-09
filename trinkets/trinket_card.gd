class_name TrinketCard
extends Button

@onready var detail: Label = $Detail

func display(item: TrinketData, caption: String, price := Vector2i(-1, -1)) -> void:
	text = caption
	$ActionRow.visible = price.x >= 0 and price.y >= 0
	alignment = HORIZONTAL_ALIGNMENT_LEFT if $ActionRow.visible else HORIZONTAL_ALIGNMENT_CENTER
	if $ActionRow.visible:
		%FavorLabel.text = str(price.x)
		%MoneyLabel.text = str(price.y)
	icon = item.icon if item else null
	tooltip_text = "%s · %s\n%s" % [item.title, BulletDefinition.Rarity.keys()[item.rarity].capitalize(), item.description] if item else "Empty Trinket slot"
	if is_node_ready():
		detail.text = tooltip_text

func _ready() -> void:
	detail.text = tooltip_text
	focus_entered.connect(func() -> void:
		detail.reset_size()
		detail.global_position = (global_position + Vector2(0, size.y)).clamp(Vector2.ZERO, (get_viewport_rect().size - detail.size).max(Vector2.ZERO))
		detail.show())
	focus_exited.connect(detail.hide)
