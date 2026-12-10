class_name CollectionEntry
extends Button

## One trinket, revolver or Trick in the Hideout collection. Locked entries are
## dimmed and name their unlock requirement; the tooltip uses the shared
## TooltipHelper keyword colours.

var detail := ""
var locked := false

func show_entry(art: Texture2D, title: String, status: String, description: String, is_locked: bool, accent := Color(0, 0, 0, 0)) -> void:
	icon = art
	expand_icon = false
	add_theme_constant_override("icon_max_width", 18)
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	autowrap_mode = TextServer.AUTOWRAP_OFF
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 30)
	add_theme_font_size_override("font_size", 10)
	text = "%s\n%s" % [title, status]
	locked = is_locked
	modulate = Color(1, 1, 1, 0.55) if locked else Color.WHITE
	if accent.a > 0:
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			add_theme_color_override(state, accent)
	detail = "[b]%s[/b]\n%s\n%s" % [title, TooltipHelper.colorize(description), status]
	tooltip_text = "%s\n%s\n%s" % [title, description, status]

func _make_custom_tooltip(_for_text: String) -> Object:
	return TooltipHelper.make_tooltip(detail)
