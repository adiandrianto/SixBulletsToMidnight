class_name NoirPostProcess
extends CanvasLayer
## Full-screen noir grade and the hunter's vitals overlays (Burn, Poison,
## critical HP, hit flash). Autoloaded as PostFX so every screen gets the grade;
## the combat screen feeds it vitals with show_vitals() and clear_vitals().

## At or below this share of max HP the critical heartbeat starts.
const CRITICAL_RATIO := 0.25
## Heartbeats per second at the critical threshold and at 1 HP.
const HEART_RATE_CALM := 1.1
const HEART_RATE_DYING := 1.9
const PULSE_SECONDS := 0.4
const POISON_DELAY := 0.26
const APPLICATION_PULSE := 0.65

## Turns the whole effect off (for screenshots, accessibility or a settings toggle).
@export var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			rect.visible = value
## Seconds to ease an overlay in or out.
@export_range(0.05, 2.0, 0.05, "suffix:s") var fade_seconds := 0.45
## Seconds a hit flash takes to fade.
@export_range(0.05, 1.0, 0.05, "suffix:s") var hurt_seconds := 0.35

@onready var rect: ColorRect = $Grade
var material: ShaderMaterial

var target := {&"burn": 0.0, &"poison": 0.0, &"critical": 0.0}
var current := {&"burn": 0.0, &"poison": 0.0, &"critical": 0.0}
var heart_rate := HEART_RATE_CALM
var hurt := 0.0
var burn_pulse := 0.0
var poison_pulse := 0.0
var poison_delay := 0.0
var last_burn_tick := -1


func _ready() -> void:
	material = rect.material as ShaderMaterial
	rect.visible = enabled
	_push()


## Sets the overlays from the hunter's current HP and statuses.
func show_vitals(hp: int, max_hp: int, status: DuelStatuses) -> void:
	var burn := _stack_strength(status.burn if hp > 0 else 0, DuelStatuses.BURN_CAP)
	var poison := _stack_strength(status.poison if hp > 0 else 0, DuelStatuses.POISON_CAP)
	if burn > target[&"burn"]:
		burn_pulse = maxf(burn_pulse, APPLICATION_PULSE)
	if poison > target[&"poison"]:
		poison_pulse = maxf(poison_pulse, APPLICATION_PULSE)
	target[&"burn"] = burn
	target[&"poison"] = poison
	var ratio := float(hp) / maxf(1.0, float(max_hp))
	var critical := hp > 0 and ratio <= CRITICAL_RATIO
	target[&"critical"] = 1.0 if critical else 0.0
	if critical:
		var depth := 1.0 - clampf(ratio / CRITICAL_RATIO, 0.0, 1.0)
		heart_rate = lerpf(HEART_RATE_CALM, HEART_RATE_DYING, depth)


## Fades every vitals overlay out, keeping the grade.
func clear_vitals() -> void:
	for key: StringName in target:
		target[key] = 0.0
	hurt = 0.0
	burn_pulse = 0.0
	poison_pulse = 0.0
	poison_delay = 0.0
	last_burn_tick = -1


## The status signal follows the ordinary damage signal in the same frame.
## Replace the red flash and stagger simultaneous ticks without delaying damage.
func flash_hurt(loss: int, max_hp: int, status: StringName = &"") -> void:
	if loss <= 0:
		return
	if status == &"burn":
		hurt = 0.0
		burn_pulse = 1.0
		last_burn_tick = Engine.get_process_frames()
	elif status == &"poison":
		hurt = 0.0
		poison_pulse = 1.0
		poison_delay = POISON_DELAY if last_burn_tick == Engine.get_process_frames() else 0.0
	else:
		hurt = maxf(hurt, clampf(float(loss) / maxf(1.0, max_hp * 0.2), 0.4, 1.0))


func _process(delta: float) -> void:
	var step := delta / fade_seconds
	for key: StringName in current:
		current[key] = move_toward(current[key], target[key], step)
	hurt = move_toward(hurt, 0.0, delta / hurt_seconds)
	burn_pulse = move_toward(burn_pulse, 0.0, delta / PULSE_SECONDS)
	if poison_delay > 0.0:
		poison_delay = move_toward(poison_delay, 0.0, delta)
	else:
		poison_pulse = move_toward(poison_pulse, 0.0, delta / PULSE_SECONDS)
	_push()


func _push() -> void:
	if material == null:
		return
	for key: StringName in current:
		material.set_shader_parameter(key, current[key])
	material.set_shader_parameter(&"heart_rate", heart_rate)
	material.set_shader_parameter(&"hurt", hurt)
	material.set_shader_parameter(&"burn_pulse", burn_pulse)
	material.set_shader_parameter(&"poison_pulse", poison_pulse if poison_delay <= 0.0 else 0.0)


func _stack_strength(stacks: int, cap: int) -> float:
	if stacks <= 0:
		return 0.0
	return lerpf(0.57, 1.0, clampf(float(stacks) / cap, 0.0, 1.0))
