class_name RunWallet
extends RefCounted

## The run's ledger: Favors (run-only) and expedition cash (withdrawn from
## campaign savings). Every change is validated here, published through one
## signal per balance, and cash changes are recorded with the campaign at once
## so an interrupted run can be refunded.

signal money_changed(balance: int)
signal favors_changed(balance: int)

const Currency := EconomyData.Currency

var data: RunData
var campaign: CampaignManager


func _init(run: RunData, owner_campaign: CampaignManager) -> void:
	data = run
	campaign = owner_campaign


## Town purchases never touch savings: money means expedition cash.
func balance(currency: Currency) -> int:
	return data.favors if currency == Currency.FAVORS else data.expedition_cash


func can_pay(price: Vector2i, currency: Currency) -> bool:
	var amount := EconomyData.amount(price, currency)
	return amount > 0 and amount <= balance(currency)


## Charges exactly one currency in full, or nothing.
func pay(price: Vector2i, currency: Currency) -> bool:
	if not can_pay(price, currency):
		return false
	if currency == Currency.MONEY:
		set_cash(data.expedition_cash - price.y)
	else:
		set_favors(data.favors - price.x)
	return true


func add_favors(amount: int) -> bool:
	if amount <= 0 or not GameLimits.can_add(data.favors, amount):
		return false
	set_favors(data.favors + amount)
	data.favors_earned += amount
	return true


## Regular and lieutenant bounty money joins the expedition cash.
func earn_money(amount: int) -> void:
	if amount > 0 and data.expedition_id != 0 and GameLimits.can_add(data.expedition_cash, amount):
		set_cash(data.expedition_cash + amount)
		data.money_earned += amount


## Gang Leader showdown money goes straight to savings.
func deposit_savings(amount: int) -> void:
	if amount > 0 and campaign.add_money(amount):
		data.money_earned += amount
		data.money_deposited += amount


## Ends the expedition: unspent cash back to savings (once).
func settle() -> void:
	if data.expedition_id == 0:
		return
	var returned := campaign.settle_expedition(data.expedition_id)
	data.expedition_id = 0
	if returned >= 0:
		data.cash_returned = returned
		data.expedition_cash = 0


## Favors expire with the run.
func clear_favors() -> void:
	set_favors(0)


func set_cash(cash: int) -> void:
	data.expedition_cash = cash
	campaign.record_expedition_cash(data.expedition_id, cash)
	money_changed.emit(cash)


func set_favors(value: int) -> void:
	if value == data.favors:
		return
	data.favors = value
	favors_changed.emit(value)
