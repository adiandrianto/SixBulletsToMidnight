class_name StatusFeedback
extends Resource

## Feedback for one status (Poison, Burn) on any combatant: a larger burst when
## the status is applied and a smaller burst each time it ticks.

@export var color := Color.WHITE
## Cue played when the status is applied or ticks.
@export var apply_sound: StringName
@export_group("Application")
@export var apply_particles: PixelParticleSpec
## Screen-edge pulse when the hunter receives the status; 0 disables it.
@export_range(0.0, 1.0, 0.05) var player_edge_pulse := 0.3
@export_group("Tick")
@export var tick_particles: PixelParticleSpec
