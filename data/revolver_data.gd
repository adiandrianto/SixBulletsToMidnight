class_name RevolverData
extends Resource

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var icon: Texture2D = preload("uid://bfwyudgbnwiyw")  # res://ui/revolver_shoot.png
## Optional wheel face. Combat retains the original cylinder when unset.
@export var cylinder_art: Texture2D
@export_enum("Gunmetal", "Silver", "Black and gold") var finish := 0
@export var recoil_pixels := 11.0
@export var recoil_seconds := 0.22
@export var chamber_count := 6
@export var golden_indices := PackedInt32Array([0])
@export var golden_multiplier := 2.0
@export var max_tp := 5
@export var reserve_capacity := 3
@export var free_trick_each_turn: TrickDefinition
@export var minimum_rank: HunterRankData
@export var required_defeat: EnemyDefinition
## Permanent unlock rule. Empty: legacy rule from minimum_rank and required_defeat.
@export var unlock: UnlockRule

func requirement_text() -> String:
	var requirements := PackedStringArray()
	if minimum_rank:
		requirements.append("Reach %s rank" % minimum_rank.display_name)
	if required_defeat:
		requirements.append("Defeat %s" % required_defeat.title)
	return "Available from the start" if requirements.is_empty() else " and ".join(requirements)
