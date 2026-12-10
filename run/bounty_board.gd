class_name BountyBoard
extends PanelContainer

signal contract_selected(contract: BountyData)
const CARD := preload("uid://ctec7cyga7aum")  # res://run/bounty_card.tscn

var _boss: BountyData
var _data: RunData
@onready var leader_button: Button = %LeaderButton
@onready var confirm: ConfirmationDialog = %ShowdownConfirm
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
	var payout := data.contract_reward(boss)
	%Leader.text = "%s - Boss $%d" % [boss.display_name, payout]
	leader_button.icon = boss.enemy.portrait
	leader_button.add_theme_constant_override("icon_max_width", 18)
	leader_button.disabled = not data.can_hunt(boss)
	leader_button.text = "Defeat all elites (%d/%d)" % [data.defeated_lieutenant_ids.size(), data.lieutenants.size()] if leader_button.disabled else "Hunt Target"
	if data.stand and leader_button.disabled:
		leader_button.text = "Encounter %d" % data.stand.config.cycle.size()
	for child in %Lieutenants.get_children():
		%Lieutenants.remove_child(child)
		child.queue_free()
	%Lieutenants.size_flags_stretch_ratio = maxf(1, data.lieutenants.size())
	for i in data.lieutenants.size():
		var target := data.lieutenants[i]
		var button := Button.new()
		%Lieutenants.add_child(button)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 10)
		button.icon = target.enemy.portrait
		button.add_theme_constant_override("icon_max_width", 18)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.disabled = not data.can_hunt(target)
		var state := "Hunt Target"
		if target.id in data.defeated_lieutenant_ids:
			state = "DEFEATED"
		elif button.disabled and data.stand:
			state = "Encounter %d" % (data.stand.elite_position(i) + 1)
		elif button.disabled:
			state = "Bounties %d/%d" % [data.regular_bounty_wins, target.enemy.required_bounty_wins]
		var categories := PackedStringArray(["$%d" % data.contract_reward(target)])
		if target.awards_ammunition():
			categories.append("Ammo")
		if target.awards_trinket():
			categories.append("Trinket")
		button.text = "Elite %s\n%s\n%s" % [target.display_name, " / ".join(categories), state]
		button.tooltip_text = "Elite: %s" % data.encounter_enemy(target).title
		button.pressed.connect(contract_selected.emit.bind(target))
	%Available.text = "Regular Bounties: %d/%d" % [data.regular_bounty_wins, data.chapter.regular_limit]
	if data.stand:
		%Available.text = "Cycle %d  -  %s" % [data.stand.cycle, data.stand.milestone_text(data)]
	elif offers.is_empty():
		%Available.text += " - All leads collected"
	for contract in offers:
		var card := add_card(%Cards, contract, 0)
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
	_on_showdown_confirmed()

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
