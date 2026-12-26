extends MarginContainer

const GOLD := Color("d7ac6c")
const INK := Color("0c0a09fa")
const ALERT := Color("f35a4c")

@onready var header: HBoxContainer = $LeftPanel/TPHBoxContainer
@onready var player: Control = $LeftPanel/HBoxContainer/PlayerStatus

func _ready() -> void:
	for panel: PanelContainer in [$LeftPanel/TurnPanel, player, $EnemyStatus]:
		panel.draw.connect(draw_panel.bind(panel))
	header.draw.connect(draw_loadout)
	%TrickSlots.child_entered_tree.connect(style_trick)
	player.item_rect_changed.connect(header.queue_redraw)
	%TrinketContainer.draw.connect(draw_trinkets)
	%Intent.child_entered_tree.connect(style_intent)
	for button: Button in [%Fire, %ComboList]:
		style_button(button)

# Layer two stepped silhouettes so the border stays one pixel at every size.
static func plate(c: Control, rect: Rect2, fill: Color, edge := GOLD) -> void:
	for inset in 2:
		var r := rect.grow(-inset)
		var color := edge if inset == 0 else fill
		c.draw_rect(r.grow_individual(-3, 0, -3, 0), color)
		c.draw_rect(r.grow_individual(-1, -2, -1, -2), color)
		c.draw_rect(r.grow_individual(0, -3, 0, -3), color)

static func diamond(c: Control, at: Vector2) -> void:
	c.draw_rect(Rect2(at - Vector2(2, 0), Vector2(5, 1)), GOLD)
	c.draw_rect(Rect2(at - Vector2(1, 1), Vector2(3, 3)), GOLD)
	c.draw_rect(Rect2(at - Vector2(0, 2), Vector2(1, 5)), GOLD)

func draw_panel(panel: Control) -> void:
	plate(panel, Rect2(Vector2.ZERO, panel.size), INK)
	if panel == $LeftPanel/TurnPanel:
		for x: float in [10.0, panel.size.x - 11]:
			diamond(panel, Vector2(x, 10))

func draw_loadout() -> void:
	var height: float = player.get_parent().position.y - header.position.y + player.size.y + 4
	plate(header, Rect2(0, -2, header.size.x, height + 2), INK)
	var reserve_y: float = %ReserveTitle.position.y - header.position.y
	for y: float in [8.0, reserve_y + 6]:
		diamond(header, Vector2(8, y))
		diamond(header, Vector2(header.size.x - 9, y))
		header.draw_rect(Rect2(8, y + 7, header.size.x - 16, 1), Color("55432f"))
	header.draw_rect(Rect2(55, 8, header.size.x - 105, 1), GOLD)
	header.draw_rect(Rect2(64, reserve_y + 6, header.size.x - 79, 1), GOLD)

func draw_trinkets() -> void:
	var c: Control = %TrinketContainer
	plate(c, Rect2(-6, 6, c.size.x + 12, c.size.y), INK)
	var mid := floorf(c.size.x / 2)
	c.draw_rect(Rect2(mid - 30, 0, 60, 12), INK)
	for x: float in [mid - 30, mid + 30]:
		diamond(c, Vector2(x, 6))

func style_intent(item: EnemyIntentDisplay) -> void:
	var padding := StyleBoxEmpty.new()
	padding.set_content_margin_all(3)
	item.add_theme_stylebox_override("panel", padding)
	item.draw.connect(draw_intent.bind(item))

func draw_intent(item: EnemyIntentDisplay) -> void:
	var edge := Color("99cae4") if item.data.category == EnemyIntentData.Category.BLOCK else ALERT
	plate(item, Rect2(Vector2.ZERO, item.size), Color("170a0a"), edge)
	if %Intent.get_child_count() == 1:
		var tip := Vector2(floorf(item.size.x / 2), item.size.y)
		for i in 7:
			item.draw_rect(Rect2(tip + Vector2(i - 6, i), Vector2(13 - 2 * i, 1)), edge)

func style_button(button: Button) -> void:
	var tint := Color(1.65, 2.1, 1.8) if button == %Fire else Color(1.5, 1.5, 1.5)
	for state in ["normal", "hover", "focus", "pressed"]:
		button.add_theme_color_override("icon_" + state + "_color", tint)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("931623") if button == %Fire else Color("420f13")
		box.border_color = GOLD
		if state == "disabled":
			box.bg_color = Color("392727")
			box.border_color = Color("725a45")
		elif state == "focus":
			box.draw_center = false
			box.border_color = Color.WHITE
		elif state == "hover":
			box.bg_color = box.bg_color.lightened(0.18)
		elif state == "pressed":
			box.bg_color = box.bg_color.darkened(0.35)
		box.set_border_width_all(1)
		box.set_corner_radius_all(3)
		box.anti_aliasing = false
		box.set_content_margin_all(2)
		button.add_theme_stylebox_override(state, box)


func style_trick(trick: Trick) -> void:
	trick.draw.connect(draw_trick.bind(trick))

func draw_trick(trick: Trick) -> void:
	var edge := GOLD if not trick.has_focus() else Color.WHITE
	var w := trick.size.x
	trick.draw_rect(Rect2(2, 0, w - 4, 1), edge)
	trick.draw_rect(Rect2(0, 2, 1, w - 4), edge)
	trick.draw_rect(Rect2(2, w - 1, w - 9, 1), edge)
	trick.draw_rect(Rect2(w - 1, 2, 1, w - 11), edge)
	for x: float in [1.0, w - 2]:
		trick.draw_rect(Rect2(x, 1, 1, 1), edge)
	trick.draw_rect(Rect2(1, w - 2, 1, 1), edge)
