class_name BountyBoard
extends PanelContainer

signal contract_selected(contract: BountyData)
const CARD := preload("uid://ctec7cyga7aum")  # res://run/bounty_card.tscn

var _boss: BountyData
var _data: RunData
@onready var leader_button: Button = %LeaderButton
@onready var confirm: ConfirmationDialog = %ShowdownConfirm
@onready var midnight_clock: MidnightClock = %MidnightClock
@onready var clock_next: Label = %ClockNext

func _ready() -> void:
	leader_button.pressed.connect(_on_leader_pressed)
	confirm.confirmed.connect(_on_showdown_confirmed)

func display(data: RunData, offers: Array[BountyData], boss: BountyData) -> void:
	for child in %Cards.get_children():
		%Cards.remove_child(child)
		child.queue_free()
	_boss = boss
	_data = data
	var done := mini(data.hunt_stage - 1, data.total_hunt_stages)
	%Leader.text = "Gang showdown, %d of %d hunts prepared" % [done, data.total_hunt_stages]
	midnight_clock.display(data)
	var next := data.chapter.next_midnight_modifier(data.hours_passed) if data.midnight_clock else null
	clock_next.visible = data.midnight_clock
	if data.midnight_clock:
		%Leader.text += "  ·  " + ("MIDNIGHT" if data.hours_left == 0 else "midnight in %d" % data.hours_left)
		clock_next.text = "Next hunt: %s gains %s" % [boss.display_name, next.title] if next else "Midnight: no more hunts"
	# The showdown is always available while the run is active.
	leader_button.disabled = data.status != RunData.Status.ACTIVE
	# Early showdowns open a prompt; a finished preparation starts at once.
	leader_button.set_meta(&"sfx", &"" if data.preparation_complete else &"showdown_prompt")
	var names := PackedStringArray()
	for member in data.showdown_roster():
		names.append(member.display_name)
	leader_button.text = "Ride to the showdown: %s" % ", ".join(names)
	leader_button.tooltip_text = "Showdown roster: %s\nGang Leader HP %d" % [", ".join(names), boss.enemy.max_hp]
	var standing := PackedStringArray()
	for i in data.lieutenants.size():
		var lieutenant := data.lieutenants[i]
		var stage: int = data.chapter.lieutenant_hunt_stages[i] if i < data.chapter.lieutenant_hunt_stages.size() else 0
		var down := lieutenant.id in data.defeated_lieutenant_ids
		standing.append("%s (hunt %d) %s" % [lieutenant.display_name, stage, "✗ defeated" if down else "standing"])
	leader_button.tooltip_text += "\nLieutenants: " + (", ".join(standing) if not standing.is_empty() else "none")
	if data.economy:
		var prize := data.economy.reward_for(boss, data.chapter)
		for member in data.surviving_lieutenants():
			prize += data.economy.reward_for(member, data.chapter, true)
		leader_button.tooltip_text += "\nShowdown reward on full victory: $%d" % prize.y
	leader_button.tooltip_text += "\nDefeat a lieutenant in its hunt to remove it from the showdown."
	if data.midnight_clock:
		leader_button.tooltip_text += "\n" + clock_summary(data)
	%Available.text = "Preparation is over. Only the showdown remains." if data.preparation_complete else "Contracts on the board"
	%Available.visible = data.preparation_complete or not offers.is_empty()
	for contract in offers:
		var card := add_card(%Cards, contract, 0, data.owned_trinkets.size() < TrinketManager.ITEMS.size())
		if contract in data.lieutenants:
			card.add_detail("Lieutenant hunt · leaves the showdown if defeated")
		if data.is_veteran(contract):
			card.add_detail(data.chapter.veteran_variant.describe(contract))
		if next:
			# Every hunt costs an hour: show what it hands the Gang Leader.
			card.add_detail("+1 hour · %s gains %s" % [boss.display_name, next.title])
			card.tooltip_text += "\n%s: %s" % [next.title, next.description]
		var objective: BountyObjectiveData = data.offer_objectives.get(contract.id)
		if objective:
			card.add_detail("%s · +$%d" % [objective.title, objective.bonus_money])
			card.tooltip_text += "\n" + objective.description

func add_card(slot: Container, contract: BountyData, lock_threshold: int, unowned_available := true) -> BountyCard:
	var card := CARD.instantiate() as BountyCard
	slot.add_child(card)
	if not _data:
		card.display(contract, lock_threshold, unowned_available)
	else:
		# Cards show the encounter actually fought: Veteran HP, label and pay.
		card.display(contract, lock_threshold, unowned_available, _data.contract_reward(contract),
			_data.encounter_enemy(contract), _data.encounter_difficulty(contract))
	card.selected.connect(contract_selected.emit)
	return card

func _on_leader_pressed() -> void:
	if not _boss or leader_button.disabled:
		return
	if _data and _data.preparation_complete:
		contract_selected.emit(_boss)
		return
	var survivors := _data.surviving_lieutenants().size() if _data else 0
	confirm.dialog_text = "Preparation is not finished (%d/%d hunts). Face %s with %d lieutenant%s now? Win or lose, the run ends." % [
		mini(_data.hunt_stage - 1, _data.total_hunt_stages), _data.total_hunt_stages,
		_boss.display_name, survivors, "" if survivors == 1 else "s"]
	if _data and _data.midnight_clock:
		confirm.dialog_text += "\n\n" + clock_summary(_data)
	confirm.popup_centered()

func _on_showdown_confirmed() -> void:
	if _boss and not leader_button.disabled:
		contract_selected.emit(_boss)


## What the Gang Leader brings at this hour, and what riding out now pays.
static func clock_summary(data: RunData) -> String:
	var gains := PackedStringArray()
	for modifier in data.midnight_modifiers():
		gains.append(modifier.title)
	var leader := data.chapter.gang_leader.display_name if data.chapter.gang_leader else "Gang Leader"
	var text := "%s at this hour: %s" % [leader, ", ".join(gains) if not gains.is_empty() else "no advantages yet"]
	var bonus := data.early_showdown_bonus()
	if bonus != Vector2i.ZERO:
		text += "\nWin before midnight: +$%d, +%d XP (%d hour%s left)" % [bonus.x, bonus.y, data.hours_left, "" if data.hours_left == 1 else "s"]
	return text
