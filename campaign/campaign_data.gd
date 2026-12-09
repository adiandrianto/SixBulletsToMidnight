class_name CampaignData
extends Resource

const VERSION := 6

@export var checkpoint: Dictionary = {}

@export var save_version := VERSION
@export var unlocked_chapter_ids := PackedStringArray()
@export var completed_chapter_ids := PackedStringArray()
@export var selected_chapter_id: StringName
@export var total_attempts := 0
@export var total_victories := 0
@export var hunter_xp := 0
@export var hunter_rank := 1
# Permanent money; survives victory, defeat and restart. Added in version 3.
@export var money := 0
# Expedition ledger (version 4). Cash withdrawn from savings for the run with
# id expedition_id; 0 means no expedition holds funds. Settling returns
# expedition_cash to money and clears the id, in one save.
@export var expedition_cash := 0
@export var expedition_id := 0
# Last expedition id issued, so a settled id is never reused.
@export var expedition_serial := 0
@export var unlocked_ammunition_ids := PackedStringArray()
@export var unlocked_trinket_ids := PackedStringArray()
@export var unlocked_revolver_ids := PackedStringArray()
@export var unlocked_trick_ids := PackedStringArray()
## Combo IDs first activated in a battle or the practice tutorial.
@export var discovered_combo_ids := PackedStringArray()
# Loadout slot to ordered item IDs. Repeated ammunition IDs are allowed.
@export var starting_loadout: Dictionary[String, PackedStringArray] = {}
@export var mastery_progress: Dictionary[String, int] = {}
@export var completed_onboarding_milestones := PackedStringArray()
