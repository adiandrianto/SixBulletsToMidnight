class_name RunResult
extends NinePatchRect

signal retry_requested
signal hideout_requested

@export var victory_jingle: AudioStream = preload("uid://dhiyswmvwc1w6")  # res://sounds/music/results/victory.ogg
@export var defeat_jingle: AudioStream = preload("uid://dsaa3eawprwat")  # res://sounds/music/results/defeated.ogg

const VICTORY_COLOR := Color(0.77, 0.58, 0.29)
const DEFEAT_COLOR := Color(0.63, 0.31, 0.30)

var displayed := false

func _ready() -> void:
	var feedback := FeedbackManager
	%GiveFeedback.visible = feedback.playtest_mode
	%GiveFeedback.pressed.connect(feedback.open_questionnaire)

func display(data: RunData) -> void:
	if displayed:
		return
	displayed = true
	var won := data.status == RunData.Status.VICTORY
	var accent := VICTORY_COLOR if won else DEFEAT_COLOR
	%Subtitle.add_theme_color_override("font_color", accent)
	%Subtitle.text = "VICTORY" if won else "- DEFEAT -"

	var stage := data.total_hunt_stages + 1 if won else mini(data.hunt_stage, data.total_hunt_stages + 1)
	%Progress.text = "%d / %d" % [stage, data.total_hunt_stages + 1]
	%Bounties.text = "%d" % data.contracts_completed
	%Duration.text = "%s" % format_duration(data.elapsed_seconds)
	%EarnedMoney.text = "$%d earned this run" % data.money_earned
	%EarnedMoney.tooltip_text = "Unspent Money expires at the end of the run."
	if data.early_bonus_paid != Vector2i.ZERO:
		%EarnedMoney.text += "  ·  before midnight +$%d, +%d XP" % [data.early_bonus_paid.x, data.early_bonus_paid.y]
	%DefeatedBy.visible = not won
	%DefeatedBy.text = "Defeated by  %s" % (data.final_opponent if not data.final_opponent.is_empty() else "Unknown")
	show_signature(data)
	%Retry.pressed.connect(retry_requested.emit, CONNECT_ONE_SHOT)
	%Return.pressed.connect(hideout_requested.emit, CONNECT_ONE_SHOT)
	(%Return if won else %Retry).grab_focus()
	play_jingle(won)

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
