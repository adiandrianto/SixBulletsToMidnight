class_name EngravingBench
extends PanelContainer
## The Gunsmith's engraving service: pick a round you own, then pay to raise its
## value by 1. Copies of the same round at the same level show as one card.
## RunManager checks and charges it (try_buy_engraving).

signal engrave_requested(slot: int)
signal closed

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn

var data: RunData
## Pouch slot of the chosen round, -1 for none.
var chosen := -1
var _cards: Dictionary[int, BulletRewardCard] = {}
var _counts: Dictionary[int, int] = {}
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
	if %Cards.get_child_count() > 0:
		%Cards.get_child(0).grab_focus()


## Called after the town refreshes, also right after a purchase went through.
func refresh() -> void:
	if data == null:
		return
	if _requested and chosen >= 0 and chosen < data.pouch.size() and data.pouch[chosen] != _requested:
		var round := data.pouch[chosen]
		%Status.text = "%s engraved: now %s" % [round.title, BulletPresentation.effect_values(round)]
		_requested = null
		chosen = -1
		_build()
	else:
		_update()


func _build() -> void:
	_cards.clear()
	_counts.clear()
	for card in %Cards.get_children():
		%Cards.remove_child(card)
		card.queue_free()
	var seen := {}
	for slot in data.engravable_slots():
		var bullet := data.pouch[slot]
		var key := "%d/%d" % [bullet.id, RunData.engraving(bullet)]
		if seen.has(key):
			_counts[seen[key]] += 1
			continue
		seen[key] = slot
		_counts[slot] = 1
		var card := CARD.instantiate() as BulletRewardCard
		%Cards.add_child(card)
		card.display(bullet)
		card.pressed.connect(_choose.bind(slot))
		_cards[slot] = card
	_update()


func _choose(slot: int) -> void:
	chosen = slot if chosen != slot else -1
	%Status.text = ""
	_update()


func _update() -> void:
	var price := data.economy.engraving_price
	for slot in _cards:
		var bullet := data.pouch[slot]
		var detail := "%d → %d" % [bullet.amount, bullet.amount + 1]
		if _counts[slot] > 1:
			detail += " · ×%d" % _counts[slot]
		_cards[slot].set_action("SELECTED" if slot == chosen else "ENGRAVE", ("✓ " if slot == chosen else "") + detail)
		_cards[slot].self_modulate = Color(1.5, 1.35, 1.0) if slot == chosen else Color.WHITE
	var short := price - data.money
	%Money.text = "Money $%d" % data.money if short <= 0 else "Need $%d more" % short
	confirm.text = "Pick a round" if chosen < 0 else "Engrave · $%d" % price
	confirm.disabled = chosen < 0 or short > 0
	if _cards.is_empty():
		%Status.text = "Every round is fully engraved."


func _on_confirm() -> void:
	if confirm.disabled:
		return
	_requested = data.pouch[chosen]
	engrave_requested.emit(chosen)
