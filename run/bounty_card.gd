class_name BountyCard
extends PanelContainer

const PortraitArt := preload("res://run/bounty_portrait_art.gd")

@export var bounty: BountyData

@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %NameLabel
@onready var health_point_label: Label = %HealthPointLabel
@onready var reward_money_label: Label = %RewardMoneyLabel
@onready var objective_label: Label = %ObjectiveLabel
@onready var status_label: Label = %StatusLabel
@onready var details_label: Label = %DetailsLabel
@onready var description_label: Label = %DescriptionLabel

var _lock_threshold := 0
var _unowned_available := true
var _reward := 0
var _enemy: EnemyDefinition
var _difficulty := ""
var _objective := ""
var _objective_detail := ""
var _base_tooltip := ""
var _run: RunData

func display_encounter(contract: BountyData, run: RunData) -> void:
	display(contract, 0, true, run.contract_reward(contract), run.encounter_enemy(contract), run.encounter_difficulty(contract), run)

func _ready() -> void:
	if bounty:
		display(bounty, _lock_threshold, _unowned_available, _reward, _enemy, _difficulty, _run)

## enemy and difficulty describe the encounter actually fought (e.g. a Veteran
## lieutenant); they default to the contract's own enemy and label.
func display(contract: BountyData, lock_threshold: int = 0, unowned_available := true, reward := 0,
		enemy: EnemyDefinition = null, difficulty := "", run: RunData = null) -> void:
	if bounty != contract:
		_objective = ""
		_objective_detail = ""
	bounty = contract
	_run = run
	_reward = reward
	_enemy = enemy if enemy else contract.enemy
	_difficulty = difficulty if not difficulty.is_empty() else contract.difficulty
	_lock_threshold = lock_threshold
	_unowned_available = unowned_available
	if not is_node_ready():
		return

	portrait.texture = PortraitArt.for_contract(contract, _enemy, run)
	var members := contract.group(_enemy)
	name_label.text = (run.encounter_name(contract) if run else contract.display_name) if members.size() > 1 else _enemy.title
	description_label.text = _enemy.description
	description_label.visible = not _enemy.description.is_empty()

	health_point_label.text = "HP " + " + ".join(PackedStringArray(members.map(func(e: EnemyDefinition) -> String: return str(e.max_hp))))
	reward_money_label.text = str(reward)
	reward_money_label.visible = reward > 0
	reward_money_label.get_node("../Money").visible = reward > 0
	status_label.text = lock_reason(contract, run) if run else ("Complete %d hunts" % lock_threshold if lock_threshold > 0 else "")
	status_label.visible = not status_label.text.is_empty()
	tooltip_text = "%s\n%s\n%s\nReward: $%d" % [
		name_label.text, _difficulty, health_point_label.text,
		reward]
	if members.size() > 1:
		tooltip_text += "\nWith " + ", ".join(PackedStringArray(members.slice(1).map(func(e: EnemyDefinition) -> String: return e.title)))
	if not _enemy.description.is_empty():
		tooltip_text += "\n" + _enemy.description
	_base_tooltip = tooltip_text
	if run:
		var objective: BountyObjectiveData = run.offer_objectives.get(contract.id)
		set_objective("%s (+$%d)" % [objective.title, objective.bonus_money] if objective else "",
			objective.description if objective else "")
	else:
		set_objective(_objective, _objective_detail)

## Objective heading and explanation belong to separate labels on the card.
## May be called before the card enters the tree.
func set_objective(objective: String, detail: String) -> void:
	_objective = objective
	_objective_detail = detail
	if not is_node_ready():
		return
	objective_label.text = objective
	objective_label.visible = not objective.is_empty()
	details_label.text = detail
	details_label.visible = not detail.is_empty()
	tooltip_text = _base_tooltip
	for text in [objective, detail, status_label.text]:
		if not text.is_empty():
			tooltip_text += "\n" + text

static func elite_progress(target: BountyData, run: RunData) -> String:
	if target.id in run.defeated_lieutenant_ids:
		return "Defeated"
	if run.stand:
		return "Encounter %d" % (run.stand.elite_position(run.lieutenants.find(target)) + 1)
	var required := target.enemy.required_bounty_wins
	return "★ %d/%d" % [mini(run.regular_bounty_wins, required), required]

static func lock_reason(target: BountyData, run: RunData) -> String:
	if run.can_hunt(target):
		return ""
	if target in run.lieutenants:
		var progress := elite_progress(target, run)
		if run.stand or target.id in run.defeated_lieutenant_ids:
			return progress
		return "Complete normal bounties · " + progress
	if target == run.chapter.gang_leader:
		if run.stand:
			return "Encounter %d" % run.stand.config.cycle.size()
		return "Defeat all elites · %d/%d" % [run.defeated_lieutenant_ids.size(), run.lieutenants.size()]
	return "Unavailable"
