class_name RewardScreen
extends PanelContainer

signal choice_requested(index: int)

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn

@onready var summary: Label = %Summary
@onready var money_label: Label = %MoneyLabel
@onready var title: Label = %Title
@onready var instruction: Label = %Instruction
@onready var card_container: GridContainer = %Cards
@onready var skip_button: Button = %Skip

var _options: Array[BulletDefinition] = []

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

## The bandolier is packed to capacity: a reward still joins the master pouch,
## but waits in town until the player packs it in the Loadout.
func note_full_bandolier(capacity: int) -> void:
	if not _options.is_empty():
		instruction.text = "Bandolier full (%d/%d): your pick waits in town. Swap it in from the Loadout." % [capacity, capacity]

func _show_options() -> void:
	_clear_cards()
	for i in _options.size():
		_add_card(_options[i], _on_option.bind(i))
	skip_button.text = "Skip ammunition"
	if _options.is_empty():
		instruction.text = "No ammunition available"
		skip_button.grab_focus()
		return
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
	choice_requested.emit(index)

func _on_skip() -> void:
	choice_requested.emit(AmmunitionRewards.SKIP)
