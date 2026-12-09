extends SceneTree

const SWITCH := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres
const QUICK := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres
const EJECT := preload("uid://cljnwtte56686")  # res://data/tricks/eject.tres
const REROLL := preload("uid://p841mij68rn2")  # res://data/tricks/chamber_reroll.tres
var failures := 0
var checks := 0
var screen: CombatScreen
var duel: Duel

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)

func select_trick(definition: TrickDefinition) -> void:
	for trick in screen.tricks:
		if trick.def == definition:
			click(trick)
			check(duel.active_skill == definition, "Trick icon accepts a real mouse click: " + definition.title)
			return
	check(false, "Equipped Trick is present: " + definition.title)

func launch() -> void:
	screen.launch(DuelCatalog.ENEMIES[0], 40, 123)
	duel.tp = duel.max_tp

func run() -> void:
	root.size = Vector2i(480, 270)
	screen = preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	root.add_child(screen)
	duel = screen.duel
	await process_frame
	launch()
	var original := duel.ammo.chambers[0].bullet
	select_trick(SWITCH)
	click(screen.chambers[0])
	check(duel.first_target == 0, "Real chamber click selects the first Switcheroo target")
	click(screen.chambers[1])
	check(duel.state == Duel.State.PLAYER_PREPARATION and duel.ammo.chambers[1].bullet == original and duel.tp == duel.max_tp - SWITCH.cost, "Real second chamber click completes Switcheroo once")
	launch()
	var reserve := duel.ammo.hand[0]
	select_trick(QUICK)
	click(screen.hand[0])
	check(duel.first_target == 0, "Quick Load reserve accepts a real mouse click")
	click(screen.chambers[2])
	check(duel.ammo.chambers[2].bullet == reserve and duel.tp == duel.max_tp - QUICK.cost, "Quick Load chamber accepts a real mouse click")
	for index in 6:
		launch()
		select_trick(EJECT)
		click(screen.chambers[index])
		check(duel.ammo.chambers[index].bullet == null and duel.tp == duel.max_tp - EJECT.cost, "Eject targets chamber %d through decorative overlays" % (index + 1))
	launch()
	original = duel.ammo.chambers[4].bullet
	select_trick(REROLL)
	click(screen.chambers[4])
	check(duel.ammo.chambers[4].bullet != original and duel.tp == duel.max_tp - REROLL.cost, "Reroll accepts a real chamber click and charges once")
	await process_frame
	var volley_rect := screen.volley_hud.get_global_rect()
	var viewport := screen.get_viewport_rect().size
	check(screen.volley_hud.get_parent() == screen and volley_rect.position.x < 20.0 and volley_rect.end.x < viewport.x / 3.0 and volley_rect.position.y > 50.0 and volley_rect.end.y < viewport.y * 0.75, "Volley HUD sits on the left edge, independent of the revolver")
	for chamber in screen.chambers:
		check(not volley_rect.intersects(chamber.get_global_rect()), "Volley HUD does not overlap chamber targets")
	screen.free()
	await create_timer(0.8, true, false, true).timeout
	print("Chamber clicks: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
