class_name BountyBoard
extends PanelContainer

signal contract_selected(contract: BountyData)
const ROW := preload("res://run/bounty_row.tscn")

@onready var card: BountyCard = %DetailCard

var _chosen: BountyData
var _data: RunData
var _rows: Dictionary[BountyData, Button] = {}
var _group := ButtonGroup.new()

func display(data: RunData, offers: Array[BountyData], boss: BountyData) -> void:
	_data = data
	var previous := card.bounty
	for row in _rows.values():
		row.get_parent().remove_child(row)
		row.queue_free()
	_rows.clear()
	add_row(boss, %BossRows)
	for target in data.lieutenants:
		add_row(target, %EliteRows)
	for target in offers:
		add_row(target, %NormalRows)
	var heading: Label = %NormalRows.get_node("../Heading")
	heading.text = "Normal · %d/%d" % [data.regular_bounty_wins, data.chapter.regular_limit]
	if data.stand:
		heading.text = "Normal · Cycle %d" % data.stand.cycle
		heading.tooltip_text = data.stand.milestone_text(data)
	elif offers.is_empty():
		heading.text += " · All leads collected"
	var first_available: BountyData
	for target in _rows:
		if previous and target.id == previous.id:
			preview(target)
			return
		if not first_available and data.can_hunt(target):
			first_available = target
	preview(first_available if first_available else boss)

func add_row(target: BountyData, slot: Container) -> void:
	var row := ROW.instantiate() as Button
	slot.add_child(row)
	_rows[target] = row
	row.button_group = _group
	var enemy := _data.encounter_enemy(target)
	row.get_node("Line/Summary/Name").text = _data.encounter_name(target)
	var rewards := str(_data.contract_reward(target))
	row.get_node("Line/Summary/Stats/Rewards").text = rewards
	var difficulty: Label = row.get_node("Line/Summary/Stats/Difficulty")
	difficulty.text = _data.encounter_difficulty(target)
	match difficulty.text:
		"Hard": difficulty.add_theme_color_override("font_color", Color("9e2f2fff"))
		"Easy": difficulty.add_theme_color_override("font_color", Color("#58bba7"))
	var progress: Label = row.get_node("Line/Summary/Stats/Progress")
	progress.visible = target in _data.lieutenants
	if progress.visible:
		progress.text = elite_progress(target)
	row.tooltip_text = "%s · %s\n$%s %s" % [_data.encounter_name(target), _data.encounter_difficulty(target), rewards, progress.text]
	row.accessibility_name = row.tooltip_text
	row.pressed.connect(select.bind(target))

func elite_progress(target: BountyData) -> String:
	return BountyCard.elite_progress(target, _data)

func lock_reason(target: BountyData) -> String:
	return BountyCard.lock_reason(target, _data)

func preview(target: BountyData) -> void:
	_rows[target].button_pressed = true
	card.display_encounter(target, _data)

## A row click: show the contract and take it when it can be hunted. A locked
## contract clears the choice, so Start Hunt always matches the card on view.
func select(target: BountyData) -> void:
	preview(target)
	if _data.can_hunt(target):
		_accept(target)
	elif _chosen:
		_chosen = null
		contract_selected.emit(null)

func mark_chosen(target: BountyData) -> void:
	_chosen = target

func _accept(target: BountyData) -> void:
	if _data.can_hunt(target):
		mark_chosen(target)
		contract_selected.emit(target)
