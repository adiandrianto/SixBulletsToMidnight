class_name RunHUD
extends PanelContainer

## Town header: where you are, what you carry, and the hunt trail.
@onready var town_label: Label = %TownName
@onready var hp_label: Label = %HPLabel
@onready var hp_bar: ProgressBar = %HPBar
@onready var money_label: Label = %MoneyLabel
@onready var favor_label: Label = %FavorLabel
@onready var hunt_label: Label = %HuntLabel
@onready var trail: HuntTrail = %Trail

# Favors and expedition cash both belong to the run; savings stay in the Hideout.
func display(data: RunData, money: int) -> void:
	town_label.text = data.chapter.town_name if data.chapter and not data.chapter.town_name.is_empty() else "Town"
	hp_label.text = "%d/%d" % [data.hp, data.max_hp]
	hp_bar.max_value = data.max_hp
	hp_bar.value = data.hp
	money_label.text = str(money)
	money_label.tooltip_text = "Expedition cash (started with $%d). Whatever is left returns to your savings when the run ends." % data.expedition_budget
	favor_label.text = str(data.favors)
	hunt_label.text = "%d/%d" % [mini(data.hunt_stage - 1, data.total_hunt_stages), data.total_hunt_stages]
	trail.display(data)
