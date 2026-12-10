class_name HunterProfile
extends Resource

@export var unlocked_chapter_ids := PackedStringArray()
@export var completed_chapter_ids := PackedStringArray()
@export var total_attempts := 0
@export var total_victories := 0
## Times Chapter 6 (the last chapter) was completed: Campaign victories.
@export var campaign_victories := 0
## Hunt XP: permanent, shared by Campaign and Last Stand, never decreases.
@export var hunter_xp := 0
## Hunt Rank number (1-based). Derived from hunter_xp and never lowered.
@export var hunter_rank := 1
## Chapters whose one-time first-clear Hunt XP bonus has been paid.
@export var first_clear_bonus_chapter_ids := PackedStringArray()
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
## Last Stand runs ended by defeat (or replaced by a new run).
@export var last_stand_runs := 0
## Highest Last Stand cycle reached.
@export var last_stand_best_cycle := 0
## Statistics of the most recent finished Last Stand (JSON-safe).
@export var last_stand_last_run: Dictionary = {}
@export var unlock_flags := PackedStringArray()
