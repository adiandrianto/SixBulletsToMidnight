extends Node

const EJECT := preload("uid://cljnwtte56686")  # res://data/tricks/eject.tres

func _ready() -> void:
	probe.call_deferred()

func probe() -> void:
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	add_child(screen)
	await get_tree().process_frame
	for index in 6:
		screen.launch(DuelCatalog.ENEMIES[0], 40, 123)
		screen.duel.tp = screen.duel.max_tp
		screen.duel.use_skill(EJECT)
		screen.refresh()
		var chamber := screen.chambers[index]
		var point := chamber.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = point
		get_viewport().push_input(motion, true)
		await get_tree().process_frame
		var hover := get_viewport().gui_get_hovered_control()
		assert(hover == chamber, "The chamber receives hover input")
		assert(not chamber.disabled, "The chamber is enabled while Eject targets it")
		var bullet_art := chamber.get_node("BulletArt") as Bullet
		assert((bullet_art.material as ShaderMaterial).get_shader_parameter(&"hovered"), "A hovered Trick target outlines its bullet")
		assert(screen.bullet_hovered_sfx.playing, "Hovering a Trick target plays bullet_hovered")
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.pressed = down
			get_viewport().push_input(click, true)
		assert(screen.duel.ammo.chambers[index].bullet == null, "Clicking Eject removes the chamber bullet")
		assert(screen.bullet_inserted_sfx.playing, "Completing a Trick plays bullet_inserted")
		assert(not (bullet_art.material as ShaderMaterial).get_shader_parameter(&"hovered"), "The outline clears after the Trick")
	print("All six chamber clicks passed")
	get_tree().quit()
