class_name HuntersHideout
extends Control

signal hunt_requested
signal practice_requested

const MODULES: Array[PackedScene] = [
	preload("uid://ca26ai0dns460"), preload("uid://bu5svlmuqbmr0"),  # res://hideout/modules/campaign.tscn, res://hideout/modules/armory.tscn
	preload("uid://cuwdvoqrf7rh"), preload("uid://cobprmnkk6ul4"),  # res://hideout/modules/ammunition.tscn, res://hideout/modules/tricks.tscn
	preload("uid://j4wibdiqby6q"), preload("uid://clesu4mnj1l03"),  # res://hideout/modules/collection.tscn, res://hideout/modules/hunter_journal.tscn
]
const HIDEOUT_INTRO := preload("uid://ipps2bvp4g23")  # res://sounds/music/hideout_intro.ogg
const HIDEOUT_LOOP := preload("uid://crculfgo7df3b")  # res://sounds/music/hideout_loop.ogg

var resume_chapter: ChapterData
var campaign: CampaignManager
@onready var navigation: ItemList = %Navigation
@onready var host: MarginContainer = %ModuleContainer
@onready var hideout_music: AudioStreamPlayer = %HideoutMusic
var module: HideoutModule

func _ready() -> void:
	var feedback := FeedbackManager
	%GiveFeedback.visible = feedback.playtest_mode
	%GiveFeedback.pressed.connect(feedback.open_questionnaire)
	%Quit.pressed.connect(feedback.request_quit)
	hideout_music.stream = make_hideout_music()
	hideout_music.play()
	campaign.in_hideout = true
	navigation.item_selected.connect(open_module)
	%StartHunt.pressed.connect(hunt_requested.emit)
	%Practice.pressed.connect(practice_requested.emit)
	campaign.campaign_changed.connect(refresh.unbind(1))
	navigation.select(0)
	open_module(0)
	navigation.grab_focus()

func make_hideout_music() -> AudioStreamInteractive:
	var intro := HIDEOUT_INTRO.duplicate() as AudioStreamOggVorbis
	var main_loop := HIDEOUT_LOOP.duplicate() as AudioStreamOggVorbis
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
	music.add_transition(0, 1, AudioStreamInteractive.TRANSITION_FROM_TIME_END,
		AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_DISABLED, 0.0)
	return music

func _exit_tree() -> void:
	if is_instance_valid(campaign):
		campaign.in_hideout = false

func open_module(index: int) -> void:
	if module:
		host.remove_child(module)
		module.queue_free()
	module = MODULES[index].instantiate() as HideoutModule
	host.add_child(module)
	refresh()

func refresh() -> void:
	var loadout := StartingLoadout.new(campaign.data.profile, campaign.current_rank(), campaign.data.campaign.starting_loadout)
	var chapter := campaign.preferred_chapter()
	%Career.display(campaign.data.profile.hunter_xp, campaign.current_rank(), campaign.next_rank())
	var blocking: String = loadout.problem if chapter else "No unlocked chapter."

	%StartHunt.disabled = not blocking.is_empty()
	%StartHunt.text = "Ride to %s" % chapter.town_name if chapter and not chapter.town_name.is_empty() else "Ride out"
	if resume_chapter:
		%StartHunt.disabled = false
		%StartHunt.text = "Resume %s" % resume_chapter.display_name
	if module:
		module.display(campaign, loadout)
