class_name PaymentSelector
extends HBoxContainer

## Explicit per-transaction currency choice shown in every town shop. The
## shop charges whichever currency is selected when a purchase is pressed.
signal currency_changed(currency: EconomyData.Currency)

@onready var favors_button: Button = %PayFavors
@onready var money_button: Button = %PayMoney

var currency := EconomyData.Currency.FAVORS:
	set(value):
		currency = value
		if is_node_ready():
			favors_button.set_pressed_no_signal(value == EconomyData.Currency.FAVORS)
			money_button.set_pressed_no_signal(value == EconomyData.Currency.MONEY)

func _ready() -> void:
	var group := ButtonGroup.new()
	favors_button.button_group = group
	money_button.button_group = group
	favors_button.pressed.connect(choose.bind(EconomyData.Currency.FAVORS))
	money_button.pressed.connect(choose.bind(EconomyData.Currency.MONEY))
	currency = currency

func choose(value: EconomyData.Currency) -> void:
	currency = value
	currency_changed.emit(value)

func display(favors: int, money: int) -> void:
	favors_button.text = "Favors %d" % favors
	money_button.text = "Cash $%d" % money
