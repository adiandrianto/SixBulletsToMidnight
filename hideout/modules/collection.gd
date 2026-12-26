extends HideoutModule

const Style := preload("res://ui/loadout_style.gd")
const K := Collection.Kind
const TABS: Array[Collection.Kind] = [K.AMMUNITION, K.TRINKET, K.REVOLVER, K.TRICK]
const TAB_NAMES := ["Ammo", "Trinkets", "Revolvers", "Tricks"]

var manager: CampaignManager
var selected: CollectionEntry
var kind: Collection.Kind = K.AMMUNITION


func _ready() -> void:
	Style.label($Heading, 14, Style.GOLD)
	Style.panel($Body/Inspector)
	Style.label(%Title, 12)
	Style.label(%Value, 13, Style.GOLD)
	Style.label(%Status, 9)
	%Status.add_theme_constant_override("line_spacing", -2)
	%Description.add_theme_font_override("font", preload("res://ui/font/static/Bitter-Medium.ttf"))
	%Description.add_theme_font_size_override("font_size", 10)
	%Description.add_theme_constant_override("line_spacing", -2)
	for title in TAB_NAMES:
		%Tabs.add_tab(title)
	%Tabs.tab_changed.connect(func(index: int) -> void:
		kind = TABS[index]
		if manager:
			fill())


func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	manager = campaign
	fill()


static func completion(query: Collection, category: Collection.Kind) -> Vector2i:
	var count := Vector2i.ZERO
	for item: Resource in Collection.items(category):
		if not Collection.retired(item):
			count.y += 1
			if query.is_unlocked(category, Collection.id_of(item)):
				count.x += 1
	return count


func fill() -> void:
	var query := manager.collection
	var all := Vector2i.ZERO
	for i in TABS.size():
		var count := completion(query, TABS[i])
		all += count
		%Tabs.set_tab_title(i, "%s %d/%d" % [TAB_NAMES[i], count.x, count.y])
	$Heading.text = "Collection  %d/%d" % [all.x, all.y]
	$Progress.max_value = maxi(1, all.y)
	$Progress.value = all.x
	var previous := selected.item if selected else null
	selected = null
	for child in %Contents.get_children():
		%Contents.remove_child(child)
		child.queue_free()
	var choice: CollectionEntry
	for item: Resource in Collection.items(kind):
		if Collection.retired(item) and kind != K.AMMUNITION:
			continue
		var entry := CollectionEntry.new()
		%Contents.add_child(entry)
		entry.show_entry(item, query)
		entry.pressed.connect(inspect.bind(entry))
		entry.focus_entered.connect(inspect.bind(entry))
		if not choice or previous == item:
			choice = entry
	%Details.visible = choice != null
	if choice:
		inspect(choice)
		if previous != choice.item:
			%List.scroll_vertical = 0


func inspect(entry: CollectionEntry) -> void:
	if selected:
		selected.set_pressed_no_signal(false)
	selected = entry
	entry.set_pressed_no_signal(true)
	var item := entry.item
	%Art.texture = entry.icon
	%Art.custom_minimum_size.x = 62 if item is RevolverData else 40
	%Title.text = entry.text
	Style.label(%Tag, 10, entry.accent)
	%Tag.text = entry.tag
	%Value.visible = item is BulletDefinition
	if item is BulletDefinition:
		%Value.text = ("%s %s" % [BulletPresentation.effect_values(item), BulletPresentation.category(item)]).strip_edges()
	%Description.text = item.description
	%Status.text = entry.requirement.replace("Claim it as a Campaign reward", "Campaign reward")
	if entry.locked and entry.requirement != "Locked":
		%Status.text = "Locked - " + %Status.text
	%Status.add_theme_color_override("font_color", Style.MUTED if entry.locked else Style.GOLD)
	%Details.scroll_vertical = 0
