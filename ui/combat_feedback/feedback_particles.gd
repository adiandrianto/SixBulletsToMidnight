class_name FeedbackParticles
extends Control

## Lightweight pixel-art effects for combat feedback: square particles, a
## shield outline and a screen-edge pulse, all drawn in one _draw call.
## Runs on real time so effects keep moving through hit-stop.

const SHIELD_POINTS := [
	Vector2(-9, -9), Vector2(0, -12), Vector2(9, -9),
	Vector2(8, 2), Vector2(0, 10), Vector2(-8, 2), Vector2(-9, -9),
]

class Particle:
	var position: Vector2
	var velocity: Vector2
	var origin: Vector2
	var target: Vector2
	var side: Vector2
	var age := 0.0
	var life := 0.25
	var color: Color
	var size := 1
	var spec: PixelParticleSpec
	var seed := 0.0

var particles: Array[Particle] = []
## Active shield outlines: {centre, color, age, life, from, to}.
var shields: Array[Dictionary] = []
## Active edge pulses: {color, age, life, strength}.
var pulses: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var last_usec := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 25
	rng.randomize()
	set_process(false)

func active() -> bool:
	return not particles.is_empty() or not shields.is_empty() or not pulses.is_empty()

## Spawns one burst. Points are in this node's space. Returns particles made.
func emit(spec: PixelParticleSpec, origin: Vector2, target := Vector2.INF, intensity := 1.0) -> int:
	if spec == null or spec.colors.is_empty():
		return 0
	var made := maxi(1, roundi(spec.count * intensity))
	for i in made:
		var p := Particle.new()
		p.spec = spec
		p.seed = rng.randf() * TAU
		p.life = spec.lifetime * (1.0 - rng.randf() * spec.lifetime_jitter)
		p.color = spec.colors[rng.randi_range(0, spec.colors.size() - 1)]
		p.size = rng.randi_range(spec.size_min, maxi(spec.size_min, spec.size_max))
		var angle := rng.randf() * TAU
		var offset := Vector2.from_angle(angle) * spec.emit_radius * sqrt(rng.randf())
		var speed := rng.randf_range(spec.speed_min, spec.speed_max)
		match spec.mode:
			PixelParticleSpec.Mode.RING:
				offset = Vector2.from_angle(angle) * spec.emit_radius
				p.velocity = Vector2.from_angle(angle) * speed
			PixelParticleSpec.Mode.FLOW:
				p.target = target if target != Vector2.INF else origin
				var path := p.target - origin
				p.side = path.orthogonal().normalized() * rng.randf_range(-spec.flow_curve, spec.flow_curve)
			_:
				var heading := spec.direction.normalized() if spec.direction != Vector2.ZERO else Vector2.UP
				var half := deg_to_rad(spec.spread_degrees) * 0.5
				p.velocity = heading.rotated(rng.randf_range(-half, half)) * speed
		p.origin = origin + offset
		p.position = p.origin
		particles.append(p)
	_wake()
	return made

## Shield outline that grows and fades around a point.
func shield(centre: Vector2, color: Color, life := 0.3, from := 0.8, to := 1.4) -> void:
	shields.append({"centre": centre, "color": color, "age": 0.0, "life": life, "from": from, "to": to})
	_wake()

## Coloured band around the screen edges that fades out.
func edge_pulse(color: Color, strength: float, life := 0.25) -> void:
	if strength <= 0.0:
		return
	pulses.append({"color": color, "age": 0.0, "life": life, "strength": strength})
	_wake()

func clear() -> void:
	particles.clear()
	shields.clear()
	pulses.clear()
	set_process(false)
	queue_redraw()

func _wake() -> void:
	if not is_processing():
		last_usec = Time.get_ticks_usec()
		set_process(true)
	queue_redraw()

func _process(_delta: float) -> void:
	# Real seconds: hit-stop sets Engine.time_scale to 0.
	var now := Time.get_ticks_usec()
	var dt := minf((now - last_usec) / 1000000.0, 0.1)
	last_usec = now
	step(dt)

## Advances every effect by dt seconds. Public so tests can step deterministically.
func step(dt: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var p := particles[i]
		p.age += dt
		if p.age >= p.life:
			particles.remove_at(i)
			continue
		if p.spec.mode == PixelParticleSpec.Mode.FLOW:
			var t := ease(p.age / p.life, 0.6)
			p.position = p.origin.lerp(p.target, t) + p.side * sin(t * PI)
		else:
			p.velocity += p.spec.gravity * dt
			p.velocity *= maxf(0.0, 1.0 - p.spec.drag * dt)
			p.position += p.velocity * dt
	for list: Array[Dictionary] in [shields, pulses]:
		for i in range(list.size() - 1, -1, -1):
			list[i].age += dt
			if list[i].age >= list[i].life:
				list.remove_at(i)
	if not active():
		set_process(false)
	queue_redraw()

func _draw() -> void:
	for pulse in pulses:
		var fade: float = (1.0 - pulse.age / pulse.life) * pulse.strength
		var c: Color = pulse.color
		for band in 3:
			var inset := band * 2.0
			var col := Color(c, c.a * fade * (0.7 - band * 0.2))
			var rect := Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0)
			draw_rect(rect, col, false, 2.0)
	for s in shields:
		var t: float = s.age / s.life
		var scale := lerpf(s.from, s.to, ease(t, 0.5))
		var points := PackedVector2Array()
		for point: Vector2 in SHIELD_POINTS:
			points.append((s.centre + point * scale).round())
		var col: Color = s.color
		draw_polyline(points, Color(col, col.a * (1.0 - t)), 2.0)
	for p in particles:
		var t := p.age / p.life
		var alpha := 1.0 if t < 0.5 else 1.0 - (t - 0.5) * 2.0
		if p.spec.flicker:
			alpha *= 0.55 + 0.45 * absf(sin(p.age * 40.0 + p.seed))
		var pos := p.position.round()
		var color := Color(p.color, p.color.a * alpha)
		var side := float(p.size)
		match p.spec.shape:
			PixelParticleSpec.Shape.SPARK:
				draw_line(pos, pos - (p.velocity * 0.045).round(), color, side)
			PixelParticleSpec.Shape.DROPLET:
				draw_rect(Rect2(pos, Vector2(side, side + 1)), color)
				draw_rect(Rect2(pos + Vector2.UP, Vector2.ONE), Color("e5ffac", alpha))
			PixelParticleSpec.Shape.FLAME:
				var tip := roundf(2.0 * sin(p.seed + t * 9.0))
				draw_rect(Rect2(pos, Vector2(side, side * 2.0)), color)
				draw_rect(Rect2(pos + Vector2(tip, -side), Vector2(1, side)), color)
			PixelParticleSpec.Shape.SMOKE:
				var width := side + floorf(t * 5.0)
				draw_rect(Rect2(pos, Vector2(width, width - 1)), color)
			_:
				draw_rect(Rect2(pos, Vector2(side, side)), color)
