class_name HuntersHideout
extends Control

const HIDEOUT_INTRO := preload("uid://dyfnmgitfhw34") # res://sounds/music/hideout_intro.ogg
const HIDEOUT_LOOP := preload("uid://bw4gs8u4qmfn5")  # res://sounds/music/hideout_loop.ogg

## Continue the unfinished Campaign, or start / replay one when there is none.
signal hunt_requested
## Start a new Campaign over an unfinished one (already confirmed by the player).
signal new_campaign_requested
## Continue the suspended Last Stand, or start a new one.
signal last_stand_requested

# F6 preview uses a fresh profile with disk writes disabled.
class PreviewCampaign extends CampaignManager:
	func _ready() -> void:
		storage = SaveManager.new()
		storage.writable = false
		data = CampaignData.new()
		if not chapters.is_empty():
			data.profile.unlocked_chapter_ids.append(chapters[0].id)
		sync_unlocks()
		data.changed.connect(persist)

@export var pages: Array[PackedScene]


var resume_chapter: ChapterData
var campaign: CampaignManager
@onready var navigation: TabBar = %Navigation
@onready var host: MarginContainer = %ModuleContainer
@onready var hideout_music: AudioStreamPlayer = %HideoutMusic
@onready var module: HideoutModule = %Campaign
@onready var last_stand_button: Button = %LastStand
@onready var new_campaign_button: Button = %NewCampaign
@onready var confirm_new_campaign: ConfirmationDialog = %ConfirmNewCampaign

func _ready() -> void:
	if not campaign:
		campaign = PreviewCampaign.new()
		add_child(campaign)
	var feedback := FeedbackManager
	%GiveFeedback.visible = feedback.playtest_mode
	%GiveFeedback.pressed.connect(feedback.open_questionnaire)
	%Quit.pressed.connect(feedback.request_quit)
	hideout_music.stream = make_hideout_music()
	hideout_music.play()
	campaign.in_hideout = true
	navigation.tab_changed.connect(open_module)
	%StartHunt.pressed.connect(hunt_requested.emit)
	last_stand_button.pressed.connect(last_stand_requested.emit)
	confirm_new_campaign.confirmed.connect(new_campaign_requested.emit)
	new_campaign_button.pressed.connect(ask_new_campaign)
	campaign.campaign_changed.connect(refresh.unbind(1))
	refresh()
	navigation.grab_focus()

func ask_new_campaign() -> void:
	var chapter := campaign.unfinished_chapter()
	confirm_new_campaign.dialog_text = "Your unfinished Campaign%s will be lost.\nPermanent unlocks and Hunt Rank are kept." % (
		" in %s" % chapter.display_name if chapter else "")
	confirm_new_campaign.popup_centered()

const LAST_STAND_REQUIREMENT := "Complete Chapter 3"

static func last_stand_unlocked(manager: CampaignManager) -> bool:
	return BuildConfig.allows_last_stand() and "last_stand" in manager.data.profile.unlock_flags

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
	if index < 0 or index >= pages.size() or not pages[index]:
		return
	host.remove_child(module)
	module.queue_free()
	module = pages[index].instantiate() as HideoutModule
	host.add_child(module)
	# New Campaign and Last Stand belong to the Hunts page.
	%Modes.visible = index == 0
	refresh()

func refresh() -> void:
	var loadout := StartingLoadout.new(campaign.data.profile, campaign.current_rank(), campaign.data.campaign.starting_loadout)
	var chapter: ChapterData = campaign.chapters[0] if not campaign.chapters.is_empty() else null
	%Career.display(campaign.data.profile.hunter_xp, campaign.current_rank(), campaign.next_rank())
	var notice := loadout.notice if not loadout.notice.is_empty() else campaign.loadout_notice
	%Status.visible = navigation.current_tab == 0 and not notice.is_empty()
	%Status.text = notice
	%Status.tooltip_text = notice
	var blocking: String = loadout.problem if chapter else "No chapters."

	%StartHunt.disabled = not blocking.is_empty()
	%StartHunt.text = "Replay Campaign" if campaign.data.profile.campaign_victories > 0 else "New Campaign"
	%StartHunt.tooltip_text = blocking if not blocking.is_empty() else "Start the story from Chapter 1."
	if resume_chapter:
		%StartHunt.disabled = false
		%StartHunt.text = "Continue"
		%StartHunt.tooltip_text = campaign_status(campaign)
	if campaign is PreviewCampaign:
		%StartHunt.disabled = true
		%StartHunt.tooltip_text = "Run the full game to start a campaign."
	if last_stand_button:
		var saved := campaign.data.last_stand
		var unlocked := last_stand_unlocked(campaign)
		last_stand_button.visible = BuildConfig.allows_last_stand()
		last_stand_button.disabled = campaign is PreviewCampaign or not unlocked or (not loadout.problem.is_empty() and not saved)
		last_stand_button.text = "Resume Last Stand" if saved and unlocked else "Last Stand"
		last_stand_button.tooltip_text = last_stand_status(campaign)
	if new_campaign_button:
		new_campaign_button.visible = resume_chapter != null
		new_campaign_button.disabled = not blocking.is_empty()
	if module:
		module.display(campaign, loadout)
