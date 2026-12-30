class_name TrickDefinition
extends Resource

## Append new kinds at the end: resources store these as numbers.
enum Kind { SWITCHEROO, QUICK_LOAD, EJECT, CHAMBER_REROLL, SPEED_LOADER, FAN_THE_HAMMER, WILD_CARD, STEADY_HAND, GREASE, REVERSE_SPIN, LUCK_OF_THE_DRAW }

@export var kind: Kind
@export var title: String
@export_multiline var description: String
@export_range(0, 10) var cost: int = 1


@export var minimum_hunter_rank: HunterRankData = preload("uid://dtpkpr0mb1w3v")  # res://campaign/ranks/drifter.tres
## Permanent unlock rule. Empty: legacy rule from the starting Tricks and minimum_hunter_rank.
@export var unlock: UnlockRule
@export var icon: CompressedTexture2D
@export var hovered_icon: CompressedTexture2D
@export_enum("Two chambers", "Reserve then chamber", "One chamber", "Immediate") var targeting_mode: int

func get_id() -> StringName:
	return resource_path.get_file().get_basename()
