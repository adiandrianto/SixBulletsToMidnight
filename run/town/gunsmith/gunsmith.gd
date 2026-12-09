class_name Gunsmith
extends PanelContainer

## Ammunition, Trinket and removal services. Each request carries the currency
## selected in the PaymentSelector; RunManager validates and charges it.
signal purchase_requested(offer: AmmunitionOffer, currency: EconomyData.Currency)
signal trinket_requested(currency: EconomyData.Currency)
signal removal_requested(bullet: BulletDefinition, currency: EconomyData.Currency)

const CARD := preload("uid://d4jpbds5eufwn")  # res://run/town/gunsmith/bullet_shop_card.tscn

var trinket_card: TrinketCard
var data: RunData
var can_buy: Callable
var can_remove: Callable
var can_buy_trinket: Callable
var balance: Callable
var pending_removal: BulletDefinition
var pending_currency := EconomyData.Currency.FAVORS
@onready var rounds: ItemList = %Rounds
@onready var confirm: ConfirmationDialog = %Confirm
@onready var payment: PaymentSelector = %Payment

var currency: EconomyData.Currency:
	get: return payment.currency

func display(run_data: RunData, buy_check: Callable, remove_check: Callable, trinket_check: Callable, balance_of: Callable) -> void:
	data = run_data
	can_buy = buy_check
	can_remove = remove_check
	can_buy_trinket = trinket_check
	balance = balance_of
	trinket_card = preload("uid://cyvd8ax3m0ms5").instantiate() as TrinketCard  # res://trinkets/trinket_card.tscn
	trinket_card.set_meta(&"sfx", &"")
	trinket_card.pressed.connect(func() -> void: trinket_requested.emit(currency))
	for offer in data.shop_stock:
		var card := CARD.instantiate() as BulletShopCard
		%Stock.add_child(card)
		card.display(offer)
		card.pressed.connect(func() -> void: purchase_requested.emit(offer, currency))
	# The trinket offer gets its own row below the bullet grid.
	%Stock.get_parent().add_child(trinket_card)
	%RemoveButton.pressed.connect(request_confirmation)
	rounds.item_selected.connect(update_remove_button.unbind(1))
	confirm.confirmed.connect(confirm_removal)
	confirm.canceled.connect(clear_confirmation)
	%Tabs.tab_changed.connect(clear_confirmation.unbind(1))
	payment.currency_changed.connect(refresh.unbind(1))
	refresh()

func refresh() -> void:
	payment.display(balance.call(EconomyData.Currency.FAVORS), balance.call(EconomyData.Currency.MONEY))
	for card in %Stock.get_children():
		if card is BulletShopCard:
			card.refresh(can_buy.call(card.offer, currency))
	var item := data.shop_trinket
	trinket_card.visible = item != null
	if item:
		var caption := item.title + (" · Sold" if data.shop_trinket_sold else "")
		trinket_card.display(item, caption, data.economy.trinket_price)
		trinket_card.disabled = not can_buy_trinket.call(currency)
	var previous := selected_round()
	rounds.clear()
	for bullet in data.pouch:
		var index := rounds.add_item(bullet.title, Reserve.CATEGORY_ART.get(bullet.category))
		rounds.set_item_metadata(index, bullet)
		if bullet == previous and not rounds.is_anything_selected():
			rounds.select(index)
	%PouchSize.text = "Master pouch · %d rounds · Minimum %d" % [data.pouch.size(), BountyRun.MIN_POUCH]
	%RemoveButton.text = "Remove one round · %s" % EconomyData.describe(data.economy.removal_price)
	update_remove_button()

func selected_round() -> BulletDefinition:
	var selection := rounds.get_selected_items()
	return null if selection.is_empty() else rounds.get_item_metadata(selection[0]) as BulletDefinition

func update_remove_button() -> void:
	%RemoveButton.disabled = not can_remove.call(selected_round(), currency)

func request_confirmation() -> void:
	var bullet := selected_round()
	if not can_remove.call(bullet, currency):
		return
	pending_removal = bullet
	pending_currency = currency
	var price := EconomyData.amount(data.economy.removal_price, pending_currency)
	confirm.dialog_text = "Remove one %s for %s?" % [bullet.title, "%d Favors" % price if pending_currency == EconomyData.Currency.FAVORS else "$%d" % price]
	confirm.popup_centered()

func clear_confirmation() -> void:
	pending_removal = null
	confirm.hide()

func confirm_removal() -> void:
	var bullet := pending_removal
	var chosen := pending_currency
	clear_confirmation()
	if bullet:
		removal_requested.emit(bullet, chosen)
