class_name HunterRankData
extends Resource

@export var id: StringName
@export var display_name: String
@export_range(0, 10000, 1, "or_greater") var xp_threshold := 0
@export var icon: Texture2D = preload("uid://bgmk2r7sc31jg")  # res://ui/shield_icon.png
@export_multiline var description: String

@export_range(0, 12) var pouch_replacements := 0
@export_range(0, 36) var pouch_budget := 0
