class_name HuntersHideout
extends Control

## Continue the unfinished Campaign, or start / replay one when there is none.
signal hunt_requested
## Start a new Campaign over an unfinished one (already confirmed by the player).
signal new_campaign_requested
## Continue the suspended Last Stand, or start a new one.
signal last_stand_requested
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
	add_new_campaign_controls()
	add_last_stand_button()
	%Practice.pressed.connect(practice_requested.emit)
	campaign.campaign_changed.connect(refresh.unbind(1))
	navigation.select(0)
	open_module(0)
	navigation.grab_focus()

var last_stand_button: Button

## Always shown; locked (disabled) until Chapter 3 has been completed.
func add_last_stand_button() -> void:
	last_stand_button = Button.new()
	last_stand_button.name = "LastStand"
	last_stand_button.unique_name_in_owner = true
	%StartHunt.add_sibling(last_stand_button)
	%StartHunt.get_parent().move_child(last_stand_button, %StartHunt.get_index())
	last_stand_button.pressed.connect(last_stand_requested.emit)

var new_campaign_button: Button
var confirm_new_campaign: ConfirmationDialog

## "New Campaign" beside Continue, asking before the unfinished Campaign is replaced.
func add_new_campaign_controls() -> void:
	new_campaign_button = Button.new()
	new_campaign_button.name = "NewCampaign"
	new_campaign_button.unique_name_in_owner = true
	new_campaign_button.text = "New Campaign"
	new_campaign_button.tooltip_text = "Start again from Chapter 1. Unlocks and Hunt Rank are kept."
	%StartHunt.add_sibling(new_campaign_button)
	%StartHunt.get_parent().move_child(new_campaign_button, %StartHunt.get_index())
	confirm_new_campaign = ConfirmationDialog.new()
	confirm_new_campaign.name = "ConfirmNewCampaign"
	confirm_new_campaign.title = "Start a new Campaign?"
	confirm_new_campaign.ok_button_text = "Start new Campaign"
	confirm_new_campaign.cancel_button_text = "Keep current"
	add_child(confirm_new_campaign)
	confirm_new_campaign.confirmed.connect(new_campaign_requested.emit)
	new_campaign_button.pressed.connect(ask_new_campaign)

func ask_new_campaign() -> void:
	var chapter := campaign.unfinished_chapter()
	confirm_new_campaign.dialog_text = "Your unfinished Campaign%s will be lost.\nPermanent unlocks and Hunt Rank are kept." % (
		" in %s" % chapter.display_name if chapter else "")
	confirm_new_campaign.popup_centered()

const LAST_STAND_REQUIREMENT := "Complete Chapter 3"

static func last_stand_unlocked(manager: CampaignManager) -> bool:
	return "last_stand" in manager.data.profile.unlock_flags

## One line for the menu: locked requirement, suspended run, or personal best.
static func last_stand_status(manager: CampaignManager) -> String:
	if not last_stand_unlocked(manager):
		return "Locked  -  %s" % LAST_STAND_REQUIREMENT
	var profile := manager.data.profile
	var saved := manager.data.last_stand
	if saved:
		return "Suspended  -  Cycle %d, %d encounters cleared" % [maxi(1, saved.difficulty), saved.encounters_completed]
	if profile.last_stand_runs == 0:
		return "Unlocked  -  endless bounties until defeat"
	return "Best  %d encounters  /  Cycle %d" % [profile.last_stand_personal_best, profile.last_stand_best_cycle]

## One line for the menu: the unfinished chapter, or completion.
static func campaign_status(manager: CampaignManager) -> String:
	var chapter := manager.unfinished_chapter()
	if chapter:
		return "In progress  -  %s, %s" % [chapter.display_name, chapter.town_name]
	var wins := manager.data.profile.campaign_victories
	if wins > 0:
		return "Completed %s" % ("once" if wins == 1 else "%d times" % wins)
	return "Not started"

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
	var chapter: ChapterData = campaign.chapters[0] if not campaign.chapters.is_empty() else null
	%Career.display(campaign.data.profile.hunter_xp, campaign.current_rank(), campaign.next_rank())
	var blocking: String = loadout.problem if chapter else "No chapters."

	%StartHunt.disabled = not blocking.is_empty()
	%StartHunt.text = "Replay Campaign" if campaign.data.profile.campaign_victories > 0 else "New Campaign"
	%StartHunt.tooltip_text = blocking if not blocking.is_empty() else "Start the story from Chapter 1."
	if resume_chapter:
		%StartHunt.disabled = false
		%StartHunt.text = "Continue Campaign"
		%StartHunt.tooltip_text = campaign_status(campaign)
	if last_stand_button:
		var saved := campaign.data.last_stand
		var unlocked := last_stand_unlocked(campaign)
		last_stand_button.visible = true
		last_stand_button.disabled = not unlocked or (not loadout.problem.is_empty() and not saved)
		last_stand_button.text = "Resume Last Stand" if saved and unlocked else "Last Stand"
		last_stand_button.tooltip_text = last_stand_status(campaign)
	if new_campaign_button:
		new_campaign_button.visible = resume_chapter != null
		new_campaign_button.disabled = not blocking.is_empty()
	if module:
		module.display(campaign, loadout)
