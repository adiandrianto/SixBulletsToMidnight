class_name AmmoFeedbackSet
extends Resource

## Category-based audiovisual feedback for ammunition, statuses and Block.
## Edit the presentation in ammo_feedback.tres and sounds in res://sounds/sfx.tscn.

## One profile per ammunition category. Categories without a profile use `fallback`.
@export var profiles: Dictionary[BulletDefinition.Category, AmmoFeedbackProfile] = {}
## Used for categories without a dedicated profile, including Wild and Special.
@export var fallback: AmmoFeedbackProfile
@export var smoke: PixelParticleSpec
@export var golden_sparks: PixelParticleSpec
## Status feedback keyed by DuelStatuses field (&"poison", &"burn").
@export var statuses: Dictionary[StringName, StatusFeedback] = {}

@export_group("Block absorbed")
## Sparks off the shield whenever Block absorbs damage, on either side.
@export var shield_particles: PixelParticleSpec
@export var shield_sound: StringName
@export var shield_color := Color("62bfff")

@export_group("Revolver points")
## Muzzle and body positions as fractions of the revolver art.
@export var muzzle_anchor := Vector2(0.5, 0.14)
@export var body_anchor := Vector2(0.5, 0.42)

@export_group("Ammunition icon")
## How long the volley tile of the resolving round glows in its category colour.
@export_range(0.05, 0.6, 0.01, "suffix:s") var highlight_seconds := 0.3
@export_range(1.0, 1.5, 0.01) var highlight_punch := 1.12

func profile_for(category: int) -> AmmoFeedbackProfile:
	return profiles.get(category, fallback)
