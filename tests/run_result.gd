extends Node

var failures := 0

func _ready() -> void:
	exercise.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func exercise() -> void:
	var scene := preload("uid://btjlli41hckxj")  # res://run/run_result.tscn
	var defeat := scene.instantiate() as RunResult
	get_tree().root.add_child(defeat)
	var lost := RunData.new()
	lost.chapter = preload("res://campaign/chapters/chapter_02.tres")
	lost.status = RunData.Status.DEFEAT
	lost.hunt_stage = 3
	lost.total_hunt_stages = 6
	lost.completed_ids.assign([&"first", &"second"])
	lost.elapsed_seconds = 3661.9

	lost.money_earned = 400


	lost.final_opponent = "The Undertaker"
	defeat.display(lost)
	await get_tree().create_timer(RunResult.INPUT_GRACE_SECONDS + 0.1).timeout
	check((defeat.get_node("%Subtitle") as Label).text == "DEFEAT", "defeat conclusion")
	check((defeat.get_node("%Progress") as Label).text == "3 / 7", "stage progress")
	check((defeat.get_node("%Bounties") as Label).text.ends_with("2"), "bounty count")
	check((defeat.get_node("%Duration") as Label).text.ends_with("01:01:01"), "duration")
	check((defeat.get_node("%SignatureName") as Label).text == "None", "zero combo")
	check((defeat.get_node("%DefeatedBy") as Label).visible, "defeating opponent")
	check((defeat.get_node("%Retry") as Button).has_focus(), "retry focus on defeat")
	check((defeat.get_node("%Jingle") as AudioStreamPlayer).bus == &"Music", "jingle music bus")
	await get_tree().create_timer(0.45).timeout
	check((defeat.get_node("%Jingle") as AudioStreamPlayer).playing, "defeat jingle plays")
	check((defeat.get_node("%Jingle") as AudioStreamPlayer).stream == defeat.defeat_jingle, "defeat selects its jingle")
	var defeat_player := defeat.get_node("%Jingle") as AudioStreamPlayer
	get_tree().root.remove_child(defeat)
	check(not defeat_player.playing, "jingle stops on exit")
	defeat.free()

	var victory := scene.instantiate() as RunResult
	get_tree().root.add_child(victory)
	var won := RunData.new()
	won.chapter = lost.chapter
	won.status = RunData.Status.VICTORY
	won.total_hunt_stages = 6
	won.money_earned = 700


	var combo := preload("uid://q54503neh1bf") as ComboDefinition  # res://data/combos/AAA.tres
	won.combo_activations[combo.id] = 3
	victory.display(won)
	await get_tree().create_timer(RunResult.INPUT_GRACE_SECONDS + 0.1).timeout
	check((victory.get_node("%Subtitle") as Label).text == "VICTORY", "victory conclusion")
	check(not (victory.get_node("%DefeatedBy") as Label).visible, "victory hides opponent")
	check((victory.get_node("%Return") as Button).has_focus(), "return focus on victory")
	check((victory.get_node("%SignatureName") as Label).text.contains("x3"), "signature count")
	check((victory.get_node("%SignatureIcons") as HBoxContainer).get_child_count() > 0, "signature icons")
	check((victory.get_node("%EarnedMoney") as Label).text.contains("$700"), "earned money")
	await get_tree().create_timer(0.45).timeout
	check((victory.get_node("%Jingle") as AudioStreamPlayer).playing, "victory jingle plays")
	check((victory.get_node("%Jingle") as AudioStreamPlayer).stream == victory.victory_jingle, "victory selects its jingle")
	victory.display(won)
	check(victory.displayed, "result display stays single use")
	victory.free()
	await check_run_flow()
	print("Run result failures: ", failures)
	get_tree().quit(int(failures > 0))

func check_run_flow() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	get_tree().root.add_child(game)
	var runs := game.get_node("RunManager") as RunManager
	var campaign := game.get_node("CampaignManager") as CampaignManager
	var final_chapter := campaign.chapters.back() as ChapterData
	campaign.data.profile.unlocked_chapter_ids.append(final_chapter.id)
	runs.start_chapter(final_chapter)
	var first := runs.data
	check(first.elapsed_seconds == 0.0 and first.combo_activations.is_empty() and first.money_earned == 0, "fresh statistics")
	runs._process(2.0)
	check(first.elapsed_seconds >= 2.0, "run clock advances")
	get_tree().paused = true
	var before_pause := first.elapsed_seconds
	runs._process(3.0)
	check(first.elapsed_seconds == before_pause, "paused time excluded")
	get_tree().paused = false
	first.hunt_stage = first.total_hunt_stages + 1
	for lieutenant in first.lieutenants:
		first.defeated_lieutenant_ids.append(lieutenant.id)
	var town := runs.current as TownHub
	runs.select_contract(first.chapter.gang_leader, town)
	var combat := runs.current as CombatScreen
	var combo := preload("uid://q54503neh1bf") as ComboDefinition  # res://data/combos/AAA.tres
	combat.duel.combo_resolved.emit(combo)
	check(first.combo_activations.get(combo.id, 0) == 1, "combat combo tracking")
	combat.combat_finished.emit(true, 7, combat.duel.pouch)
	combat.combat_finished.emit(true, 7, combat.duel.pouch)
	await get_tree().process_frame
	check(runs.current is RunResult and first.status == RunData.Status.VICTORY, "final boss result")
	check(campaign.data.profile.total_victories == 1, "victory committed before result")
	var music := get_node("/root/Music") as AudioStreamPlayer
	check(music.playing and not (runs.current.get_node("%Jingle") as AudioStreamPlayer).playing, "combat music fades before jingle")
	var earned := first.money_earned
	runs.run_finished.emit(first)
	check(first.money == 0 and first.money_earned == earned, "no duplicate payout")
	await get_tree().create_timer(0.45).timeout
	check(not music.playing, "combat music stopped after fade")
	check((runs.current.get_node("%Jingle") as AudioStreamPlayer).playing, "jingle after combat fade")
	(runs.current.get_node("%Retry") as Button).pressed.emit()
	check(runs.data != first and runs.data.elapsed_seconds == 0.0 and runs.data.combo_activations.is_empty(), "retry resets statistics")
	check(campaign.data.profile.total_victories == 1, "retry preserves permanent progression")
	town = runs.current as TownHub
	runs.select_contract(runs.offered[0], town)
	combat = runs.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await get_tree().process_frame
	check(runs.current is RunResult and runs.data.status == RunData.Status.DEFEAT, "defeat result")
	check((runs.current.get_node("%DefeatedBy") as Label).visible, "defeat opponent in flow")
	(runs.current.get_node("%Return") as Button).pressed.emit()
	check(runs.current is HuntersHideout and runs.data == null, "return to hideout")
	game.free()
	fixture.clean()
