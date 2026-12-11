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
const BURN_COLOR := Color("ff9b42")
const POISON_COLOR := Color("6b9338")
const BLOOD_COLOR := Color(0.722, 0.227, 0.18)

## Turns the whole effect off (for screenshots, accessibility or a settings toggle).
@export var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			rect.visible = value
## Status stacks that reach full overlay strength. One stack is already visible.
@export var full_strength_stacks := 8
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


func _ready() -> void:
	material = rect.material as ShaderMaterial
	rect.visible = enabled
	_push()


## Sets the overlays from the hunter's current HP and statuses.
func show_vitals(hp: int, max_hp: int, status: DuelStatuses) -> void:
	target[&"burn"] = _stack_strength(status.burn if hp > 0 else 0)
	target[&"poison"] = _stack_strength(status.poison if hp > 0 else 0)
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


## Flashes the screen edges after the hunter loses HP. A loss of a fifth of max HP
## or more gives the full flash. `status` (&"burn" or &"poison") picks its colour.
func flash_hurt(loss: int, max_hp: int, status: StringName = &"") -> void:
	if loss <= 0:
		return
	hurt = maxf(hurt, clampf(float(loss) / maxf(1.0, max_hp * 0.2), 0.4, 1.0))
	var colour := BLOOD_COLOR
	if status == &"burn":
		colour = BURN_COLOR
	elif status == &"poison":
		colour = POISON_COLOR
	material.set_shader_parameter(&"hurt_color", colour)


func _process(delta: float) -> void:
	var step := delta / fade_seconds
	for key: StringName in current:
		current[key] = move_toward(current[key], target[key], step)
	hurt = move_toward(hurt, 0.0, delta / hurt_seconds)
	_push()


func _push() -> void:
	if material == null:
		return
	for key: StringName in current:
		material.set_shader_parameter(key, current[key])
	material.set_shader_parameter(&"heart_rate", heart_rate)
	material.set_shader_parameter(&"hurt", hurt)


func _stack_strength(stacks: int) -> float:
	if stacks <= 0:
		return 0.0
	return lerpf(0.45, 1.0, clampf(float(stacks) / full_strength_stacks, 0.0, 1.0))
