class_name AmmoFeedbackProfile
extends Resource

## How one ammunition category looks and sounds when a round of it fires.
## Presentation only; AmmoFeedback reads these values and never changes combat.

## Where particles meant for the hunter gather.
enum PlayerAnchor { NONE, HEALTH, BLOCK, TP }

@export var label: StringName
## Highlight colour for the volley tile and the screen-edge pulse.
@export var color := Color.WHITE

@export_group("Revolver")
## Uses the firing pose and muzzle flash. Audio is configured separately.
@export var fires := true
## Recolours the muzzle flash art. Alpha 0 keeps the original flash.
@export var flash_tint := Color(1, 1, 1, 0)
## Non-firing rounds: where the revolver drifts to and back, in pixels.
@export var motion_offset := Vector2.ZERO
## Non-firing rounds: small mechanical side-to-side shake, in pixels.
@export_range(0.0, 6.0, 0.5, "suffix:px") var motion_jitter := 0.0
@export_range(0.05, 0.6, 0.01, "suffix:s") var motion_seconds := 0.22

@export_group("Particles")
## Bursts at the revolver muzzle.
@export var muzzle_particles: PixelParticleSpec
## Bursts around the revolver body.
@export var revolver_particles: PixelParticleSpec
## Bursts on the targeted enemy.
@export var impact_particles: PixelParticleSpec
## FLOW particles travel from the revolver to the anchor; other modes burst there.
@export var player_particles: PixelParticleSpec
@export var player_anchor := PlayerAnchor.NONE
## Draws a protective shield outline over the hunter's Block.
@export var player_shield := false
## Screen-edge pulse in `color`; 0 disables it.
@export_range(0.0, 1.0, 0.05) var edge_pulse := 0.0
@export_range(0.05, 0.6, 0.01, "suffix:s") var edge_pulse_seconds := 0.25

@export_group("Audio")
## Round activation cue from res://sounds/sfx.tscn. Attack uses the weapon player.
@export var sound: StringName
## Status this round's impact already presents (&"poison", &"burn"), so the
## status-application burst is not repeated on the same frame.
@export var applies_status: StringName
