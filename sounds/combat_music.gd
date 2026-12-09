extends AudioStreamPlayer

enum State { SILENT, COMBAT, VICTORY, DEFEAT }

const TRACKS := [
	[preload("uid://dq3upcx38758y"), preload("uid://c222iugwbf114")],  # res://sounds/music/duel/fasterst_draw_alive_intro.ogg, res://sounds/music/duel/fasterst_draw_alive_loop.ogg
	[preload("uid://bflwtlpxnavhg"), preload("uid://by3t3qkfphmue")],  # res://sounds/music/duel/six_shot_left_intro.ogg, res://sounds/music/duel/six_shot_left_loop.ogg
]

var state := State.SILENT
var selected_track := -1
var combat_owner_id := 0
var rng := RandomNumberGenerator.new()
var normal_volume_db := -10.0
var fade_tween: Tween
var fade_id := 0

func _ready() -> void:
	rng.randomize()
	normal_volume_db = volume_db

func _exit_tree() -> void:
	stop_music()

func start_combat(owner_node: Node) -> void:
	stop_music()
	combat_owner_id = owner_node.get_instance_id()
	selected_track = rng.randi_range(0, TRACKS.size() - 1)
	stream = make_duel_stream(TRACKS[selected_track][0], TRACKS[selected_track][1])
	state = State.COMBAT
	play()

func make_duel_stream(intro_source: AudioStreamOggVorbis, loop_source: AudioStreamOggVorbis) -> AudioStreamInteractive:
	var intro := intro_source.duplicate() as AudioStreamOggVorbis
	var main_loop := loop_source.duplicate() as AudioStreamOggVorbis
	intro.loop = false
	main_loop.loop = true
	main_loop.loop_offset = 0.0
	var music := AudioStreamInteractive.new()
	music.clip_count = 2
	music.set_clip_name(0, &"Intro")
	music.set_clip_name(1, &"Loop")
	music.set_clip_stream(0, intro)
	music.set_clip_stream(1, main_loop)
	music.set_clip_auto_advance(0, AudioStreamInteractive.AUTO_ADVANCE_ENABLED)
	music.set_clip_auto_advance_next_clip(0, 1)
	# The audio mixer joins the intro directly to its matching loop.
	music.add_transition(0, 1, AudioStreamInteractive.TRANSITION_FROM_TIME_END,
		AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_DISABLED, 0.0)
	return music

func finish_combat(owner_node: Node, won: bool) -> void:
	if state != State.COMBAT or combat_owner_id != owner_node.get_instance_id():
		return
	stop_playback()
	combat_owner_id = 0
	state = State.VICTORY if won else State.DEFEAT

func stop_combat(owner_node: Node) -> void:
	if state == State.COMBAT and combat_owner_id == owner_node.get_instance_id():
		stop_music()

func stop_music() -> void:
	fade_id += 1
	if fade_tween and fade_tween.is_valid():
		fade_tween.kill()
	fade_tween = null
	stop_playback()
	stream = null
	combat_owner_id = 0
	state = State.SILENT
	volume_db = normal_volume_db

func fade_out_for_result(seconds := 0.35) -> void:
	fade_id += 1
	var this_fade := fade_id
	if fade_tween and fade_tween.is_valid():
		fade_tween.kill()
	if not playing:
		stop_music()
		return
	fade_tween = create_tween().set_ignore_time_scale(true)
	fade_tween.tween_property(self, "volume_db", -50.0, seconds)
	await get_tree().create_timer(seconds, true, false, true).timeout
	if this_fade == fade_id:
		stop_music()

func stop_playback() -> void:
	# Release interactive clips even when a restart happens before their first mix.
	if has_stream_playback():
		get_stream_playback().stop()
	stop()
