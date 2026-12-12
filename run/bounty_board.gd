class_name BountyBoard
extends PanelContainer

signal contract_selected(contract: BountyData)
const ROW := preload("res://run/bounty_row.tscn")

@onready var card: BountyCard = %DetailCard

var _chosen: BountyData
var _data: RunData
var _rows: Dictionary[BountyData, Button] = {}
var _group := ButtonGroup.new()

func _ready() -> void:
	card.selected.connect(_accept)
	# The last huntable row clicked is the chosen contract; no separate button.
	card.accept_button.hide()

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
	row.get_node("Line/Summary/Name").text = enemy.title
	var prizes := BountyCard.prizes_for(target, _data)
	var rewards := str(_data.contract_reward(target))
	for prize in prizes:
		rewards += " " + prize.replace("Ammo Pack", "Ammo")
	row.get_node("Line/Summary/Stats/Rewards").text = rewards
	row.get_node("Line/Summary/Stats/Difficulty").text = _data.encounter_difficulty(target)
	var progress: Label = row.get_node("Line/Summary/Stats/Progress")
	progress.visible = target in _data.lieutenants
	if progress.visible:
		progress.text = elite_progress(target)
	row.tooltip_text = "%s · %s\n$%s %s" % [enemy.title, _data.encounter_difficulty(target), rewards, progress.text]
	row.accessibility_name = row.tooltip_text
	row.pressed.connect(select.bind(target))

func elite_progress(target: BountyData) -> String:
	if target.id in _data.defeated_lieutenant_ids:
		return "Defeated"
	if _data.stand:
		return "Encounter %d" % (_data.stand.elite_position(_data.lieutenants.find(target)) + 1)
	var required := target.enemy.required_bounty_wins
	return "★ %d/%d" % [mini(_data.regular_bounty_wins, required), required]

func lock_reason(target: BountyData) -> String:
	if _data.can_hunt(target):
		return ""
	if target in _data.lieutenants:
		var progress := elite_progress(target)
		if _data.stand or target.id in _data.defeated_lieutenant_ids:
			return progress
		return "Complete normal bounties · " + progress
	if target == _data.chapter.gang_leader:
		if _data.stand:
			return "Encounter %d" % _data.stand.config.cycle.size()
		return "Defeat all elites · %d/%d" % [_data.defeated_lieutenant_ids.size(), _data.lieutenants.size()]
	return "Unavailable"

func preview(target: BountyData) -> void:
	_rows[target].button_pressed = true
	card.display(target, 0, true, _data.contract_reward(target), _data.encounter_enemy(target), _data.encounter_difficulty(target), _data)
	var tier := "Normal"
	if target == _data.chapter.gang_leader:
		tier = "Boss"
	elif target in _data.lieutenants:
		tier = "Elite"
	card.add_detail(tier if target.fighting_style.is_empty() else "%s · %s" % [tier, target.fighting_style])
	var objective: BountyObjectiveData = _data.offer_objectives.get(target.id)
	if objective:
		card.add_detail("%s (+$%d)\n%s" % [objective.title, objective.bonus_money, objective.description])
	card.set_status(lock_reason(target))
	card.accept_button.text = "CONTRACT SELECTED" if target == _chosen else "TAKE CONTRACT"
	card.accept_button.disabled = card.accept_button.disabled or target == _chosen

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
	if card.bounty == target:
		card.accept_button.text = "CONTRACT SELECTED"
		card.accept_button.disabled = true

func _accept(target: BountyData) -> void:
	if _data.can_hunt(target):
		mark_chosen(target)
		contract_selected.emit(target)
