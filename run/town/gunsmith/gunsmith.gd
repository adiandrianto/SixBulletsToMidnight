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
const MUTED := Color(0.616, 0.569, 0.486)
const PAPER := Color(0.81, 0.76, 0.663)
const SHORT := Color(0.88, 0.48, 0.42)
const GOLD := Color(0.91, 0.76, 0.48)
const SHELF_LABEL_SIZE := 7
const SHELF_LABEL_INSET := 18

## The cabinet's art (237×219). Empty shows the placeholder and plank guides.
@export var cabinet_texture: Texture2D:
	set(value):
		cabinet_texture = value
		if is_node_ready():
			_apply_cabinet()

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
@onready var engrave: Button = %Engrave
@onready var bench: EngravingBench = %EngravingBench


func _ready() -> void:
	buy.pressed.connect(_on_buy)
	buy.set_meta(&"sfx", &"")
	engrave.pressed.connect(open_bench)
	bench.closed.connect(close_bench)
	bench.engrave_requested.connect(engraving_requested.emit)
	_apply_cabinet()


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
	engrave.text = "Engrave a round · $%d" % data.economy.engraving_price
	engrave.disabled = not data.pouch.any(RunData.supports_engraving) and not bench.visible
	if bench.visible:
		bench.refresh()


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
	_show_details(item)
	_update()


func clear_selection() -> void:
	for item in items:
		item.selected = false
	_update()


# --- Building ---------------------------------------------------------------------

func _build_shelves() -> void:
	items.clear()
	var common: Array = []
	var fine: Array = []
	for offer in data.shop_stock:
		(common if offer.bullet.rarity == BulletDefinition.Rarity.COMMON else fine).append(offer)
	_fill_shelf(%Common, "Common rounds", "$%d each" % data.economy.ammunition_prices[BulletDefinition.Rarity.COMMON], common)
	_fill_shelf(%Fine, "Fine rounds", "Uncommon $%d · Rare $%d" % [data.economy.ammunition_prices[BulletDefinition.Rarity.UNCOMMON], data.economy.ammunition_prices[BulletDefinition.Rarity.RARE]], fine)
	var trinket_note := "$%d / $%d / $%d by rarity" % [data.economy.trinket_prices[BulletDefinition.Rarity.COMMON], data.economy.trinket_prices[BulletDefinition.Rarity.UNCOMMON], data.economy.trinket_prices[BulletDefinition.Rarity.RARE]]
	_fill_shelf(%Trinkets, "Trinkets", trinket_note, [data.shop_trinket] if data.shop_trinket else [])


func _fill_shelf(shelf: VBoxContainer, label: String, note: String, stock: Array) -> void:
	for child in shelf.get_children():
		shelf.remove_child(child)
		child.queue_free()
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_header_margin())
	header.add_child(_label(label.to_upper(), SHELF_LABEL_SIZE, GOLD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)
	header.add_child(_label("Sold out" if stock.is_empty() else note, SHELF_LABEL_SIZE, PAPER))
	header.add_child(_header_margin())
	shelf.add_child(header)
	var row := Control.new()
	row.custom_minimum_size = Vector2(0, 47)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shelf.add_child(row)
	# Where the plank sits: matches the gap between an item and its tag.
	var plank := ColorRect.new()
	plank.name = "PlankGuide"
	plank.color = Color(0.54, 0.49, 0.41, 0.35)
	plank.anchor_right = 1.0
	plank.offset_left = -4
	plank.offset_right = 4
	plank.offset_top = 31
	plank.offset_bottom = 36
	plank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plank.visible = cabinet_texture == null
	row.add_child(plank)
	var line := HBoxContainer.new()
	line.anchor_right = 1.0
	line.anchor_bottom = 1.0
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override(&"separation", 13)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	for entry in stock:
		var item := ITEM.instantiate() as ShelfItem
		line.add_child(item)
		if entry is AmmunitionOffer:
			item.show_round(entry)
		else:
			item.show_trinket(entry, data.economy.price_of_trinket(entry), data.shop_trinket_sold)
		item.toggled_item.connect(toggle)
		item.hovered.connect(_show_details)
		items.append(item)


## Keeps the shelf labels clear of the cabinet's corner brackets.
func _header_margin() -> Control:
	var margin := Control.new()
	margin.custom_minimum_size.x = SHELF_LABEL_INSET
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return margin


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	return label


func _apply_cabinet() -> void:
	%CabinetArt.texture = cabinet_texture
	%Placeholder.visible = cabinet_texture == null
	for guide in find_children("PlankGuide", "ColorRect", true, false):
		guide.visible = cabinet_texture == null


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
	%Count.add_theme_color_override(&"font_color", GOLD if not _bought.is_empty() else MUTED)
	%After.text = "Money $%d" % money if count == 0 else ("Money after: $%d" % left if left >= 0 else "Need $%d more" % -left)
	%After.add_theme_color_override(&"font_color", PAPER if left >= 0 else SHORT)
	%Total.text = "$%d" % spend
	buy.text = "Not enough money" if left < 0 else "Buy selected"
	buy.disabled = count == 0 or left < 0 or not selection_allowed.call(offers, trinket)
	if focus == null:
		_show_details(null)


func _show_details(item: ShelfItem) -> void:
	focus = item
	if item == null:
		%DetailTitle.text = "Pick from the shelf"
		%DetailText.text = "Click items to add them. Click again to put one back."
		%DetailPrice.text = ""
		%DetailArt.texture = null
		_rarity_chip("TIP", Color(0.23, 0.19, 0.15), PAPER)
		return
	%DetailTitle.text = item.title()
	%DetailText.text = item.description()
	%DetailPrice.text = "Sold out" if item.sold else ("$%d · selected" % item.price if item.selected else "$%d" % item.price)
	%DetailArt.texture = item.art.texture
	%DetailArt.modulate = item.art.modulate
	_rarity_chip(item.rarity_name(), item.rarity_color(), Color(0.1, 0.08, 0.06))


func _rarity_chip(text: String, background: Color, ink: Color) -> void:
	var chip := %DetailRarity as Label
	chip.text = text
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.content_margin_left = 2
	box.content_margin_right = 2
	chip.add_theme_stylebox_override(&"normal", box)
	chip.add_theme_color_override(&"font_color", ink)


func _on_buy() -> void:
	if buy.disabled:
		return
	_pending = selected_items()
	purchase_requested.emit(selected_offers(), trinket_selected())
