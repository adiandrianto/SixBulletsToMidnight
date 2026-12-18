extends HideoutModule

## Every collectible by category, unlocked or locked with its requirement,
## with completion counts. Ammunition reuses the bullet reward card.

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn
const BULLET_THEME := preload("uid://d4kuy1n0ww4b2")  # res://prefabs/bullet_theme.tres
const K := Collection.Kind
const TABS: Array[Collection.Kind] = [Collection.Kind.AMMUNITION, Collection.Kind.TRINKET, Collection.Kind.REVOLVER, Collection.Kind.TRICK]
const TAB_NAMES := {Collection.Kind.AMMUNITION: "Ammunition", Collection.Kind.TRINKET: "Trinkets", Collection.Kind.REVOLVER: "Revolvers", Collection.Kind.TRICK: "Tricks"}

var tabs: TabBar
var manager: CampaignManager
var kind: Collection.Kind = Collection.Kind.AMMUNITION

func _ready() -> void:
	tabs = TabBar.new()
	tabs.name = "Tabs"
	tabs.unique_name_in_owner = true
	tabs.clip_tabs = false
	tabs.add_theme_font_size_override("font_size", 10)
	for category in TABS:
		tabs.add_tab(TAB_NAMES[category])
	$Heading.add_sibling(tabs)
	tabs.owner = self
	tabs.tab_changed.connect(func(index: int) -> void:
		kind = TABS[index]
		if manager:
			fill())

func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	manager = campaign
	fill()

## Unlocked and total collectibles of a kind (retired items excluded).
static func completion(query: Collection, category: Collection.Kind) -> Vector2i:
	var total := 0
	var owned := 0
	for item: Resource in Collection.items(category):
		if Collection.retired(item):
			continue
		total += 1
		if query.is_unlocked(category, Collection.id_of(item)):
			owned += 1
	return Vector2i(owned, total)

func fill() -> void:
	var query := manager.collection
	var all := Vector2i.ZERO
	for i in TABS.size():
		var count := completion(query, TABS[i])
		all += count
		tabs.set_tab_title(i, "%s %d/%d" % [TAB_NAMES[TABS[i]], count.x, count.y])
	$Heading.text = "Collection  %d/%d" % [all.x, all.y]
	$Heading.tooltip_text = "Unlocked collectibles across every category."
	for child in %Contents.get_children():
		%Contents.remove_child(child)
		child.queue_free()
	for item: Resource in Collection.items(kind):
		if kind == K.AMMUNITION:
			add_round(query, item)
		elif not Collection.retired(item):
			add_entry(query, item)

func add_round(query: Collection, bullet: BulletDefinition) -> void:
	var card := CARD.instantiate() as BulletRewardCard
	card.interactive = false
	%Contents.add_child(card)
	card.display(bullet)
	var id := str(bullet.id)
	var requirement := query.requirement_text(K.AMMUNITION, id)
	var locked := not query.is_unlocked(K.AMMUNITION, id)
	var availability := "Locked  /  %s" % requirement if locked and not Collection.retired(bullet) else requirement
	card.set_context(availability, locked)
	card.set_action("", availability)

func add_entry(query: Collection, item: Resource) -> void:
	var id := Collection.id_of(item)
	var locked := not query.is_unlocked(kind, id)
	var status := ("Locked  -  " + query.requirement_short(kind, id)) if locked else "Unlocked"
	var entry := CollectionEntry.new()
	%Contents.add_child(entry)
	var accent := Color(0, 0, 0, 0)
	var description := ""
	var art: Texture2D
	if item is TrinketData:
		accent = BULLET_THEME.get_color(["common", "uncommon", "rare"][clampi(item.rarity, 0, 2)], &"Bullet")
		description = "%s  -  %s" % [BulletDefinition.Rarity.keys()[item.rarity].capitalize(), item.description]
		art = item.icon
	elif item is RevolverData:
		description = item.description
		art = item.icon
	elif item is TrickDefinition:
		description = "%d TP  -  %s" % [item.cost, item.description]
		art = item.icon
	entry.show_entry(art, Collection.title_of(item), status, description, locked, accent)
	if locked:
		entry.detail += "\n" + query.requirement_text(kind, id)
