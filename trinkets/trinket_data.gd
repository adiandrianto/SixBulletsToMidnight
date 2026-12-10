class_name TrinketData
extends Resource

enum Limit { UNLIMITED, COMBAT, TURN }
@export var id: StringName
@export var title: String
@export_multiline var description: String
@export var icon: Texture2D = preload("uid://bgmk2r7sc31jg")  # res://ui/shield_icon.png
@export var rarity := BulletDefinition.Rarity.UNCOMMON
@export var price := 125
@export var amount := 1
@export var limit := Limit.UNLIMITED

@export var requires_redesign := false
## Permanent unlock rule. Empty: unlocked by default.
@export var unlock: UnlockRule
