extends RefCounted

## Shared ink, type and button states for the collection and trick pickers.
const BODY := preload("res://ui/font/static/Bitter-Bold.ttf")
const LOCK := preload("res://ui/loadout_lock.svg")
const GOLD := Color("f4c469")
const IVORY := Color("f5e6c9")
const MUTED := Color("c3ae92")


static func box(fill: Color, edge: Color, margin := 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.anti_aliasing = false
	style.set_content_margin_all(margin)
	return style


static func panel(node: PanelContainer) -> void:
	node.add_theme_stylebox_override("panel", box(Color("120f0e"), Color("866944"), 4))


static func row(button: Button, slot := false) -> void:
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.clip_text = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 16)
	button.add_theme_constant_override("h_separation", 3)
	button.add_theme_font_override("font", BODY)
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_color_override("font_color", IVORY)
	button.add_theme_color_override("font_hover_color", GOLD)
	button.add_theme_color_override("font_pressed_color", IVORY)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", box(Color("171311"), Color("796244" if slot else "423328")))
	button.add_theme_stylebox_override("hover", box(Color("30221a"), Color("c29254")))
	button.add_theme_stylebox_override("disabled", box(Color("141211"), Color("514332")))
	var selected := box(Color("641e18" if slot else "392518"), GOLD)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, IVORY))


static func action(button: Button) -> void:
	button.add_theme_font_override("font", BODY)
	button.add_theme_font_size_override("font_size", 11)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var fill := GOLD if state == "normal" else Color("ffdd9a")
		button.add_theme_stylebox_override(state, box(fill, Color("8a5a22"), 3))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color("211509"))
	button.add_theme_stylebox_override("disabled", box(Color("302820"), Color("645039"), 3))
	button.add_theme_color_override("font_disabled_color", MUTED)


static func label(node: Label, height: int, tint := IVORY) -> void:
	node.add_theme_font_override("font", BODY)
	node.add_theme_font_size_override("font_size", height)
	node.add_theme_color_override("font_color", tint)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
