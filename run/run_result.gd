class_name RunResult
extends NinePatchRect

signal retry_requested
signal hideout_requested

@export var victory_jingle: AudioStream = preload("uid://dhiyswmvwc1w6")  # res://sounds/music/results/victory.ogg
@export var defeat_jingle: AudioStream = preload("uid://dsaa3eawprwat")  # res://sounds/music/results/defeated.ogg

const VICTORY_COLOR := Color(0.77, 0.58, 0.29)
const DEFEAT_COLOR := Color(0.63, 0.31, 0.30)

var displayed := false
## Chapters in the Campaign, for the completion figure.
var chapter_count := BuildConfig.max_chapter

func _ready() -> void:
	var feedback := FeedbackManager
	%GiveFeedback.visible = feedback.playtest_mode
	%GiveFeedback.pressed.connect(feedback.open_questionnaire)

## Buttons ignore input for a moment after the screen opens, so a click or key
## still meant for the fight cannot skip the result (e.g. retry straight into town).
const INPUT_GRACE_SECONDS := 0.8

func _guard_buttons() -> void:
	if not is_inside_tree():
		return
	for button: Button in [%Retry, %Return]:
		button.disabled = true
	await get_tree().create_timer(INPUT_GRACE_SECONDS).timeout
	if not is_inside_tree():
		return
	for button: Button in [%Retry, %Return]:
		button.disabled = false
	if focus_target and focus_target.is_visible_in_tree():
		focus_target.grab_focus()

var focus_target: Button

func display(data: RunData) -> void:
	if displayed:
		return
	displayed = true
	var won := data.status == RunData.Status.VICTORY
	var accent := VICTORY_COLOR if won else DEFEAT_COLOR
	%Subtitle.add_theme_color_override("font_color", accent)
	%Retry.pressed.connect(retry_requested.emit, CONNECT_ONE_SHOT)
	%Return.pressed.connect(hideout_requested.emit, CONNECT_ONE_SHOT)
	%Return.text = "Return to Hideout"
	_guard_buttons()
	if data.stand:
		show_last_stand(data)
	elif data.campaign_complete:
		show_campaign_victory(data)
	else:
		show_campaign_run(data, won)
	play_jingle(won)

## Campaign defeat (or a single-chapter victory): retry from the chapter checkpoint.
func show_campaign_run(data: RunData, won: bool) -> void:
	%Subtitle.text = "VICTORY" if won else "- DEFEAT -"
	captions("STAGE", "BOUNTIES", "DURATION")
	var stage := data.total_hunt_stages + 1 if won else mini(data.hunt_stage, data.total_hunt_stages + 1)
	%Progress.text = "%d / %d" % [stage, data.total_hunt_stages + 1]
	%Bounties.text = "%d" % data.contracts_completed
	%Duration.text = "%s" % format_duration(data.elapsed_seconds)
	show_money(data)
	%DefeatedBy.visible = not won
	%DefeatedBy.text = "%s  -  Defeated by  %s" % [data.chapter.display_name, opponent(data)]
	show_signature(data)
	%Retry.text = "Retry Chapter"
	%Retry.tooltip_text = "Restart %s from its checkpoint: Money, HP and inventory as the chapter began, with new bounties and stock." % data.chapter.display_name
	if data.help_next:
		%DefeatedBy.text += "\nThe Doctor will help on your next try: +%d Max HP this chapter." % data.economy.retry_help_max_hp
	focus_target = %Return if won else %Retry

## Chapter 6 complete: the Campaign summary and what it unlocked for good.
func show_campaign_victory(data: RunData) -> void:
	%Subtitle.text = "CAMPAIGN COMPLETE"
	captions("CHAPTERS", "BOUNTIES", "DURATION")
	%Progress.text = "%d / %d" % [chapter_count, chapter_count]
	%Bounties.text = "%d" % data.contracts_completed
	%Duration.text = "%s" % format_duration(data.elapsed_seconds)
	show_money(data)
	%DefeatedBy.visible = true
	%DefeatedBy.text = "All Gang Leaders defeated."
	show_progression(data)
	%Retry.text = "Hunt Again"
	%Retry.tooltip_text = "Replay the Campaign from Chapter 1. Unlocks and Hunt Rank are kept."
	if BuildConfig.is_demo:
		%Subtitle.text = "DEMO COMPLETE"
		%DefeatedBy.text = "Thanks for playing Six Bullets to Midnight!"
		%Retry.text = "Replay Demo"
	focus_target = %Return

