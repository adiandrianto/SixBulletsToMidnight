class_name PixelParticleSpec
extends Resource

## One short burst of square pixel particles, drawn by FeedbackParticles.
## Values only; tune colours, count, speed and lifetime per effect.

enum Mode {
	## Fly outward from the origin, within `spread_degrees` of `direction`.
	BURST,
	## Fly from the origin to a target point, arriving as they fade.
	FLOW,
	## Start on a circle of `emit_radius` and fly straight outward from it.
	RING,
}

@export var mode := Mode.BURST
enum Shape { PIXEL, SPARK, DROPLET, FLAME, SMOKE }
@export var shape := Shape.PIXEL
## Each particle picks one of these colours at random.
@export var colors := PackedColorArray([Color.WHITE])
@export_range(1, 64, 1) var count := 10
@export_range(0.05, 1.0, 0.01, "suffix:s") var lifetime := 0.25
## Random fraction subtracted from lifetime, so particles do not vanish together.
@export_range(0.0, 0.9, 0.05) var lifetime_jitter := 0.3
@export_range(0.0, 400.0, 1.0, "suffix:px/s") var speed_min := 20.0
@export_range(0.0, 400.0, 1.0, "suffix:px/s") var speed_max := 60.0
## Main heading for BURST particles (screen space, y points down).
@export var direction := Vector2.UP
@export_range(0.0, 360.0, 1.0, "suffix:°") var spread_degrees := 360.0
@export var gravity := Vector2.ZERO
## Fraction of velocity lost per second.
@export_range(0.0, 10.0, 0.1) var drag := 1.5
## Particles spawn up to this far from the origin.
@export_range(0.0, 120.0, 1.0, "suffix:px") var emit_radius := 4.0
@export_range(1, 6, 1, "suffix:px") var size_min := 1
@export_range(1, 6, 1, "suffix:px") var size_max := 2
## Embers: alpha flickers instead of fading smoothly.
@export var flicker := false
## FLOW only: sideways wobble of the path, in pixels.
@export_range(0.0, 40.0, 1.0, "suffix:px") var flow_curve := 10.0
