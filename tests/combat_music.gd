extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func mix_seconds(playback: AudioStreamPlayback, seconds: float) -> void:
	var remaining := ceili(seconds * AudioServer.get_mix_rate())
	while remaining > 0:
		var frames := mini(remaining, 2048)
		playback.mix_audio(1.0, frames)
		remaining -= frames

func run() -> void:
	var music := root.get_node("Music")
	check(music.bus == &"Music" and AudioServer.get_bus_index(&"Music") >= 0, "Music uses its own existing bus")
	# Mix the actual files directly so the test covers both intro transitions
	# and complete loop boundaries without depending on the audio driver clock.
	for pair in music.TRACKS:
		var track: AudioStreamInteractive = music.make_duel_stream(pair[0], pair[1])
		var intro := track.get_clip_stream(0) as AudioStreamOggVorbis
		var main_loop := track.get_clip_stream(1) as AudioStreamOggVorbis
		check(not intro.loop and main_loop.loop, "Intro plays once and main track loops")
		var playback := track.instantiate_playback() as AudioStreamPlaybackInteractive
		playback.start()
		mix_seconds(playback, 0.1)
		check(playback.get_current_clip_index() == 0, "Pair begins with its intro")
		print("Checking music pair: ", pair[0].resource_path, " (intro ", intro.get_length(), "s, loop ", main_loop.get_length(), "s)")
		mix_seconds(playback, intro.get_length() + 0.15)
		check(playback.is_playing() and playback.get_current_clip_index() == 1, "Intro automatically advances to its matching loop")
		mix_seconds(playback, main_loop.get_length() + 0.15)
		check(playback.is_playing() and playback.get_current_clip_index() == 1, "Main music keeps looping without replaying the intro")
		playback.stop()

	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	root.add_child(screen)
	await create_timer(0.1).timeout
	check(music.state == music.State.COMBAT and music.playing and music.selected_track in [0, 1], "Opening combat randomly starts one of the two tracks")
	var chosen: AudioStreamInteractive = music.stream
	check(is_equal_approx(chosen.get_clip_stream(0).get_length(), music.TRACKS[music.selected_track][0].get_length()) and is_equal_approx(chosen.get_clip_stream(1).get_length(), music.TRACKS[music.selected_track][1].get_length()), "Random selection keeps the intro and loop from the same song")
	screen.duel.phase(Duel.State.VICTORY)
	check(music.state == music.State.VICTORY and not music.playing and music.stream == null, "Victory stops combat music while its placeholder is empty")
	screen.restart()
	await create_timer(0.1).timeout
	check(music.state == music.State.COMBAT and music.playing, "Restart begins a fresh music intro")
	screen.duel.phase(Duel.State.DEFEAT)
	check(music.state == music.State.DEFEAT and not music.playing and music.stream == null, "Defeat stops combat music while its placeholder is empty")
	var result := AudioStreamWAV.new()
	result.mix_rate = 8000
	result.data = PackedByteArray()
	result.data.resize(8000)
	music.victory_music = result
	music.defeat_music = result
	for won in [true, false]:
		screen.restart()
		await create_timer(0.1).timeout
		screen.duel.phase(Duel.State.VICTORY if won else Duel.State.DEFEAT)
		check(music.stream == result and music.playing, "Assigned result music replaces the duel music")
	var survivor := screen
	root.remove_child(screen)
	check(music.stream == result and music.playing, "Result music survives the combat scene being removed")
	survivor.free()
	music.stop_music()
	screen = preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	root.add_child(screen)
	await create_timer(0.1).timeout
	screen.free()
	check(music.state == music.State.SILENT and not music.playing, "Leaving an unfinished combat stops its music")
	music.victory_music = null
	music.defeat_music = null
	await create_timer(0.3).timeout
	print("Combat music failures: ", failures)
	quit(1 if failures else 0)
