class_name UiSfxCue
extends Resource

## One sound effect in res://sounds/sfx.tscn.
@export var stream: AudioStream
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var volume_db := 0.0
## Random pitch spread, e.g. 0.05 plays between 95% and 105% pitch.
@export_range(0.0, 0.5, 0.01) var pitch_variance := 0.0
## Minimum seconds between two plays of this cue (stops hover spam).
@export_range(0.0, 1.0, 0.01, "suffix:s") var cooldown := 0.03

func play_on(player: AudioStreamPlayer, rng: RandomNumberGenerator) -> void:
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + rng.randf_range(-pitch_variance, pitch_variance)
	player.play()
