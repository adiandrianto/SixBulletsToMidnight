class_name EngravingBench
extends PanelContainer
## The Gunsmith's engraving service: pick a round you own, then pay to raise its
## value by 1. Copies of the same round at the same level show as one card.
## RunManager checks and charges it (try_buy_engraving).

signal engrave_requested(slot: int)
signal closed

const CARD := preload("res://run/rewards/engraving_card.tscn")  # res://run/rewards/bullet_reward_card.tscn

var data: RunData
## Pouch slot of the chosen round, -1 for none.
var chosen := -1
var _cards: Dictionary[int, Button] = {}
const Card := preload("res://run/rewards/engraving_card.gd")
var _requested: BulletDefinition

@onready var confirm: Button = %Confirm


func _ready() -> void:
	confirm.pressed.connect(_on_confirm)
	confirm.set_meta(&"sfx", &"")
	%Close.pressed.connect(closed.emit)


func display(run_data: RunData) -> void:
	data = run_data
	chosen = -1
	_requested = null
	%Status.text = ""
	_build()


## Called after the town refreshes, also right after a purchase went through.
func refresh() -> void:
	if data == null:
		return
	if _requested and chosen >= 0 and chosen < data.pouch.size() and data.pouch[chosen] != _requested:
		var round := data.pouch[chosen]
		%Status.text = "%s engraved to level %d" % [round.title, RunData.engraving(round)]
		_requested = null
		chosen = -1
		_build()
	else:
		_update()


func _build() -> void:
	_cards.clear()
	for card in %Cards.get_children():
		%Cards.remove_child(card)
		card.queue_free()
	var first: Control = %Close
	for group in Card.groups(data.pouch):
		var slot: int = group.slot
		var card := CARD.instantiate() as Card
		%Cards.add_child(card)
		card.display(data.pouch[slot], group.count)
		card.pressed.connect(_choose.bind(slot))
		_cards[slot] = card
		if first == %Close and not card.disabled:
			first = card
	first.grab_focus()
	_update()


func _choose(slot: int) -> void:
	chosen = slot if chosen != slot else -1
	%Status.text = ""
	_update()


func _update() -> void:
	var price := data.economy.engraving_price
	for slot in _cards:
		_cards[slot].select(slot == chosen)
	var short := price - data.money
	%Money.text = "Money $%d" % data.money if short <= 0 else "Need $%d more" % short
	confirm.text = "Pick a round" if chosen < 0 else "Engrave · $%d" % price
	confirm.disabled = chosen < 0 or short > 0
	if _cards.is_empty():
		%Status.text = "No non-Focus rounds in your pouch."


func _on_confirm() -> void:
	if confirm.disabled:
		return
	_requested = data.pouch[chosen]
	engrave_requested.emit(chosen)
