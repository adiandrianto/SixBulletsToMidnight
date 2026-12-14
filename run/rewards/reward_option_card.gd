class_name RewardOptionCard
extends PanelContainer
## A non-round card on the reward screen: Engraving, Heal or Trinket. Each kind
## is its own scene (engraving_reward_card.tscn, heal_reward_card.tscn,
## trinket_reward_card.tscn) so the layout can be edited freely; the text and
## colours below are set per scene in the inspector. display() fills in what
## changes per reward (the heal amount, the trinket).
##
## Clicks go through %HitArea, like BulletCard, so the card acts as a button.

signal pressed

@export var title := "Reward"
@export var badge := ""
## Big number or short value, e.g. "+1" or "+4 HP". Empty hides it.
@export var amount_text := ""
@export var effect_text := ""
@export_multiline var description := ""
@export var icon: Texture2D
## Card border and badge colour.
@export var accent := Color(0.85, 0.68, 0.37)
@export var action := "TAKE"

var choice: RewardChoice

@onready var hit_area: Button = %HitArea

func _ready() -> void:
	hit_area.pressed.connect(pressed.emit)
	hit_area.button_down.connect(func() -> void:
		if has_meta(&"sfx"):
			hit_area.set_meta(&"sfx", get_meta(&"sfx")))
	focus_entered.connect(func() -> void:
		if is_inside_tree() and has_focus():
			hit_area.grab_focus(), CONNECT_DEFERRED)
	refresh()

func display(reward: RewardChoice) -> void:
	choice = reward
	match reward.kind:
		RewardChoice.Kind.HEAL:
			amount_text = "+%d" % reward.amount
		RewardChoice.Kind.TRINKET:
			if reward.trinket:
				title = reward.trinket.title
				description = reward.trinket.description
				icon = reward.trinket.icon
				badge = BulletDefinition.Rarity.keys()[reward.trinket.rarity]
	refresh()

func refresh() -> void:
	if not is_node_ready():
		return
	%NameLabel.text = title
	%RarityLabel.text = badge.to_upper()
	%RarityBadge.visible = not badge.is_empty()
	%Amount.text = amount_text
	%Amount.visible = not amount_text.is_empty()
	%Effect.text = effect_text
	%Description.text = description
	%Icon.texture = icon
	%ActionLabel.text = action
	tooltip_text = "%s\n%s" % [title, description]
	hit_area.tooltip_text = tooltip_text
	var frame := (get_theme_stylebox(&"panel", &"Bullet") as StyleBoxFlat).duplicate() as StyleBoxFlat
	frame.border_color = accent
	add_theme_stylebox_override(&"panel", frame)
	var badge_box := (%RarityBadge.get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	badge_box.bg_color = accent
	%RarityBadge.add_theme_stylebox_override(&"panel", badge_box)
	%RarityLabel.add_theme_color_override(&"font_color", BulletCard.BADGE_TEXT)
