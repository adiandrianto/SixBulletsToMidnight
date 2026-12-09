extends SceneTree

# Mouse and keyboard input on the combat HUD: Trick targeting and cancelling,
# live odds, the locked spin sequence, clockwise firing, automatic reload
# feedback, dialog focus and forecast accuracy.

const FIXTURE := preload("uid://ooj15esij3i")  # res://tests/combat_fixture.gd
const SWITCH := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres
const EJECT := preload("uid://cljnwtte56686")  # res://data/tricks/eject.tres
const QUICK := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres
const REROLL := preload("uid://p841mij68rn2")  # res://data/tricks/chamber_reroll.tres

var failures := 0
var checks := 0
var screen: CombatScreen
var d: Duel

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func trick(definition: TrickDefinition) -> Trick:
	for item in screen.tricks:
		if item.def == definition:
			return item
	return null

func press_trick(definition: TrickDefinition) -> void:
	trick(definition).pressed.emit()

## Waits in real time (hitstop freezes Engine.time_scale) until cond() is true.
func wait_until(cond: Callable, seconds := 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await process_frame
	return true

func relaunch() -> void:
	screen.spin_seconds = 0.0
	screen.launch(DuelCatalog.ENEMIES[0], 40, 123)

## Guard, Guard, Guard, Standard, Wild, empty.
func prepare_odds() -> void:
	relaunch()
	var rounds := [3, 3, 3, 1, 8, 0]
	for i in rounds.size():
		var id: int = rounds[i]
		screen.debug.set_slot(d.ammo, i, DuelCatalog.BULLETS[id - 1] if id else null)
	d.changed.emit()

## Chambers 5, 0, 1 hold three Guards: Iron Wall on shot 2 only.
func prepare_animated_combo() -> void:
	prepare_odds()
	screen.debug.set_slot(d.ammo, 5, DuelCatalog.BULLETS[2])
	d.debug_next_chamber = 5
	screen.refresh()

func run() -> void:
	screen = FIXTURE.create(root)
	d = screen.duel
	relaunch()
	check(d.state == Duel.State.PLAYER_PREPARATION and d.tp == 3, "Duel opens in preparation with 3 TP")
	check(InputMap.action_get_events("open_debug")[0].physical_keycode == KEY_F2, "F2 opens the workbench")
	check(screen.tricks.size() == 4 and trick(REROLL) != null and trick(QUICK) != null, "Four Tricks are on the HUD")
	targeting()
	await spin_sequence()
	dialogs()
	odds()
	screen.queue_free()
	await process_frame
	print("UI inputs: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func targeting() -> void:
	press_trick(SWITCH)
	check(screen.fire.disabled and not screen.chambers[0].disabled, "Targeting locks Spin and highlights chambers")
	screen.chambers[0].pressed.emit()
	var right_click := InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	screen._input(right_click)
	check(d.tp == 3 and d.state == Duel.State.PLAYER_PREPARATION and not screen.fire.disabled, "Right-click cancels at no cost")

	press_trick(QUICK)
	check(screen.chambers[2].disabled and not screen.hand[0].disabled, "Quick Load starts with a reserve target")
	screen.hand[0].pressed.emit()
	check(not screen.chambers[2].disabled, "Quick Load then targets a chamber")
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	screen._input(escape)
	check(d.state == Duel.State.PLAYER_PREPARATION and d.tp == 3, "Escape cancels at no cost")

	press_trick(EJECT)
	screen.chambers[1].pressed.emit()
	check(d.ammo.chambers[1].bullet == null and screen.chambers[1].disabled and d.tp == 2, "Eject empties the chamber and charges 1 TP")
	check("Any misfire" in screen.preview.text and not "Any misfire  0.0%" in screen.preview.text, "Odds show the new misfire chance")
	press_trick(REROLL)
	check(not screen.chambers[1].disabled and screen.fire.disabled, "Chamber Reroll can target the empty chamber")
	screen.chambers[1].pressed.emit()
	check(d.ammo.chambers[1].bullet != null and "Any misfire  0.0%" in screen.preview.text and d.tp == 1, "Reroll refills, costs 1 TP and refreshes odds")

func spin_sequence() -> void:
	prepare_animated_combo()
	screen.spin_seconds = 0.08
	screen.fire.pressed.emit()
	var selected := d.selected
	check(screen.fire.disabled and trick(SWITCH).disabled and screen.chambers[0].disabled and screen.toolbar[2].disabled, "UI locked while spinning")
	check(d.combos.recent.is_empty() and d.state == Duel.State.SPINNING, "Shots wait for the spin animation")
	var previous_angle := 0.0
	for offset in 3:
		var result: Array = await d.shot_resolved
		var shot: ShotRecord = result[0]
		var index := (selected + offset) % Ammunition.CHAMBER_COUNT
		check(shot.chamber_index == index, "Chambers fire in clockwise order")
		if offset > 0:
			check(is_equal_approx(wrapf(screen.wheel.rotation - previous_angle, -PI, PI), -TAU / 6), "Cylinder indexes one chamber between shots")
		previous_angle = screen.wheel.rotation
		check(d.turn == 1 and d.combos.recent.size() == offset + 1 and d.ammo.chambers[index].bullet == null, "One shot resolves per step, before the enemy acts")
		check(screen.fire.disabled and trick(REROLL).disabled and screen.revolver_firing and not screen.wheel.visible, "Controls stay locked while the shooting revolver is shown")
		if offset == 1:
			check(result[1] != null and result[1].id == &"C15", "Second Guard resolves Iron Wall")
		elif offset == 2:
			check(d.resolved_combo != null and d.resolved_combo.id == &"C15" and shot.combo == null, "Third Guard keeps Iron Wall resolved without replaying it")
	var reached := await wait_until(func() -> bool: return d.state == Duel.State.PLAYER_PREPARATION and d.turn == 2)
	check(reached and d.combos.recent.size() == 3, "Animation resolves exactly one three-shot volley, then the next turn")
	check(d.combos.recent[1].combo.id == &"C15" and d.combos.recent[2].combo == null, "Only the winning combo is awarded")
	check(screen.reload_tween != null and screen.fire.disabled, "Automatic refill plays feedback with controls locked")
	var playlist: AudioStreamRandomizer = screen.reload_sfx.stream
	var hammers := true
	for i in playlist.streams_count:
		hammers = hammers and playlist.get_stream(i).resource_path.contains("hammer")
	check(hammers and playlist.streams_count >= 3 and playlist.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, "Reload plays varied hammer sounds without immediate repeats")
	var arts: Array[TextureRect] = []
	for index in [0, 1, 5]:
		arts.append(screen.chambers[index].get_node("BulletArt"))
	await create_timer(0.15, true, false, true).timeout
	check(is_equal_approx(arts[0].modulate.a, 1.0) and is_zero_approx(arts[1].modulate.a) and is_zero_approx(arts[2].modulate.a), "Refilled chambers reveal one at a time")
	var unlocked := await wait_until(func() -> bool: return screen.reload_tween == null)
	check(unlocked and is_equal_approx(arts[2].modulate.a, 1.0) and not screen.fire.disabled, "Controls unlock after the last chamber is revealed")
	var animated_logs := d.logs.duplicate()
	prepare_animated_combo()
	screen.fire.pressed.emit()
	check(d.selected == selected and d.logs == animated_logs, "Animated and instant play produce the same duel")

func dialogs() -> void:
	screen.show_pouch()
	check(is_instance_valid(screen.dialog) and screen.fire.focus_mode == Control.FOCUS_NONE, "Pouch viewer captures focus")
	screen.close_dialog()
	check(screen.fire.focus_mode == Control.FOCUS_ALL, "Closing the dialog restores focus")
	relaunch()
	screen.show_debug()
	for i in DuelCatalog.BULLETS.size():
		screen.debug.set_slot(d.ammo, 0, DuelCatalog.BULLETS[i])
		screen.debug.set_slot(d.ammo, 6, DuelCatalog.BULLETS[i])
		check(d.ammo.chambers[0].bullet.definition.id == i + 1 and d.ammo.hand[0].definition.id == i + 1, "Workbench can place every bullet")
	screen.close_dialog()

func odds() -> void:
	prepare_odds()
	var unmarked: Label = screen.chambers[3].get_node("SlotLabel")
	var golden_marker: Label = screen.chambers[0].get_node("SlotLabel")
	var empty_marker: Label = screen.chambers[5].get_node("SlotLabel")
	check(golden_marker.visible and golden_marker.text.contains("×"), "Golden chamber shows its multiplier")
	check(empty_marker.visible and empty_marker.text.begins_with("★"), "A start that leads to a combo is starred")
	check(not unmarked.visible or unmarked.text.begins_with("★"), "Chamber labels are hidden unless they carry a marker")
	check("Any misfire  50.0%" in screen.preview.text, "Three of six starts fire the empty chamber")
	var combo_starts := 0.0
	for start in Ammunition.CHAMBER_COUNT:
		combo_starts += d.preview_sequence(start).any_combo_chance
	check(("Combo  %.1f%%" % (combo_starts * 100.0 / 6.0)) in screen.preview.text, "Combo total matches the per-start forecast")
	press_trick(EJECT)
	screen.chambers[0].pressed.emit()
	check("Any misfire  66.7%" in screen.preview.text, "A successful Eject refreshes the odds")
	for index in Ammunition.CHAMBER_COUNT:
		prepare_odds()
		var rng_state := d.rng.state
		var history := d.combos.history.duplicate()
		var forecast := d.preview_sequence(index)
		check(d.rng.state == rng_state and d.combos.history == history, "Forecast never touches RNG or history")
		d.debug_next_chamber = index
		screen.fire.pressed.emit()
		var activated: Array[ComboDefinition] = []
		for offset in d.combos.recent.size():
			var shot := d.combos.recent[offset]
			check(shot.chamber_index == forecast.chambers[offset] and shot.category == forecast.categories[offset], "Forecast gives the exact chamber order and category")
			if shot.combo:
				activated.append(shot.combo)
		check(activated.size() == forecast.combo_chances.size(), "Forecast includes every activation for start %d" % index)
		for combo in activated:
			check(is_equal_approx(forecast.combo_chances.get(combo, 0.0), 1.0), "Forecast activation probability")
	screen.show_sequence_odds()
	check(screen.dialog.body.get_child_count() == 10, "Odds dialog lists all six starts and their aggregate odds")
	screen.close_dialog()
