class_name CombatCueSet
extends Resource

## Feedback for what a fired round did for the hunter, and for any status a
## combatant gains. Values only; CombatCueFeedback presents them.
@export var guard: CombatCue
@export var heal: CombatCue
@export var focus: CombatCue
@export var status: CombatCue

@export_group("Hunter hurt")
## Played once per encounter when the hunter's HP first drops to or below
## hurt_ratio of max HP. Leave text_format empty for sound only.
@export var hurt: CombatCue
@export_range(0.0, 1.0, 0.05) var hurt_ratio := 0.5
## Played once per encounter at or below critical_ratio. When one hit crosses
## both thresholds, only this cue plays.
@export var hurt_critical: CombatCue
@export_range(0.0, 1.0, 0.05) var critical_ratio := 0.2

@export_group("Enemy defeated")
## Presented when any enemy falls.
@export var enemy_death: CombatCue
@export_group("")
## Status label per DuelStatuses field. Fields not listed get no feedback.
@export var status_names: Dictionary[StringName, String] = {
	&"burn": "Burn", &"poison": "Poison", &"counter": "Counter",
	&"loaded": "Loaded", &"free_trick": "Free Trick",
}
