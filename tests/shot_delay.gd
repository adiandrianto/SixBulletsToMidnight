extends Node

const COMBAT := preload("res://ui/combat_screen.tscn")
const HEAL := preload("res://data/bullets/recovery.tres")
const FOCUS := preload("res://data/bullets/focus.tres")

var frames: Array[int] = []

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	var screen := COMBAT.instantiate() as CombatScreen
	screen.spin_seconds = 0.1
	screen.turn_banner_seconds = 0.0
	add_child(screen)
	screen.launch(DuelCatalog.ENEMIES[0], 40, 7)
	var heal := HEAL.duplicate() as BulletDefinition
	var focus := FOCUS.duplicate() as BulletDefinition
	heal.next_shot_delay = 0.8
	focus.next_shot_delay = 0.0
	screen.debug.set_slot(screen.duel.ammo, 0, heal)
	screen.debug.set_slot(screen.duel.ammo, 1, focus)
	screen.debug.set_slot(screen.duel.ammo, 2, null)
	screen.duel.shot_resolved.connect(func(_shot: ShotRecord, _combo: ComboDefinition):
		frames.append(Engine.get_process_frames()))
	screen.duel.debug_next_chamber = 0
	screen.fire.pressed.emit()
	for i in 600:
		if frames.size() == 3:
			break
		await get_tree().process_frame
	# Run with --fixed-fps 60. Each gap includes the chamber rotation.
	var ok := frames.size() == 3
	if ok:
		var rotation := screen.chamber_step_seconds * 60.0
		ok = absf(frames[1] - frames[0] - rotation - 48) <= 4 and absf(frames[2] - frames[1] - rotation) <= 4
	if not ok:
		printerr("Unexpected shot frames: ", frames)
	print("Per-bullet shot delay: ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
