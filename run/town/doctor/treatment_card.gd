class_name TreatmentCard
extends Button

var treatment: TreatmentData

func display(definition: TreatmentData) -> void:
	treatment = definition
	# The transaction plays its own sound (see RunManager.sound).
	set_meta(&"sfx", &"")
	var effect := "Restore full HP" if treatment.full_recovery else "Restore %d HP" % treatment.healing
	%HealthDisplay.text = " %s · %s" % [treatment.title, effect]
	%FavorLabel.text = str(treatment.price[0])
	%MoneyLabel.text = str(treatment.price[1])
