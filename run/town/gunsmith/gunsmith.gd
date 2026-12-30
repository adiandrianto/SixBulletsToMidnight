class_name Gunsmith
extends PanelContainer
## The Gunsmith: a three-tier shelf (Common rounds, Uncommon and Rare rounds,
## trinkets). Click items to select or deselect them, then buy the whole
## selection at once. RunManager checks and charges it (try_buy_selection).
## "Engrave a round" opens the EngravingBench: +1 to a round you own, for money.

signal purchase_requested(offers: Array[AmmunitionOffer], trinket: bool)
## The player paid to engrave the round in this pouch slot.
signal engraving_requested(slot: int)

const ITEM := preload("res://run/town/gunsmith/shelf_item.tscn")
@export var purchase_color := Color(0.91, 0.76, 0.48)
@export var shortage_color := Color(0.88, 0.48, 0.42)
@export var rarity_ink := Color(0.1, 0.08, 0.06)

var data: RunData
## (offers: Array[AmmunitionOffer], trinket: bool) -> bool: stock, copy
## limits and ownership for a selection, money aside.
var selection_allowed: Callable
var items: Array[ShelfItem] = []
var focus: ShelfItem
## Shown in the checkout once the last purchase went through.
var _bought := ""
var _pending: Array[ShelfItem] = []

@onready var buy: Button = %Buy
@onready var engrave: Button = %Engraving/Engrave
@onready var engraving_tag: Label = %Engraving/Tag
@onready var bench: EngravingBench = %EngravingBench
@onready var count_color: Color = %Count.get_theme_color("font_color")
@onready var money_color: Color = %After.get_theme_color("font_color")
@onready var tip_style: StyleBox = %DetailRarity.get_theme_stylebox("normal")
@onready var tip_color: Color = %DetailRarity.get_theme_color("font_color")
@onready var tip_label: String = %DetailRarity.text
@onready var tip_title: String = %DetailTitle.text
@onready var tip_text: String = %DetailText.text


func _ready() -> void:
	buy.pressed.connect(_on_buy)
	buy.set_meta(&"sfx", &"")
	engrave.pressed.connect(open_bench)
	engrave.mouse_entered.connect(_show_engraving)
	engrave.focus_entered.connect(_show_engraving)
	bench.closed.connect(close_bench)
	bench.engrave_requested.connect(engraving_requested.emit)
	for guide in find_children("PlankGuide", "ColorRect", true, false):
		guide.visible = %CabinetArt.texture == null and guide.visible
	%Placeholder.visible = %CabinetArt.texture == null and %Placeholder.visible


func display(run_data: RunData, allowed: Callable) -> void:
	data = run_data
	selection_allowed = allowed
	_build_shelves()
	refresh()


## Rebuilds the shelves from the run's stock. Sold items drop out of the selection.
func refresh() -> void:
	if not data:
		return
	for item in items:
		if item.offer:
			item.sold = item.offer.sold
		else:
			item.sold = data.shop_trinket_sold or data.shop_trinket.id in data.owned_trinkets
		if item.sold:
			item.selected = false
	# Paying refreshes the town before the items are marked sold, so the
	# purchase only counts as done once every pending item is sold.
	if not _pending.is_empty() and _pending.all(func(item: ShelfItem) -> bool: return item.sold):
		_bought = "Bought %d %s for $%d" % [_pending.size(), "item" if _pending.size() == 1 else "items", _pending.reduce(func(sum: int, item: ShelfItem) -> int: return sum + item.price, 0)]
		_pending.clear()
	_update()
	engraving_tag.text = "$%d" % data.economy.engraving_price
	engrave.disabled = not data.pouch.any(RunData.supports_engraving) and not bench.visible
	if bench.visible:
		bench.refresh()


func _show_engraving() -> void:
	_show_details(null)
	%DetailTitle.text = engrave.tooltip_text
	%DetailText.text = "Pick a round you own and raise its value by 1."
	%DetailArt.texture = engrave.icon
	%DetailRarity.text = "SERVICE"


func open_bench() -> void:
	bench.show()
	bench.display(data)
	$MarginContainer.hide()


func close_bench() -> void:
	bench.hide()
	$MarginContainer.show()
	refresh()
	(engrave if not engrave.disabled else buy).grab_focus()


func selected_items() -> Array[ShelfItem]:
	return items.filter(func(item: ShelfItem) -> bool: return item.selected)


func selected_offers() -> Array[AmmunitionOffer]:
	var offers: Array[AmmunitionOffer] = []
	for item in selected_items():
		if item.offer:
			offers.append(item.offer)
	return offers


