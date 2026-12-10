class_name LastStandState
extends Resource

@export var encounters_completed := 0
## Victories already paid Hunt XP; never exceeds encounters_completed.
@export var xp_encounters := 0
## Hunt XP earned in this Last Stand, for its summary. The profile holds the total.
@export var hunt_xp_earned := 0
@export var difficulty := 1
@export var money := 0
@export var max_hp := 25
@export var hp := 25
@export var pouch := PackedStringArray()
@export var owned_trinkets := PackedStringArray()
@export var equipped_trinkets := PackedStringArray()
@export var revolver := ""
@export var tricks := PackedStringArray()
## Encounter data and statistics use JSON-safe values and stable content IDs.
@export var current_encounter: Dictionary = {}
@export var statistics: Dictionary = {}
