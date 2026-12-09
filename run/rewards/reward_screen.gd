class_name RewardScreen
extends PanelContainer

signal choice_requested(index: int)

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn

@onready var summary: Label = %Summary
@onready var favor_label: Label = %FavorLabel
@onready var money_label: Label = %MoneyLabel
@onready var title: Label = %Title
@onready var instruction: Label = %Instruction
@onready var card_container: GridContainer = %Cards
@onready var skip_button: Button = %Skip

## payout: x = Favors, y = permanent money (both already credited).
func display(contract: BountyData, recovered: int, options: Array[BulletDefinition], payout: Vector2i, item: TrinketData, progress: ObjectiveProgress = null) -> void:
	title.text = "%s · Bounty collected" % contract.display_name
	favor_label.text = "+%d" % [payout.x]
	money_label.text = "+%d" % [payout.y] + (" +%d HP" % recovered if recovered > 0 else "")
	if item: 
		summary.text += "\nAcquired " + item.title
		summary.tooltip_text = item.description
	if progress:
		var result := "+$%d" % progress.objective.bonus_money if progress.status == ObjectiveProgress.Status.COMPLETE else "Failed · $0"
		summary.text += "\n%s · %s" % [progress.objective.title, result]
	for i in options.size():
		var card := CARD.instantiate() as BulletRewardCard
		card_container.add_child(card)
		card.display(options[i])
		card.pressed.connect(choice_requested.emit.bind(i))
		card.set_meta(&"sfx", &"")
	skip_button.pressed.connect(choice_requested.emit.bind(AmmunitionRewards.SKIP))
	skip_button.set_meta(&"sfx", &"")
	if options.is_empty():
		instruction.text = "No ammunition available"
		skip_button.grab_focus()
	else:
		card_container.get_child(0).grab_focus()
