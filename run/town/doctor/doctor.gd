class_name Doctor
extends PanelContainer

signal treatment_requested(treatment: TreatmentData)

const CARD := preload("uid://dmx6b0yjo1ck")  # res://run/town/doctor/treatment_card.tscn
const TREATMENTS: Array[TreatmentData] = [
	preload("uid://baihno30ymmh8"),  # res://run/town/doctor/bandage.tres
	preload("uid://c53naef13bw76"),  # res://run/town/doctor/treatment.tres
	preload("uid://bhmiteup588mf"),  # res://run/town/doctor/full_recovery.tres
]

var data: RunData
var can_purchase: Callable

func _ready() -> void:
	for treatment in TREATMENTS:
		var card := CARD.instantiate() as TreatmentCard
		%TreatmentList.add_child(card)
		card.display(treatment)
		card.pressed.connect(func() -> void: treatment_requested.emit(treatment))

func refresh(run_data: RunData, purchase_check: Callable) -> void:
	data = run_data
	can_purchase = purchase_check
	if data == null:
		return
	%HealthDisplay.text = "HP %d/%d" % [data.hp, data.max_hp]
	%MoneyLabel.text = str(data.money)
	for card: TreatmentCard in %TreatmentList.get_children():
		card.disabled = not can_purchase.call(card.treatment)
