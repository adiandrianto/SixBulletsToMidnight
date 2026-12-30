class_name FeedbackParticles
extends Control

## Effects duplicate the scene templates and run in real time through hit-stop.

class Particle:
	var art: CanvasItem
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
	$Templates.hide()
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
		var template: CanvasItem = [$Templates/Pixel, $Templates/Spark, $Templates/Droplet, $Templates/Flame, $Templates/Smoke][spec.shape]
		p.art = template.duplicate()
		add_child(p.art)
		particles.append(p)
	_wake()
	return made

## Shield outline that grows and fades around a point.
func shield(centre: Vector2, color: Color, life := 0.3, from := 0.8, to := 1.4) -> void:
	var art := $Templates/Shield.duplicate() as Line2D
	add_child(art)
	art.position = centre
	art.default_color = color
	shields.append({"art": art, "centre": centre, "color": color, "age": 0.0, "life": life, "from": from, "to": to})
	_wake()

## Coloured band around the screen edges that fades out.
func edge_pulse(color: Color, strength: float, life := 0.25) -> void:
	if strength <= 0.0:
		return
	var art := $Templates/Pulse.duplicate() as Control
	add_child(art)
	pulses.append({"art": art, "color": color, "age": 0.0, "life": life, "strength": strength})
	_wake()

func clear() -> void:
	for p in particles:
		p.art.queue_free()
	for item in shields + pulses:
		item.art.queue_free()
	particles.clear()
	shields.clear()
	pulses.clear()
	set_process(false)

func _wake() -> void:
	if not is_processing():
		last_usec = Time.get_ticks_usec()
		set_process(true)
	update_art()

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
			p.art.queue_free()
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
				list[i].art.queue_free()
				list.remove_at(i)
	if not active():
		set_process(false)
	update_art()

func update_art() -> void:
	for pulse in pulses:
		pulse.art.modulate = Color(pulse.color, pulse.color.a * (1.0 - pulse.age / pulse.life) * pulse.strength)
	for shield_data in shields:
		var fraction: float = shield_data.age / shield_data.life
		shield_data.art.scale = Vector2.ONE * lerpf(shield_data.from, shield_data.to, ease(fraction, 0.5))
		shield_data.art.modulate.a = 1.0 - fraction
	for p in particles:
		var t := p.age / p.life
		var alpha := minf(1.0, 2.0 * (1.0 - t))
		if p.spec.flicker:
			alpha *= 0.55 + 0.45 * absf(sin(p.age * 40.0 + p.seed))
		var art = p.art
		art.position = p.position.round()
		art.modulate.a = alpha
		if art is Line2D:
			art.default_color = p.color
			art.width = p.size
			art.set_point_position(1, -(p.velocity * 0.045).round())
		else:
			art.color = p.color
			var side := float(p.size)
			match p.spec.shape:
				PixelParticleSpec.Shape.DROPLET:
					art.size = Vector2(side, side + 1)
				PixelParticleSpec.Shape.FLAME:
					art.size = Vector2(side, side * 2.0)
					var tip = art.get_node("Tip")
					tip.color = p.color
					tip.size.y = side
					tip.position = Vector2(roundf(2.0 * sin(p.seed + t * 9.0)), -side)
				PixelParticleSpec.Shape.SMOKE:
					art.size = Vector2(side, side - 1) + Vector2.ONE * floorf(t * 5.0)
				_:
					art.size = Vector2.ONE * side
