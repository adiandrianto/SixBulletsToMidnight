class_name RewardScreen
extends PanelContainer
## Post-fight reward: pick one card. Cards are rounds (BulletRewardCard) or
## RewardOptionCard scenes for Heal, Trinket and Engraving. Picking Engraving
## opens a second step listing the rounds that can be engraved.

signal choice_requested(index: int)
## The player chose this pouch slot on the engraving step.
signal engrave_requested(slot: int)

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn
const OPTION_CARDS := {
	RewardChoice.Kind.HEAL: preload("res://run/rewards/heal_reward_card.tscn"),
	RewardChoice.Kind.TRINKET: preload("res://run/rewards/trinket_reward_card.tscn"),
	RewardChoice.Kind.ENGRAVE: preload("res://run/rewards/engraving_reward_card.tscn"),
}

@onready var summary: Label = %Summary
@onready var money_label: Label = %MoneyLabel
@onready var title: Label = %Title
@onready var instruction: Label = %Instruction
@onready var card_container: GridContainer = %Cards
@onready var skip_button: Button = %Skip

var choices: Array[RewardChoice] = []
## The rounds among the choices, in order (kept for callers that only read rounds).
var _options: Array[BulletDefinition] = []
var engraving := false
var _engrave_slots: Array[int] = []

func display(contract: BountyData, recovered: int, offered: Array, payout: int, item: TrinketData, progress: ObjectiveProgress = null) -> void:
	title.text = "%s · Bounty collected" % contract.display_name
	money_label.text = "+%d" % [payout] + (" +%d HP" % recovered if recovered > 0 else "")
	if item:
		summary.text += "\nAcquired " + item.title
		summary.tooltip_text = item.description
	if progress:
		var result := "+$%d" % progress.objective.bonus_money if progress.status == ObjectiveProgress.Status.COMPLETE else "Failed · $0"
		summary.text += "\n%s · %s" % [progress.objective.title, result]
	choices.clear()
	for option in offered:
		choices.append(option if option is RewardChoice else RewardChoice.ammo(option))
	_options.clear()
	for choice in choices:
		if choice.kind == RewardChoice.Kind.AMMO:
			_options.append(choice.bullet)
	skip_button.pressed.connect(_on_skip)
	skip_button.set_meta(&"sfx", &"")
	_show_options()

## Extra line under the money, e.g. the boss's "+3 Max HP".
func add_note(text: String) -> void:
	summary.text = (summary.text + "\n" if not summary.text.is_empty() else "") + text

## The bandolier is packed to capacity: a reward still joins the master pouch,
## but waits in town until the player packs it in the Loadout.
func note_full_bandolier(capacity: int) -> void:
	if not _options.is_empty():
		instruction.text = "Bandolier full (%d/%d): a round you pick waits in town. Swap it in from the Loadout." % [capacity, capacity]

func only_rounds() -> bool:
	return choices.all(func(c: RewardChoice) -> bool: return c.kind == RewardChoice.Kind.AMMO)

func _show_options() -> void:
	engraving = false
	_clear_cards()
	card_container.columns = clampi(choices.size(), 1, 3)
	for i in choices.size():
		_add_choice(choices[i], _on_option.bind(i))
	skip_button.text = "Skip ammunition" if only_rounds() else "Skip reward"
	if choices.is_empty():
		instruction.text = "No ammunition available"
		skip_button.grab_focus()
		return
	if not only_rounds():
		instruction.text = "Choose one reward"
	card_container.get_child(0).grab_focus()

func _add_choice(choice: RewardChoice, action: Callable) -> Control:
	if choice.kind == RewardChoice.Kind.AMMO:
		return _add_card(choice.bullet, action)
	var card := (OPTION_CARDS[choice.kind] as PackedScene).instantiate() as RewardOptionCard
	card_container.add_child(card)
	card.display(choice)
	card.pressed.connect(action)
	card.set_meta(&"sfx", &"")
	return card

func _add_card(bullet: BulletDefinition, action: Callable) -> BulletRewardCard:
	var card := CARD.instantiate() as BulletRewardCard
	card_container.add_child(card)
	card.display(bullet)
	card.pressed.connect(action)
	card.set_meta(&"sfx", &"")
	return card

## Second step of an Engraving pick: the rounds that can take it.
func show_engraving(pouch: Array[BulletDefinition], slots: Array[int]) -> void:
	engraving = true
	_engrave_slots = slots
	_clear_cards()
	card_container.columns = 3
	instruction.text = "Engrave a round: +1 value (up to +%d per round)" % RunData.MAX_ENGRAVING
	# Copies of the same round at the same level show once.
	var shown := {}
	for i in slots.size():
		var bullet := pouch[slots[i]]
		var key := "%d/%d" % [bullet.id, RunData.engraving(bullet)]
		if shown.has(key):
			shown[key].count += 1
			continue
		shown[key] = {"card": _add_card(bullet, _on_engrave.bind(i)), "bullet": bullet, "count": 1}
	for entry: Dictionary in shown.values():
		var level := RunData.engraving(entry.bullet)
		var detail := "+%d → +%d" % [level, level + 1] if level > 0 else "+1"
		(entry.card as BulletRewardCard).set_action("ENGRAVE", detail + (" · ×%d" % entry.count if entry.count > 1 else ""))
	skip_button.text = "Back"
	if slots.is_empty():
		instruction.text = "No round can take an engraving"
		skip_button.grab_focus()
	else:
		card_container.get_child(0).grab_focus()

func _clear_cards() -> void:
	for card in card_container.get_children():
		card_container.remove_child(card)
		card.queue_free()

func _on_option(index: int) -> void:
	choice_requested.emit(index)

func _on_engrave(index: int) -> void:
	engrave_requested.emit(_engrave_slots[index])

func _on_skip() -> void:
	if engraving:
		_show_options()
		return
	choice_requested.emit(AmmunitionRewards.SKIP)
