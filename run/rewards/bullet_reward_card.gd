class_name BulletRewardCard
extends BulletCard

## Rounds whose effect the big value alone doesn't explain get their card text.
const EXPLAINED := [BulletDefinition.Effect.COPY, BulletDefinition.Effect.LOAD, BulletDefinition.Effect.TRANSMUTE,
	BulletDefinition.Effect.COUNTER, BulletDefinition.Effect.CLEANSE, BulletDefinition.Effect.BURN, BulletDefinition.Effect.POISON]

@onready var description_label: Label = %Description

func _ready() -> void:
	# The shared card keeps its rarity beside the name. Rewards show three narrow
	# cards in a row, so it goes under the name, which then fits in full.
	var header := %NameLabel.get_parent()
	var heading := VBoxContainer.new()
	heading.name = "Heading"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override(&"separation", 0)
	header.add_child(heading)
	for part: Control in [%NameLabel, %RarityBadge]:
		part.reparent(heading, false)
	%RarityBadge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	super()
	# Keep the rarity border visible when the reward screen focuses the first card.
	hit_area.add_theme_stylebox_override(&"focus", hit_area.get_theme_stylebox(&"hover"))

func display(definition: BulletDefinition) -> void:
	setup(definition)

func refresh_card() -> void:
	super()
	if not is_node_ready():
		return
	description_label.visible = bullet != null and (bullet.effect in EXPLAINED or bullet.category == BulletDefinition.Category.WILD)
	if bullet:
		description_label.text = bullet.description.strip_edges()
