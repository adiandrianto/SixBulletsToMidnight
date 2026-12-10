class_name RunHUD
extends PanelContainer

## Town header: where you are, what you carry, and the hunt trail.
@onready var town_label: Label = %TownName
@onready var hp_label: Label = %HPLabel
@onready var hp_bar: ProgressBar = %HPBar
@onready var money_label: Label = %MoneyLabel

func display(data: RunData) -> void:
	town_label.text = data.chapter.town_name if data.chapter and not data.chapter.town_name.is_empty() else "Town"
	hp_label.text = "%d/%d" % [data.hp, data.max_hp]
	hp_bar.max_value = data.max_hp
	hp_bar.value = data.hp
	money_label.text = str(data.money)
