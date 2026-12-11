class_name RunHUD
extends PanelContainer

## Town header: mode and place, the next milestone, HP and this run's Money.
## Money shown here is the current run's only; nothing carries past the run.
@onready var town_label: Label = %TownName
@onready var hp_label: Label = %HPLabel
@onready var hp_bar: ProgressBar = %HPBar
@onready var money_label: Label = %MoneyLabel
var milestone_label: Label

func _ready() -> void:
	for label: Label in [town_label]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	#milestone_label = Label.new()
	#milestone_label.name = "Milestone"
	#milestone_label.unique_name_in_owner = true
	#milestone_label.theme_type_variation = &"MutedLabel"
	#milestone_label.clip_text = true
	#milestone_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	#milestone_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	#milestone_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	#milestone_label.mouse_filter = Control.MOUSE_FILTER_PASS
	#town_label.add_sibling(milestone_label)
	#milestone_label.owner = self

func display(data: RunData) -> void:
	town_label.text = location(data)
	#milestone_label.text = milestone(data)
	#milestone_label.tooltip_text = milestone_detail(data)
	#town_label.tooltip_text = milestone_label.tooltip_text
	hp_label.text = "%d/%d" % [data.hp, data.max_hp]
	hp_bar.max_value = data.max_hp
	hp_bar.value = data.hp
	money_label.text = str(data.money)

## "Chapter 2 - Dustwater" or "Last Stand - Cycle 3".
static func location(data: RunData) -> String:
	if data.stand:
		return "Last Stand  -  Cycle %d" % data.stand.cycle
	if not data.chapter:
		return "Town"
	var town := data.chapter.town_name if not data.chapter.town_name.is_empty() else "Town"
	return "%s  -  %s" % [data.chapter.display_name, town] if not data.chapter.display_name.is_empty() else town

## Campaign: elite and boss progress. Last Stand: encounter number and next milestone.
static func milestone(data: RunData) -> String:
	if data.stand:
		return data.stand.milestone_text(data)
	if not data.chapter or not data.chapter.gang_leader:
		return ""
	var boss := "Boss down" if data.boss_completed else ("Boss ready" if data.preparation_complete else "Boss locked")
	return "Elites %d/%d  -  %s" % [data.defeated_lieutenant_ids.size(), data.lieutenants.size(), boss]

static func milestone_detail(data: RunData) -> String:
	if data.stand:
		return "Encounters cleared this run: %d" % data.stand.stat("encounters_cleared")
	if not data.chapter or not data.chapter.gang_leader:
		return ""
	var lines := PackedStringArray()
	for elite in data.lieutenants:
		lines.append("Elite %s: %s" % [elite.display_name, "defeated" if elite.id in data.defeated_lieutenant_ids else "after %d bounties" % elite.enemy.required_bounty_wins])
	lines.append("Boss %s: after every elite" % data.chapter.gang_leader.display_name)
	return "\n".join(lines)
