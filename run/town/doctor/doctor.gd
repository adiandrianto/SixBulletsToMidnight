class_name Doctor
extends PanelContainer

signal treatment_requested(treatment: TreatmentData, currency: EconomyData.Currency)

const CARD := preload("uid://dmx6b0yjo1ck")  # res://run/town/doctor/treatment_card.tscn
const TREATMENTS: Array[TreatmentData] = [
	preload("uid://baihno30ymmh8"),  # res://run/town/doctor/bandage.tres
	preload("uid://c53naef13bw76"),  # res://run/town/doctor/treatment.tres
	preload("uid://bhmiteup588mf"),  # res://run/town/doctor/full_recovery.tres
]

@onready var payment: PaymentSelector = %Payment
var data: RunData
var can_purchase: Callable
var balance: Callable

func _ready() -> void:
	for treatment in TREATMENTS:
		var card := CARD.instantiate() as TreatmentCard
		%TreatmentList.add_child(card)
		card.display(treatment)
		card.pressed.connect(func() -> void: treatment_requested.emit(treatment, payment.currency))
	payment.currency_changed.connect(func(_currency: EconomyData.Currency) -> void: refresh(data, can_purchase, balance))

func refresh(run_data: RunData, purchase_check: Callable, balance_of: Callable) -> void:
	data = run_data
	can_purchase = purchase_check
	balance = balance_of
	if data == null:
		return
	var favors: int = balance.call(EconomyData.Currency.FAVORS)
	var money: int = balance.call(EconomyData.Currency.MONEY)
	%HealthDisplay.text = "HP %d/%d" % [data.hp, data.max_hp]
	%FavorLabel.text = str(favors)
	%MoneyLabel.text = str(money)
	payment.display(favors, money)
	for card: TreatmentCard in %TreatmentList.get_children():
		card.disabled = not can_purchase.call(card.treatment, payment.currency)
