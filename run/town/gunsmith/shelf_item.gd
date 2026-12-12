class_name ShelfItem
extends VBoxContainer
## One item on the Gunsmith's shelf: a round or a trinket standing on a plank,
## with its price tag hanging below. Click to select, click again to put it back.

signal toggled_item(item: ShelfItem)
signal hovered(item: ShelfItem)

const SIDE_ART := BulletPresentation.CATEGORY_ART
const RARITY_THEME := preload("res://prefabs/bullet_theme.tres")
const TRINKET_COLOR := Color(0.37, 0.48, 0.54)
const GOLD := Color(0.91, 0.76, 0.48)

## A round offer, or null when this is the trinket.
var offer: AmmunitionOffer
var trinket: TrinketData
var price := 0
var sold := false
var selected := false
## False when it can't join the selection (copy limit, already owned).
var available := true
## False when the money left after the current selection can't cover it.
var affordable := true

@onready var button: Button = %Button
@onready var art: TextureRect = %Art
@onready var check_badge: Label = %Check
@onready var stamp: Label = %Sold
@onready var tag: Label = %Tag


func _ready() -> void:
	button.pressed.connect(func() -> void: toggled_item.emit(self))
	button.mouse_entered.connect(func() -> void: hovered.emit(self))
	button.focus_entered.connect(func() -> void: hovered.emit(self))
	var badge := StyleBoxFlat.new()
	badge.bg_color = GOLD
	check_badge.add_theme_stylebox_override(&"normal", badge)


func show_round(item: AmmunitionOffer) -> void:
	offer = item
	trinket = null
	price = item.price
	sold = item.sold
	art.texture = SIDE_ART.get(item.bullet.category)
	art.modulate = BulletPresentation.WILD_TINT if item.bullet.category == BulletDefinition.Category.WILD else Color.WHITE
	refresh()


func show_trinket(item: TrinketData, item_price: int, is_sold: bool) -> void:
	offer = null
	trinket = item
	price = item_price
	sold = is_sold
	art.texture = item.icon
	art.modulate = Color.WHITE
	refresh()


func title() -> String:
	return offer.bullet.title if offer else trinket.title


func description() -> String:
	return offer.bullet.description if offer else trinket.description


func rarity_name() -> String:
	return BulletPresentation.rarity(offer.bullet).to_upper() if offer else "TRINKET"


func rarity_color() -> Color:
	if not offer:
		return TRINKET_COLOR
	return RARITY_THEME.get_color(BulletPresentation.rarity(offer.bullet).to_lower(), &"Bullet")


func refresh() -> void:
	if not is_node_ready():
		return
	if sold:
		selected = false
	button.disabled = sold or not (selected or available)
	button.tooltip_text = "%s · $%d" % [title(), price]
	button.add_theme_stylebox_override(&"normal", _frame(selected))
	button.add_theme_stylebox_override(&"hover", _frame(selected, true))
	button.add_theme_stylebox_override(&"pressed", _frame(selected, true))
	button.add_theme_stylebox_override(&"focus", _frame(selected, true))
	button.add_theme_stylebox_override(&"disabled", _frame(false))
	check_badge.visible = selected
	stamp.visible = sold
	art.self_modulate.a = 0.45 if sold or not (selected or available) else 1.0
	tag.text = "Sold" if sold else "$%d" % price
	var paper := Color(0.85, 0.80, 0.69)
	var ink := Color(0.17, 0.13, 0.10)
	if selected:
		paper = GOLD
	elif not sold and not affordable:
		paper = Color(0.23, 0.11, 0.09)
		ink = Color(0.85, 0.52, 0.47)
	elif sold or not available:
		paper = Color(0.35, 0.32, 0.28)
	var box := StyleBoxFlat.new()
	box.bg_color = paper
	box.content_margin_left = 3
	box.content_margin_right = 3
	tag.add_theme_stylebox_override(&"normal", box)
	tag.add_theme_color_override(&"font_color", ink)


func _frame(on: bool, hover := false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(GOLD, 0.14) if on else (Color(1, 1, 1, 0.06) if hover else Color(0, 0, 0, 0))
	box.border_color = GOLD if on else Color(GOLD, 0.35 if hover else 0.0)
	box.set_border_width_all(1)
	box.border_width_bottom = 0
	return box