## Last Stand over: encounters, bosses, personal best, Hunt XP, ranks and unlocks.
func show_last_stand(data: RunData) -> void:
	var stats := data.stand.final_summary if not data.stand.final_summary.is_empty() else data.stand.summary()
	%Subtitle.text = "- LAST STAND OVER -"
	captions("ENCOUNTERS", "BOSSES", "BEST")
	%Progress.text = "%d" % int(stats.encounters_cleared)
	%Bounties.text = "%d" % int(stats.bosses_defeated)
	var best := int(stats.get("personal_best", stats.encounters_cleared))
	var record := int(stats.encounters_cleared) > int(stats.get("previous_best", 0))
	%Duration.text = "%d NEW" % best if record else "%d" % best
	%Duration.tooltip_text = "Personal best: encounters cleared in one Last Stand."
	%EarnedMoney.text = "+%d Hunt XP  ·  $%d earned" % [int(stats.hunt_xp_earned), int(stats.money_earned)]
	%EarnedMoney.tooltip_text = "Run Money and inventory are gone. Hunt XP and unlocks are kept."
	%DefeatedBy.visible = true
	%DefeatedBy.text = "Cycle %d  -  Defeated by  %s  -  %s" % [int(stats.cycle), opponent(data), format_duration(data.elapsed_seconds)]
	show_progression(data)
	%Retry.text = "Hunt Again"
	%Retry.tooltip_text = "Start a fresh Last Stand."
	focus_target = %Retry

func captions(first: String, second: String, third: String) -> void:
	%StageCaption.text = first
	%BountiesCaption.text = second
	%DurationCaption.text = third

func show_money(data: RunData) -> void:
	%RewardsHeading.text = "- EARNINGS -"
	%EarnedMoney.text = "$%d earned this run" % data.money_earned
	%EarnedMoney.tooltip_text = "Unspent Money expires at the end of the run."
	var xp := 0
	for amount: int in data.xp_breakdown.values():
		xp += amount
	if xp > 0:
		%EarnedMoney.text += "  ·  +%d Hunt XP" % xp

static func opponent(data: RunData) -> String:
	return data.final_opponent if not data.final_opponent.is_empty() else "Unknown"

## The signature panel shows rank increases and new permanent unlocks instead.
func show_progression(data: RunData) -> void:
	%SignatureHeading.text = "- RANKS & UNLOCKS -"
	%SignatureIcons.set_pattern([])
	%SignatureIcons.visible = false
	var text := progression_summary(data)
	%SignatureName.text = text
	%SignatureName.tooltip_text = progression_summary(data, 99)
	%SignatureName.clip_text = true
	%SignatureName.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	%SignatureName.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%SignatureName.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## "Rank Gunslinger  ·  New: Fire Round, Snake Fang +2" (at most limit names).
static func progression_summary(data: RunData, limit := 3) -> String:
	var parts := PackedStringArray()
	if not data.ranks_gained.is_empty():
		parts.append("Rank %s" % data.ranks_gained.back().display_name)
	var names := PackedStringArray()
	# The last boss's Trick is the headline of a finished Campaign.
	if "reverse_spin" in data.new_trick_ids:
		names.append("Reverse Spin")
	for pair: Array in [[Collection.Kind.AMMUNITION, data.new_ammunition_ids], [Collection.Kind.TRINKET, data.new_trinket_ids],
			[Collection.Kind.REVOLVER, data.new_revolver_ids], [Collection.Kind.TRICK, data.new_trick_ids]]:
		for id: String in pair[1]:
			var item := Collection.find(pair[0], id)
			if item and Collection.title_of(item) not in names:
				names.append(Collection.title_of(item))
	if not names.is_empty():
		var shown := names.slice(0, limit)
		var more := names.size() - shown.size()
		parts.append("New: %s%s" % [", ".join(shown), " +%d" % more if more > 0 else ""])
	return "  ·  ".join(parts) if not parts.is_empty() else "No new ranks or unlocks"

static func format_duration(seconds: float) -> String:
	var elapsed := maxi(0, floori(seconds))
	return "%02d:%02d:%02d" % [int(elapsed / 3600), int(elapsed / 60) % 60, elapsed % 60]

func show_signature(data: RunData) -> void:
	var best: ComboDefinition
	var count := 0
	for combo: ComboDefinition in ComboResolver.ACTIVE_COMBOS.combos:
		var activations: int = data.combo_activations.get(combo.id, 0)
		if activations > count:
			best = combo
			count = activations
	if best:
		%SignatureName.text = "%s  x%d" % [best.title, count]
		%SignatureIcons.set_pattern(best.pattern)
	else:
		%SignatureName.text = "None"
		%SignatureIcons.set_pattern([])

func play_jingle(won: bool) -> void:
	var music: Variant = get_node_or_null("/root/Music")
	if music:
		await music.fade_out_for_result()
	if not is_inside_tree():
		return
	%Jingle.stream = victory_jingle if won else defeat_jingle
	if %Jingle.stream:
		%Jingle.play()

func _exit_tree() -> void:
	var player := get_node_or_null("Jingle") as AudioStreamPlayer
	if player:
		player.stop()