func trinket_selected() -> bool:
	return selected_items().any(func(item: ShelfItem) -> bool: return item.trinket != null)


func total() -> int:
	return selected_items().reduce(func(sum: int, item: ShelfItem) -> int: return sum + item.price, 0)


func toggle(item: ShelfItem) -> void:
	if item.sold or not (item.selected or item.available):
		return
	item.selected = not item.selected
	_bought = ""
	_pending.clear()
	focus = item
	_update()


func clear_selection() -> void:
	for item in items:
		item.selected = false
	_update()


# --- Building ---------------------------------------------------------------------

func _build_shelves() -> void:
	items.clear()
	focus = null
	_pending.clear()
	_bought = ""
	var common: Array = []
	var fine: Array = []
	for offer in data.shop_stock:
		(common if offer.bullet.rarity == BulletDefinition.Rarity.COMMON else fine).append(offer)
	_fill_shelf(%Common, common)
	_fill_shelf(%Fine, fine)
	_fill_shelf(%Trinkets, [data.shop_trinket] if data.shop_trinket else [])


func _fill_shelf(shelf: Control, stock: Array) -> void:
	var line: HBoxContainer = shelf.get_node("Items")
	# Reuse the editor slots, adapting to the actual stock size.
	while line.get_child_count() > stock.size():
		var extra := line.get_child(-1)
		line.remove_child(extra)
		extra.queue_free()
	while line.get_child_count() < stock.size():
		line.add_child(ITEM.instantiate())
	line.visible = not stock.is_empty()
	for i in stock.size():
		var entry = stock[i]
		var item := line.get_child(i) as ShelfItem
		item.selected = false
		if entry is AmmunitionOffer:
			item.show_round(entry)
		else:
			item.show_trinket(entry, data.economy.price_of_trinket(entry), data.shop_trinket_sold)
		if not item.toggled_item.is_connected(toggle):
			item.toggled_item.connect(toggle)
			item.hovered.connect(_show_details)
		items.append(item)


# --- Selection and checkout ---------------------------------------------------------

func _update() -> void:
	var money := data.money
	var spend := total()
	var left := money - spend
	var offers := selected_offers()
	var trinket := trinket_selected()
	for item in items:
		if not item.selected and not item.sold:
			var with_item: Array[AmmunitionOffer] = offers.duplicate()
			if item.offer:
				with_item.append(item.offer)
			item.available = selection_allowed.call(with_item, trinket or item.trinket != null)
			item.affordable = item.price <= left
		else:
			item.available = true
			item.affordable = true
		item.refresh()
	var count := selected_items().size()
	%Count.text = _bought if not _bought.is_empty() else ("Nothing selected" if count == 0 else "%d %s selected" % [count, "item" if count == 1 else "items"])
	%Count.add_theme_color_override(&"font_color", purchase_color if not _bought.is_empty() else count_color)
	%After.text = "Money $%d" % money if count == 0 else ("Money after: $%d" % left if left >= 0 else "Need $%d more" % -left)
	%After.add_theme_color_override(&"font_color", money_color if left >= 0 else shortage_color)
	%Total.text = "$%d" % spend
	buy.text = "Not enough money" if left < 0 else "Buy selected"
	buy.disabled = count == 0 or left < 0 or not selection_allowed.call(offers, trinket)
	_show_details(focus)


func _show_details(item: ShelfItem) -> void:
	focus = item
	if item == null:
		%DetailTitle.text = tip_title
		%DetailText.text = tip_text
		%DetailStatus.text = ""
		%DetailArt.texture = null
		%DetailArt.modulate = Color.WHITE
		%DetailRarity.text = tip_label
		%DetailRarity.add_theme_stylebox_override(&"normal", tip_style)
		%DetailRarity.add_theme_color_override(&"font_color", tip_color)
		return
	%DetailTitle.text = item.title()
	%DetailText.text = item.description()
	%DetailStatus.text = "Sold out" if item.sold else ("Selected" if item.selected else "")
	%DetailArt.texture = item.art.texture
	%DetailArt.modulate = item.art.modulate
	_rarity_chip(item.rarity_name(), item.rarity_color(), rarity_ink)


func _rarity_chip(text: String, background: Color, ink: Color) -> void:
	var chip := %DetailRarity as Label
	chip.text = text
	if tip_style is StyleBoxFlat:
		var box := tip_style.duplicate() as StyleBoxFlat
		box.bg_color = background
		chip.add_theme_stylebox_override(&"normal", box)
	chip.add_theme_color_override(&"font_color", ink)


func _on_buy() -> void:
	if buy.disabled:
		return
	_pending = selected_items()
	purchase_requested.emit(selected_offers(), trinket_selected())
