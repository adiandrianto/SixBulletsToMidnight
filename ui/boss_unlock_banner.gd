extends Control

signal dismissed

const NUMERALS := ["I", "II", "III", "IV", "V", "VI"]
const STAR := preload("res://assets/icons/hub_star.png")
const K := Collection.Kind
var tiles: Array[Control] = []
var animation: Tween
var ready_to_continue := false
var footer := ""

func _ready() -> void:
	# F6 previews the authored pair without starting a campaign.
	if get_tree().current_scene == self:
		tiles.assign([%Rows.get_node("Row/First"), %Rows.get_node("Row/Second")])
		footer = %Foot.text
		dismissed.connect(get_tree().quit)
		start_reveal()

func display(manager: CampaignManager, chapter: ChapterData, reveal: Dictionary) -> void:
	%Street.texture = chapter.boss_background
	%Street.material = chapter.boss_sky
	var index := manager.chapters.find(chapter)
	var number: String = NUMERALS[index] if index >= 0 and index < NUMERALS.size() else str(index + 1)
	%Chapter.text = "CHAPTER %s CLEARED" % number
	var next := manager.find_chapter(reveal.get("next", ""))
	var entries: Array[Dictionary] = []
	var only_tricks := true
	var only_replays := true
	for key: String in reveal.get("entries", []):
		var entry := resolve(manager, key)
		if entry.is_empty():
			continue
		entries.append(entry)
		only_tricks = only_tricks and key.get_slice(":", 0) in ["TRICK", "REPEAT"]
		only_replays = only_replays and key.begins_with("REPEAT:")
	if entries.is_empty():
		if not next:
			dismissed.emit()
			return
		entries.append({"name": next.town_name, "type": next.display_name, "detail": "Your next hunt awaits.", "icon": STAR})
		only_tricks = false
		only_replays = false
	%Heading.text = "New Unlocks"
	if only_replays:
		%Heading.text = "Available Again"
	elif only_tricks:
		%Heading.text = "New Trick Unlocked" if entries.size() == 1 else "New Tricks Unlocked"
	footer = "Available in your Loadout" if only_tricks else "Hunter’s Hideout"
	if next:
		footer += "   ·   %s unlocked" % next.display_name
	%Foot.text = footer
	var first_row: HBoxContainer = %Rows.get_child(0)
	for i in range(0, entries.size(), 2):
		var row := first_row
		if i > 0:
			row = first_row.duplicate() as HBoxContainer
			%Rows.add_child(row)
		var pair := i + 1 < entries.size()
		row.get_node("Divider").visible = pair
		row.get_node("Second").visible = pair
		fill_tile(row.get_node("First"), entries[i])
		if pair:
			fill_tile(row.get_node("Second"), entries[i + 1])
	start_reveal()

func start_reveal() -> void:
	%Continue.pressed.connect(dismiss)
	%Continue.hide()
	$Intro.play("reveal")
	$Intro.advance(0)
	animation = create_tween()
	animation.tween_interval(0.45)
	for tile in tiles:
		tile.modulate.a = 0
		animation.tween_callback($Chime.play)
		animation.tween_property(tile, "modulate", Color(1.5, 1.24, 0.76), 0.08)
		animation.tween_property(tile, "modulate", Color.WHITE, 0.12)
	animation.tween_callback(finish_reveal)
	%Scroll.get_v_scroll_bar().changed.connect(update_hint)
	%Scroll.get_v_scroll_bar().value_changed.connect(update_hint.unbind(1))

func resolve(manager: CampaignManager, key: String) -> Dictionary:
	var group := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	if group == "RANK":
		var rank := manager.find_rank(id)
		if rank:
			return {"name": rank.display_name, "type": "Hunt Rank", "detail": rank.description, "icon": rank.icon}
	elif key == "MODE:last_stand" and BuildConfig.allows_last_stand():
		return {"name": "Last Stand", "type": "New mode", "detail": "Face endless bounties from the Hideout.", "icon": STAR}
	elif group == "REPEAT" or K.has(group):
		var kind: Collection.Kind = K.TRICK if group == "REPEAT" else K[group]
		var item := Collection.find(kind, id)
		if item:
			var category: String = Collection.KIND_NAMES[kind].capitalize()
			if item is TrickDefinition:
				category = "%d TP" % item.cost
				if group == "REPEAT":
					category += "   ·   Available again"
			var icon: Texture2D = BulletPresentation.side_art(item) if item is BulletDefinition else item.icon
			return {"name": Collection.title_of(item), "type": category, "detail": item.description, "icon": icon}
	return {}

func fill_tile(tile: Control, entry: Dictionary) -> void:
	tiles.append(tile)
	var title: Label = tile.get_node("%Name")
	title.text = entry.name
	if title.get_minimum_size().x > 164:
		title.add_theme_font_size_override("font_size", 10)
	tile.get_node("%Icon").texture = entry.icon
	tile.get_node("%Type").text = entry.type
	var detail: Label = tile.get_node("%Detail")
	detail.text = entry.detail
	tile.custom_minimum_size.y = maxf(118, detail.position.y + detail.get_minimum_size().y)

func update_hint() -> void:
	var bar: VScrollBar = %Scroll.get_v_scroll_bar()
	%Foot.text = footer if bar.value + bar.page >= bar.max_value else "Scroll for more   ·   " + footer

func finish_reveal() -> void:
	$Intro.seek(0.45, true)
	for tile in tiles:
		tile.modulate = Color.WHITE
	ready_to_continue = true
	%Continue.show()
	%Continue.grab_focus()

func dismiss() -> void:
	if ready_to_continue:
		ready_to_continue = false
		dismissed.emit()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not ready_to_continue:
		if event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			get_viewport().set_input_as_handled()
			animation.kill()
			finish_reveal()
	elif event.is_action_pressed("ui_down", true) or event.is_action_pressed("ui_up", true):
		var step: int = roundi(%Rows.get_child(0).size.y) + %Rows.get_theme_constant("separation")
		%Scroll.scroll_vertical += step if event.is_action("ui_down") else -step
		get_viewport().set_input_as_handled()
