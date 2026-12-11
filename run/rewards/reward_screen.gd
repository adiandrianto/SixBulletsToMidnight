class_name RewardScreen
extends PanelContainer

signal choice_requested(index: int)
## Full pouch: the reward at index replaces one copy of discard.
signal swap_requested(index: int, discard: BulletDefinition)

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn

@onready var summary: Label = %Summary
@onready var money_label: Label = %MoneyLabel
@onready var title: Label = %Title
@onready var instruction: Label = %Instruction
@onready var card_container: GridContainer = %Cards
@onready var skip_button: Button = %Skip

var _options: Array[BulletDefinition] = []
var _pouch: Array[BulletDefinition] = []
var _capacity := 0
var _picked := -1

func display(contract: BountyData, recovered: int, options: Array[BulletDefinition], payout: int, item: TrinketData, progress: ObjectiveProgress = null) -> void:
	title.text = "%s · Bounty collected" % contract.display_name
	money_label.text = "+%d" % [payout] + (" +%d HP" % recovered if recovered > 0 else "")
	if item: 
		summary.text += "\nAcquired " + item.title
		summary.tooltip_text = item.description
	if progress:
		var result := "+$%d" % progress.objective.bonus_money if progress.status == ObjectiveProgress.Status.COMPLETE else "Failed · $0"
		summary.text += "\n%s · %s" % [progress.objective.title, result]
	_options = options
	skip_button.pressed.connect(_on_skip)
	skip_button.set_meta(&"sfx", &"")
	_show_options()

## The pouch is at capacity: picking a reward then asks which round to leave behind.
func require_swap(pouch: Array[BulletDefinition], capacity: int) -> void:
	_pouch = pouch
	_capacity = capacity
	_show_options()

func _show_options() -> void:
	_picked = -1
	_clear_cards()
	for i in _options.size():
		_add_card(_options[i], _on_option.bind(i))
	skip_button.text = "Skip ammunition"
	if _options.is_empty():
		instruction.text = "No ammunition available"
		skip_button.grab_focus()
		return
	if not _pouch.is_empty():
		instruction.text = "Pouch full (%d/%d): pick a round, then choose one to leave behind" % [_pouch.size(), _capacity]
	card_container.get_child(0).grab_focus()

## One card per kind of round carried; picking one discards a single copy.
func _show_discards() -> void:
	_clear_cards()
	instruction.text = "Leave behind one round for %s" % _options[_picked].title
	var seen := {}
	for bullet in _pouch:
		if seen.has(bullet.id):
			continue
		seen[bullet.id] = true
		var copies: int = _pouch.reduce(func(total: int, carried: BulletDefinition) -> int: return total + int(carried.id == bullet.id), 0)
		var card := _add_card(bullet, func() -> void: swap_requested.emit(_picked, bullet))
		card.tooltip_text = "%s · carrying %d" % [bullet.title, copies]
	skip_button.text = "Back"
	card_container.get_child(0).grab_focus()

func _add_card(bullet: BulletDefinition, action: Callable) -> BulletRewardCard:
	var card := CARD.instantiate() as BulletRewardCard
	card_container.add_child(card)
	card.display(bullet)
	card.pressed.connect(action)
	card.set_meta(&"sfx", &"")
	return card

func _clear_cards() -> void:
	for card in card_container.get_children():
		card_container.remove_child(card)
		card.queue_free()

func _on_option(index: int) -> void:
	if _pouch.is_empty():
		choice_requested.emit(index)
	else:
		_picked = index
		_show_discards()

func _on_skip() -> void:
	if _picked >= 0:
		_show_options()
	else:
		choice_requested.emit(AmmunitionRewards.SKIP)
