class_name ShelfItem
extends VBoxContainer
## One item on the Gunsmith's shelf: a round or a trinket standing on a plank,
## with its price tag hanging below. Click to select, click again to put it back.

signal toggled_item(item: ShelfItem)
signal hovered(item: ShelfItem)

const RARITY_THEME := preload("res://prefabs/bullet_theme.tres")
@export var trinket_color := Color(0.37, 0.48, 0.54)
@export_range(0.0, 1.0) var disabled_opacity := 0.45
@export_group("Price tag")
@export var selected_tag: StyleBox
@export var short_tag: StyleBox
@export var unavailable_tag: StyleBox
@export var short_ink := Color(0.85, 0.52, 0.47)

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


@onready var normal_tag: StyleBox = tag.get_theme_stylebox("normal")
@onready var normal_ink: Color = tag.get_theme_color("font_color")


func _ready() -> void:
	button.pressed.connect(func() -> void: toggled_item.emit(self))
	button.mouse_entered.connect(func() -> void: hovered.emit(self))
	button.focus_entered.connect(func() -> void: hovered.emit(self))


func show_round(item: AmmunitionOffer) -> void:
	offer = item
	trinket = null
	price = item.price
	sold = item.sold
	art.texture = BulletPresentation.side_art(item.bullet)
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
		return trinket_color
	return RARITY_THEME.get_color(BulletPresentation.rarity(offer.bullet).to_lower(), &"Bullet")


func refresh() -> void:
	if not is_node_ready():
		return
	if sold:
		selected = false
	button.disabled = sold or not (selected or available)
	button.tooltip_text = title()
	button.set_pressed_no_signal(selected)
	check_badge.visible = selected
	stamp.visible = sold
	art.self_modulate.a = disabled_opacity if sold or not (selected or available) else 1.0
	tag.text = "Sold" if sold else "$%d" % price
	var style := normal_tag
	var ink := normal_ink
	if selected:
		style = selected_tag
	elif not sold and not affordable:
		style = short_tag
		ink = short_ink
	elif sold or not available:
		style = unavailable_tag
	tag.add_theme_stylebox_override(&"normal", style)
	tag.add_theme_color_override(&"font_color", ink)
