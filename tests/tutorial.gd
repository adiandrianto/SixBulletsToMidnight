extends Node

const SCENE := preload("uid://gp3dc8adpep2")  # res://tutorial/tutorial_screen.tscn

var failures := 0
var checks := 0
var tutorial: TutorialScreen

func _ready() -> void:
	call_deferred("run_checks")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func wait_for(predicate: Callable, frames := 900) -> bool:
	for i in frames:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false

func check_focus(target: Control, label: String) -> void:
	var frame: TutorialFocus = tutorial.focus
	check(frame.visible and frame.target == target, "%s focus points to the wrong control" % label)
	check(not tutorial.get_node("%Prompt").get_global_rect().intersects(target.get_global_rect()), "%s focus is covered by the prompt" % label)

func run_checks() -> void:
	tutorial = SCENE.instantiate() as TutorialScreen
	add_child(tutorial)
	var screen := tutorial.combat
	screen.spin_seconds = 0.05
	screen.chamber_step_seconds = 0.05
	screen.turn_banner_seconds = 0.0
	screen.enemy_reload_delay = 0.0
	screen.combo_follow_up_seconds = 0.0
	check(await wait_for(func() -> bool: return screen.duel.state == Duel.State.PLAYER_PREPARATION), "Practice did not reach preparation")
	await get_tree().process_frame
	var prompt_rect: Rect2 = tutorial.get_node("%Prompt").get_global_rect()
	check(tutorial.get_global_rect().encloses(prompt_rect), "Practice prompt extends outside the viewport")
	check(not prompt_rect.intersects(screen.fire.get_global_rect()), "Practice prompt covers the fire button")
	check(tutorial.step == TutorialScreen.Step.INTRO, "Intro prompt missing")
	check_focus(screen.wheel, "Intro")
	check(tutorial.focus.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Focus intercepts input")
	check(screen.fire.disabled, "Fire is available before the intro")
	tutorial.continue_button.pressed.emit()
	check(tutorial.step == TutorialScreen.Step.GOLDEN_CHAMBER and screen.duel.ammo.chambers[0].modifier == Chamber.Modifier.GOLDEN, "Golden Chamber lesson should identify the golden slot")
	check_focus(screen.chambers[0], "Golden Chamber")
	tutorial.continue_button.pressed.emit()
	check(tutorial.step == TutorialScreen.Step.ENEMY_INTENT and "Enemy intent" in tutorial.prompt_text.text, "Enemy intent lesson did not open")
	await get_tree().process_frame
	check(tutorial.get_global_rect().encloses(tutorial.prompt.get_global_rect()), "Enemy intent prompt extends outside the viewport")
	check_focus(screen.intent, "Enemy intent")
	tutorial.continue_button.pressed.emit()
	check(tutorial.step == TutorialScreen.Step.FIRST_READY and not screen.fire.disabled, "First spin gate did not open")
	check_focus(screen.fire, "First spin")
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.FIRST_PAUSE), "First shot did not pause")
	check(screen.duel.selected == 0 and screen.duel.combos.recent.size() == 1, "First shot did not use chamber #1")
	check(tutorial.pattern_icons.visible and tutorial.pattern_icons.get_child_count() == 1 and (tutorial.pattern_icons.get_child(0) as Bullet).texture == Bullet.CATEGORY_ART[BulletDefinition.Category.ATTACK], "Tutorial did not show the Attack bullet sprite")
	tutorial.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.FIRST_PAUSE and screen.duel.combos.recent.size() == 2), "Second shot did not pause")
	check(tutorial.pattern_icons.get_child_count() == 3 and (tutorial.pattern_icons.get_child(2) as Bullet).texture == Bullet.CATEGORY_ART[BulletDefinition.Category.GUARD], "Tutorial did not show Attack then Guard bullet sprites")
	tutorial.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.TP_EXPLAIN), "Practice did not reach the TP lesson")
	check(screen.duel.combos.recent.size() == 3 and screen.duel.combos.recent[0].chamber_index == 0 and screen.duel.combos.recent[2].chamber_index == 2, "First volley order is wrong")
	check(screen.duel.combos.recent.all(func(shot: ShotRecord) -> bool: return shot.combo == null), "First volley unexpectedly made a combo")
	check(await wait_for(func() -> bool: return screen.reload_tween == null), "Reload did not finish")
	check(is_zero_approx(_combo_odds(screen.duel)), "Second turn should begin at 0% combo odds")
	check(screen.duel.tp == 4, "TP did not regenerate")
	check_focus(screen.tp_bars, "TP lesson")
	tutorial.continue_button.pressed.emit()
	check(tutorial.step == TutorialScreen.Step.SWITCH_TRICK and not screen.tricks[0].disabled and screen.tricks[1].disabled, "Switcheroo is not the only available Trick")
	check_focus(screen.tricks[0], "Switcheroo")
	screen.tricks[0].pressed.emit()
	check(tutorial.step == TutorialScreen.Step.SWITCH_FIRST and not screen.chambers[1].disabled, "Switcheroo first chamber prompt did not open")
	check("Right-click to cancel" in tutorial.prompt_text.text, "Trick cancellation tip is missing")
	screen.chambers[1].pressed.emit()
	check(tutorial.step == TutorialScreen.Step.SWITCH_SECOND and not screen.chambers[2].disabled, "Switcheroo second chamber prompt did not open")
	screen.chambers[2].pressed.emit()
	check(tutorial.step == TutorialScreen.Step.SWITCH_RESULT and screen.duel.tp == 3, "Switcheroo did not spend 1 TP; TP=%d" % screen.duel.tp)
	check(is_equal_approx(_combo_odds(screen.duel), 1.0 / 3.0), "Switcheroo should raise combo odds to one third")
	check(await wait_for(func() -> bool: return not screen.trick_feedback.playing), "Switcheroo animation did not finish")
	tutorial.continue_button.pressed.emit()
	check(tutorial.step == TutorialScreen.Step.LOAD_TRICK and not screen.tricks[1].disabled and screen.tricks[0].disabled, "Quick Load is not the only available Trick")
	screen.tricks[1].pressed.emit()
	check(tutorial.step == TutorialScreen.Step.LOAD_RESERVE and not screen.hand[0].disabled, "Reserve prompt did not open")
	check_focus(screen.hand[0], "Reserve")
	screen.hand[0].pressed.emit()
	check(tutorial.step == TutorialScreen.Step.LOAD_CHAMBER and not screen.chambers[2].disabled, "Chamber prompt did not open")
	screen.chambers[2].pressed.emit()
	check(tutorial.step == TutorialScreen.Step.SECOND_READY, "Quick Load did not advance the lesson")
	check(screen.duel.tp == 2, "Quick Load did not spend 1 TP; TP=%d" % screen.duel.tp)
	check(is_equal_approx(_combo_odds(screen.duel), 0.5), "Quick Load should raise combo odds to 50%")
	check(await wait_for(func() -> bool: return not screen.trick_feedback.playing), "Quick Load animation did not finish")
	check(not screen.fire.disabled, "Second spin is not available")
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.SECOND_PAUSE), "Second volley first shot did not pause")
	tutorial.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.SECOND_PAUSE and screen.duel.combos.recent.size() == 2), "Second volley second shot did not pause")
	check(screen.duel.combos.recent[1].combo != null and screen.duel.combos.recent[1].combo.id == &"AA", "Double Tap did not trigger on shot two")
	tutorial.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.SECOND_FINISHING), "Critical Shot lesson did not appear")
	check(screen.duel.combos.recent[2].combo != null and screen.duel.combos.recent[2].combo.id == &"AAA", "Critical Shot did not trigger on shot three")
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.FREE_PLAY and screen.duel.state == Duel.State.PLAYER_PREPARATION and screen.reload_tween == null), "Practice did not continue into a third turn")
	check(screen.duel.enemy_hp == 3, "Practice target should survive the combo lesson with 3 HP")
	check(screen.duel.practice_next_chamber == -1 and "random chamber" in screen.hint.text, "Third turn still advertises a fixed practice spin")
	check(not screen.fire.disabled and not screen.combo_list_button.disabled, "Free play did not restore combat controls")
	check(not tutorial.replay_button.visible and not tutorial.exit_button.visible, "Completion buttons appeared before victory")
	screen.duel.practice_next_chamber = 3
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return screen.duel.turn == 4 and screen.duel.state == Duel.State.PLAYER_PREPARATION and screen.reload_tween == null), "A missed third spin did not allow a fourth round")
	check(tutorial.step == TutorialScreen.Step.FREE_PLAY and screen.duel.enemy_hp == 3 and not tutorial.exit_button.visible, "Tutorial completed before the target was defeated")
	screen.duel.practice_next_chamber = _attack_chamber(screen.duel)
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return tutorial.step == TutorialScreen.Step.DONE), "Defeating the target did not finish practice")
	check(tutorial.pattern_icons.get_child_count() == 5 and (tutorial.pattern_icons.get_child(4) as Bullet).texture == Bullet.CATEGORY_ART[BulletDefinition.Category.ATTACK], "Tutorial finale did not show three Attack bullet sprites")
	check(screen.duel.state == Duel.State.VICTORY and screen.duel.turn == 4, "Practice did not end on the target's defeat in round four")
	check(tutorial.replay_button.visible and tutorial.exit_button.visible, "Completion navigation is missing")
	tutorial.replay_button.pressed.emit()
	check(tutorial.step == TutorialScreen.Step.INTRO and tutorial.combat.duel.turn == 1, "Replay did not reset practice")
	tutorial.queue_free()
	await get_tree().process_frame
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	add_child(game)
	await get_tree().process_frame
	var runs := game.get_node("RunManager") as RunManager
	var before := FileAccess.get_file_as_bytes(fixture.path) if FileAccess.file_exists(fixture.path) else PackedByteArray()
	(runs.current.get_node("%Practice") as Button).pressed.emit()
	check(runs.current is TutorialScreen and runs.data == null, "Hideout practice entry started a run")
	var guided := runs.current as TutorialScreen
	var guided_screen := guided.combat
	guided_screen.spin_seconds = 0.05
	guided_screen.chamber_step_seconds = 0.05
	guided_screen.turn_banner_seconds = 0.0
	guided_screen.enemy_reload_delay = 0.0
	guided_screen.combo_follow_up_seconds = 0.0
	check(await wait_for(func() -> bool: return guided_screen.duel.state == Duel.State.PLAYER_PREPARATION), "Campaign practice did not reach preparation")
	check(guided_screen.combo_list_button.text == "Combos 0/13", "New campaign collection count is wrong")
	guided.continue_button.pressed.emit()
	guided.continue_button.pressed.emit()
	guided.continue_button.pressed.emit()
	guided_screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return guided.step == TutorialScreen.Step.FIRST_PAUSE), "Campaign practice first shot did not pause")
	guided.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return guided.step == TutorialScreen.Step.FIRST_PAUSE and guided_screen.duel.combos.recent.size() == 2), "Campaign practice second shot did not pause")
	guided.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return guided.step == TutorialScreen.Step.TP_EXPLAIN and guided_screen.reload_tween == null), "Campaign practice did not reach TP lesson")
	guided.continue_button.pressed.emit()
	guided_screen.tricks[0].pressed.emit()
	guided_screen.chambers[1].pressed.emit()
	guided_screen.chambers[2].pressed.emit()
	await wait_for(func() -> bool: return not guided_screen.trick_feedback.playing)
	guided.continue_button.pressed.emit()
	guided_screen.tricks[1].pressed.emit()
	guided_screen.hand[0].pressed.emit()
	guided_screen.chambers[2].pressed.emit()
	await wait_for(func() -> bool: return not guided_screen.trick_feedback.playing)
	guided_screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return guided.step == TutorialScreen.Step.SECOND_PAUSE), "Campaign practice second volley did not pause")
	guided.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return guided.step == TutorialScreen.Step.SECOND_PAUSE and guided_screen.duel.combos.recent.size() == 2), "Campaign practice did not trigger Double Tap")
	guided.continue_button.pressed.emit()
	check(await wait_for(func() -> bool: return guided.step == TutorialScreen.Step.FREE_PLAY and guided_screen.duel.state == Duel.State.PLAYER_PREPARATION and guided_screen.reload_tween == null), "Campaign practice did not reach free play")
	check(runs.campaign.data.profile.discovered_combo_ids == PackedStringArray(["AA", "AAA"]), "Tutorial did not discover exactly its two combos")
	check(guided_screen.combo_list_button.text == "Combos 2/13" and not guided_screen.combo_list_button.disabled, "Tutorial collection button did not update")
	check(not guided.get_node("%Prompt").get_global_rect().intersects(guided_screen.combo_list_button.get_global_rect()), "Tutorial recap covers collection button")
	check(guided_screen.combo_list_button.get_global_rect().end.y <= guided_screen.volley_hud.get_global_rect().position.y, "Collection button is not above the volley")
	check(guided.get_global_rect().encloses(guided_screen.combo_list_button.get_global_rect()), "Collection button is outside the combat viewport")
	guided_screen.combo_list_button.pressed.emit()
	var discovered_text := ""
	var unknown_rows := 0
	var icon_rows := 0
	for row in guided_screen.dialog.body.get_children():
		if row is Label:
			discovered_text += (row as Label).text + "\n"
			unknown_rows += int((row as Label).text == "???")
		elif row is HBoxContainer:
			var icons := row.get_child(0) as ComboIconRow
			if icons:
				icon_rows += 1
				check(icons.get_child_count() == (3 if icon_rows == 1 else 5), "Discovered combo has the wrong icon sequence")
				check((icons.get_child(0) as Bullet).texture == Bullet.CATEGORY_ART[BulletDefinition.Category.ATTACK], "Discovered combo does not use the bullet sprite art")
				discovered_text += (row.get_child(1) as Label).text + "\n"
	check("Double Tap" in discovered_text and "Critical Shot" in discovered_text and "Triple the damage" in discovered_text and unknown_rows == 11 and icon_rows == 2, "Collection does not show two full discoveries and hide eleven")
	check(guided_screen.dialog.get_node("Panel/Margin/Scroll") is ScrollContainer, "Collection is not in a scrollable dialog")
	guided_screen.close_dialog()
	guided_screen.duel.practice_next_chamber = _attack_chamber(guided_screen.duel)
	guided_screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return guided.step == TutorialScreen.Step.DONE), "Campaign practice did not finish after defeating the target")
	guided.replay_button.pressed.emit()
	check(runs.campaign.data.profile.discovered_combo_ids.size() == 2 and guided.combat.combo_list_button.text == "Combos 2/13", "Tutorial replay duplicated discoveries")
	guided.exit_button.pressed.emit()
	check(runs.current is HuntersHideout and runs.data == null, "Return did not reach Hideout")
	var after := FileAccess.get_file_as_bytes(fixture.path) if FileAccess.file_exists(fixture.path) else PackedByteArray()
	check(before != after and runs.campaign.data.profile.total_attempts == 0, "Practice discoveries were not saved without starting an attempt")
	check(SaveManager.new(fixture.path).load_campaign().profile.discovered_combo_ids == PackedStringArray(["AA", "AAA"]), "Tutorial discoveries did not survive reload")
	game.queue_free()
	await get_tree().process_frame
	fixture.clean()
	print("Tutorial checks: %d, %d failures" % [checks, failures])
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)

func _combo_odds(duel: Duel) -> float:
	var total := 0.0
	for i in duel.revolver.chamber_count:
		total += duel.preview_sequence(i).any_combo_chance
	return total / duel.revolver.chamber_count

func _attack_chamber(duel: Duel) -> int:
	for chamber in duel.ammo.chambers:
		if chamber.bullet and chamber.bullet.definition.category == BulletDefinition.Category.ATTACK:
			return chamber.index
	return -1
