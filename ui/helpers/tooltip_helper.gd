class_name TooltipHelper
extends RefCounted

const KEYWORD_COLORS := {
	"Attack": "#D94C49",
	"Guard": "#6CA6CF",
	"BLOCK": "#6CA6CF",
	"Poison": "#9DBE53",
	"Burn": "#ED8A42",
	"Focus": "#E1BB62",
	"Recovery": "#58BBA7",
	"HP": "#58BBA7",
	"TP": "#E1BB62"
}

static func colorize(value: String) -> String:
	for keyword in KEYWORD_COLORS:
		value = value.replace(
			keyword,
			"[color=%s]%s[/color]" % [
				KEYWORD_COLORS[keyword], keyword
			]
		)
	return value

static func make_tooltip(value: String) -> Control:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.custom_minimum_size.x = 240
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", 8)
	label.text = value
	return label
