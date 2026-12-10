class_name HunterProfile
extends Resource

@export var unlocked_chapter_ids := PackedStringArray()
@export var completed_chapter_ids := PackedStringArray()
@export var total_attempts := 0
@export var total_victories := 0
@export var hunter_xp := 0
@export var hunter_rank := 1
@export var unlocked_ammunition_ids := PackedStringArray()
@export var unlocked_trinket_ids := PackedStringArray()
@export var unlocked_revolver_ids := PackedStringArray()
@export var unlocked_trick_ids := PackedStringArray()
## Combo IDs first activated in a battle or the practice tutorial.
@export var discovered_combo_ids := PackedStringArray()
@export var mastery_progress: Dictionary[String, int] = {}
@export var completed_onboarding_milestones := PackedStringArray()
@export var highest_completed_chapter := 0
## Personal best is the number of encounters completed in a single Last Stand.
@export var last_stand_personal_best := 0
@export var unlock_flags := PackedStringArray()
