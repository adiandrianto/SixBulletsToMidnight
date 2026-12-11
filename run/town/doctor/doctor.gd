class_name Doctor
extends PanelContainer

signal treatment_requested(treatment: TreatmentData)

const CARD := preload("uid://dmx6b0yjo1ck")  # res://run/town/doctor/treatment_card.tscn
const TREATMENTS: Array[TreatmentData] = [
	preload("uid://baihno30ymmh8"),  # res://run/town/doctor/bandage.tres
	preload("uid://c53naef13bw76"),  # res://run/town/doctor/treatment.tres
	preload("uid://bhmiteup588mf"),  # res://run/town/doctor/full_recovery.tres
]

@onready var buy_button: Button = %BuyButton

var data: RunData
var can_purchase: Callable
var choices := ButtonGroup.new()

func _ready() -> void:
	buy_button.pressed.connect(_buy_selected)
	choices.pressed.connect(func(_card: BaseButton) -> void: _update_buy_button())
	for treatment in TREATMENTS:
		var card := CARD.instantiate() as TreatmentCard
		card.button_group = choices
		%TreatmentList.add_child(card)
		card.display(treatment)
	_update_buy_button()

func refresh(run_data: RunData, purchase_check: Callable) -> void:
	data = run_data
	can_purchase = purchase_check
	_update_buy_button()

func _update_buy_button() -> void:
	var card := choices.get_pressed_button() as TreatmentCard
	buy_button.disabled = not (data and card and can_purchase.call(card.treatment))
	buy_button.tooltip_text = ""
	if not data:
		buy_button.tooltip_text = "Treatment is available from the Doctor in town."
	elif not card:
		buy_button.tooltip_text = "Select a treatment."
	elif data.hp >= data.max_hp:
		buy_button.tooltip_text = "Your health is already full."
	elif data.money < card.treatment.price:
		buy_button.tooltip_text = "You need $%d more for this treatment." % (card.treatment.price - data.money)
	print(buy_button.disabled)

func _buy_selected() -> void:
	_update_buy_button()
	if not buy_button.disabled:
		var card := choices.get_pressed_button() as TreatmentCard
		treatment_requested.emit(card.treatment)
