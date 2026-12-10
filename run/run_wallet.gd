class_name RunWallet
extends RefCounted

signal money_changed(balance: int)
var data: RunData

func _init(run: RunData) -> void:
	data = run

func can_pay(price: int) -> bool:
	return data.status == RunData.Status.ACTIVE and price > 0 and price <= data.money

func pay(price: int) -> bool:
	if not can_pay(price):
		return false
	data.money -= price
	money_changed.emit(data.money)
	return true

func earn(amount: int) -> bool:
	if data.status != RunData.Status.ACTIVE or amount <= 0 or not GameLimits.can_add(data.money, amount) or not GameLimits.can_add(data.money_earned, amount):
		return false
	data.money += amount
	data.money_earned += amount
	money_changed.emit(data.money)
	return true
