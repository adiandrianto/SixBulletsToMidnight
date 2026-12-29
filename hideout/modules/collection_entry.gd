class_name CollectionEntry
extends Button

## The entire row remains focusable so locked items can be inspected too.
const Style := preload("res://ui/loadout_style.gd")
const BULLET_THEME := preload("res://prefabs/bullet_theme.tres")

var item: Resource
var detail := ""
var locked := false
var requirement := ""
var tag := ""
var accent := Style.MUTED


func show_entry(resource: Resource, query: Collection) -> void:
	item = resource
	var kind := Collection.kind_of(item)
	var id := Collection.id_of(item)
	locked = not query.is_unlocked(kind, id)
	requirement = query.requirement_text(kind, id)
	text = Collection.title_of(item).trim_suffix(" Round")
	icon = BulletPresentation.side_art(item) if item is BulletDefinition else item.icon
	modulate.a = 0.78 if locked else 1.0
	if item is BulletDefinition or item is TrinketData:
		tag = BulletDefinition.Rarity.keys()[item.rarity].capitalize()
		accent = BULLET_THEME.get_color(tag.to_lower(), &"Bullet")
	elif item is TrickDefinition:
		tag = "%d TP" % item.cost
		accent = Style.GOLD
	elif item is RevolverData:
		tag = "Revolver"

	var badge: Label = %Badge
	badge.add_theme_color_override("font_color", accent)
	%Lock.visible = locked
	badge.text = tag if kind != Collection.Kind.REVOLVER else ""
	# Reserve the name first. The inspector always repeats the full rarity.
	var available := 150 - 25 - (14 if locked else 0)
	var width := Style.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	if width + badge.get_minimum_size().x > available:
		badge.text = ""
		if width > available:
			add_theme_font_size_override("font_size", 9)
	# Each row needs its own inset. Keep the shared theme unchanged.
	var space := ceili(badge.get_minimum_size().x) + 6 + (14 if locked else 0)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := get_theme_stylebox(state).duplicate() as StyleBox
		box.content_margin_right = space
		add_theme_stylebox_override(state, box)

	var status := requirement
	if locked and requirement != "Locked":
		status = "Locked - " + requirement
	tooltip_text = "%s\n%s\n%s" % [text, item.description, status]
	detail = "[b]%s[/b]   %s\n%s\n%s" % [text, tag, TooltipHelper.colorize(item.description), status]


func _make_custom_tooltip(_for_text: String) -> Object:
	return TooltipHelper.make_tooltip(detail)
