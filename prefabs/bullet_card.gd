class_name BulletCard
extends PanelContainer
## A bullet shown as a card: in the gunsmith, on reward screens, in the pouch
## and in the hideout. The card frame and the rarity badge take the rarity
## colour from bullet_theme.tres (Bullet/colors/common, uncommon, rare).
##
## Clicks go through %HitArea, an invisible Button over the whole card, so the
## card behaves like a button (pressed, disabled, toggle, focus, UI sounds)
## while the layout stays a PanelContainer you can edit freely.

signal pressed

const THEME_TYPE := &"Bullet"
## Dark text on the coloured rarity badge.
const BADGE_TEXT := Color(0.086, 0.063, 0.051)

## Shown on the action bar when nothing else is set, e.g. on reward cards.
@export var default_action := "TAKE"
## Optional text detail for cards with a single action-bar label beside the action.
@export var detail_label: Label
## False for cards that only display (the pouch list): no hover, no clicks.
@export var interactive := true:
	set(value):
		interactive = value
		if is_node_ready():
			_apply_state()

var bullet: BulletDefinition
## Card summary (title, category, rarity, values, description, context),
## also used as the tooltip.
var text := ""
var context := ""
var locked := false
var disabled := false:
	set(value):
		disabled = value
		if is_node_ready():
			_apply_state()
var toggle_mode := false:
	set(value):
		toggle_mode = value
		if is_node_ready():
			hit_area.toggle_mode = value
var button_pressed: bool:
	get:
		return hit_area.button_pressed if is_node_ready() else false

var action_text := ""
var action_detail := ""

@onready var hit_area: Button = %HitArea
@onready var rarity_badge: PanelContainer = %RarityBadge
@onready var action_bar: PanelContainer = %ActionBar

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL if interactive else Control.FOCUS_NONE
	hit_area.toggle_mode = toggle_mode
	hit_area.pressed.connect(pressed.emit)
	hit_area.toggled.connect(func(_on: bool) -> void: _apply_state())
	# Screens choose the click sound with set_meta(&"sfx", ...) on the card.
	hit_area.button_down.connect(func() -> void:
		if has_meta(&"sfx"):
			hit_area.set_meta(&"sfx", get_meta(&"sfx")))
	hit_area.mouse_entered.connect(func() -> void: hit_area.tooltip_text = tooltip_text)
	%ActionLabel.get_parent().resized.connect(_fit_action_bar)
	# grab_focus() on the card focuses the clickable layer.
	focus_entered.connect(focus_hit_area, CONNECT_DEFERRED)
	refresh_card()

func focus_hit_area() -> void:
	if is_inside_tree() and has_focus():
		hit_area.grab_focus()

## Shows a bullet; null clears the card.
func setup(definition: BulletDefinition) -> void:
	if bullet and bullet.changed.is_connected(refresh_card):
		bullet.changed.disconnect(refresh_card)
	bullet = definition
	if bullet:
		bullet.changed.connect(refresh_card)
	refresh_card()

## Extra line for the tooltip and the action bar detail, e.g. a price or
## "3 owned". locked dims the card (not yet unlocked).
func set_context(detail: String, is_locked := false) -> void:
	context = detail
	locked = is_locked
	if action_detail.is_empty() or action_detail == context:
		action_detail = detail
	refresh_card()

## Text on the action bar, e.g. set_action("BUY", "$4"). An empty
## action hides the bar.
func set_action(action: String, detail := "") -> void:
	action_text = action
	action_detail = detail
	refresh_card()

func set_pressed_no_signal(on: bool) -> void:
	hit_area.set_pressed_no_signal(on)
	_apply_state()

func refresh_card() -> void:
	if not is_node_ready():
		return
	if bullet == null:
		text = ""
		tooltip_text = ""
		return
	var category := BulletPresentation.category(bullet)
	var rarity := BulletPresentation.rarity(bullet)
	var values := BulletPresentation.effect_values(bullet)
	text = "%s%s\n%s · %s%s\n%s" % [bullet.title, " (engraved +%d)" % RunData.engraving(bullet) if RunData.engraving(bullet) > 0 else "", category, rarity,
		" · " + values if not values.is_empty() else "", bullet.description]
	if not context.is_empty():
		text += "\n" + context
	tooltip_text = text
	%Icon.texture = BulletPresentation.CATEGORY_ART.get(bullet.category)
	%NameLabel.text = bullet.title.trim_suffix(" Round")
	var engraved := RunData.engraving(bullet)
	if engraved > 0:
		%NameLabel.text += " +%d" % engraved
	%RarityFrame.self_modulate = get_theme_color(BulletPresentation.rarity(bullet).to_lower(), &"Bullet")
	%RarityLabel.text = rarity.to_upper()
	%Amount.text = values
	%Amount.visible = not values.is_empty()
	%Effect.text = category
	var action := action_text if not action_text.is_empty() else default_action
	%ActionLabel.text = action
	if detail_label:
		detail_label.text = action_detail
	action_bar.visible = interactive and not action.is_empty() or not action_detail.is_empty()
	_fit_action_bar()
	_apply_rarity_colors(rarity)
	_apply_state()

## Narrow cards (e.g. three per row) show only the price on the action bar;
## the gold bar itself reads as the action. Wider cards show both.
func _fit_action_bar() -> void:
	var label: Label = %ActionLabel
	if action_detail.is_empty():
		label.visible = true
		return
	var row := label.get_parent() as HBoxContainer
	var needed := label.get_combined_minimum_size().x
	for child in row.get_children():
		if child == label or not child is Control or not child.visible:
			continue
		var width: float = child.get_combined_minimum_size().x
		if child is Label and child.clip_text:
			var font: Font = child.get_theme_font(&"font")
			width = maxf(width, font.get_string_size(child.text, HORIZONTAL_ALIGNMENT_LEFT, -1, child.get_theme_font_size(&"font_size")).x)
		needed += width + row.get_theme_constant(&"separation")
	label.visible = row.size.x <= 0.0 or needed <= row.size.x

func rarity_color() -> Color:
	return get_theme_color(BulletPresentation.rarity(bullet).to_lower(), THEME_TYPE) if bullet else Color.WHITE

func _apply_rarity_colors(rarity: String) -> void:
	var color := get_theme_color(rarity.to_lower(), THEME_TYPE)
	# Card frame: the panel border.
	var frame := (get_theme_stylebox(&"panel", THEME_TYPE) as StyleBoxFlat).duplicate() as StyleBoxFlat
	frame.border_color = color
	add_theme_stylebox_override(&"panel", frame)
	# Rarity label background.
	var badge := (rarity_badge.get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	badge.bg_color = color
	rarity_badge.add_theme_stylebox_override(&"panel", badge)
	%RarityLabel.add_theme_color_override(&"font_color", BADGE_TEXT)

func _apply_state() -> void:
	hit_area.disabled = disabled or not interactive
	hit_area.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	hit_area.focus_mode = Control.FOCUS_ALL if interactive else Control.FOCUS_NONE
	focus_mode = Control.FOCUS_ALL if interactive else Control.FOCUS_NONE
	# Unavailable cards (can't afford, sold, not unlocked) are dimmed;
	# display-only cards keep full colour.
	var dim := locked or (interactive and disabled and not hit_area.button_pressed)
	modulate = Color(0.62, 0.6, 0.58) if dim else Color.WHITE
