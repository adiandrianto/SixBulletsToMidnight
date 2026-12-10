class_name HunterRankData
extends Resource

## One Hunt Rank. Ranks are prestige shared by Campaign and Last Stand: a rank
## never gates Campaign progression and never grants HP, damage or defense.
## Thresholds and order are configured in HuntProgressionData.

@export var id: StringName
@export var display_name: String
## Total Hunt XP needed to reach this rank.
@export_range(0, 10000, 1, "or_greater") var xp_threshold := 0
@export var icon: Texture2D = preload("uid://bgmk2r7sc31jg")  # res://ui/shield_icon.png
@export_multiline var description: String
## Earlier IDs of this rank, so older run checkpoints still resolve it.
@export var legacy_ids := PackedStringArray()

@export_range(0, 12) var pouch_replacements := 0
@export_range(0, 36) var pouch_budget := 0

func matches_id(value: StringName) -> bool:
	return value == id or String(value) in legacy_ids
