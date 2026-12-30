class_name TreatmentCard
extends Button

@export var treatment: TreatmentData

@onready var service_name: Label = %ServiceName
@onready var health_display: Label = %HealthDisplay
@onready var money_label: Label = %MoneyLabel

func display(definition: TreatmentData) -> void:
	treatment = definition
	set_meta(&"sfx", &"ui_select")
	var effect := "Restore full HP" if treatment.full_recovery else "Restore %d HP" % treatment.healing
	service_name.text = treatment.title
	health_display.text = effect
	money_label.text = "$ " + str(treatment.price)
