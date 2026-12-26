extends Control

signal changed

const RARITY_THEME := preload("res://prefabs/bullet_theme.tres")
const BANDOLIER_ROW := preload("res://run/town/bandolier_row.tscn")
const TRINKET_ROW := preload("res://run/town/trinket_row.tscn")

var run: RunData
var ammo_rows: Dictionary[int, PanelContainer] = {}
var trinket_buttons: Dictionary[StringName, Button] = {}

func _ready() -> void:
	%Tabs.tab_changed.connect(func(_index: int) -> void:
		$MarginContainer/Columns/MarginContainer.visible = %Tabs.get_current_tab_control() != %Tricks)

func display(data: RunData, collection: Collection = null) -> void:
	%Tricks.display(data, collection)
	if not %Tricks.changed.is_connected(changed.emit):
		%Tricks.changed.connect(changed.emit)
	run = data
	var bullets := run.pouch.duplicate()
	bullets.sort_custom(func(a: BulletDefinition, b: BulletDefinition) -> bool:
		if a.rarity != b.rarity:
			return a.rarity < b.rarity
		if a.category != b.category:
			return a.category < b.category
		return a.title.naturalnocasecmp_to(b.title) < 0
	)
	for bullet in bullets:
		if ammo_rows.has(bullet.id):
			continue
		var limit: int = RunData.COPY_LIMITS.get(bullet.rarity, -1)
		var limit_text := "No copy limit" if limit < 0 else "Limit %d" % limit
		var row := BANDOLIER_ROW.instantiate() as PanelContainer
		%BandolierRows.add_child(row)
		ammo_rows[bullet.id] = row
		row.get_node("%Icon").texture = BulletPresentation.side_art(bullet)
		row.get_node("%Title").text = bullet.title
		row.get_node("%Description").text = bullet.description
		display_rarity(row.get_node("%Rarity"), bullet.rarity)
		row.get_node("%Limit").text = limit_text
		row.get_node("%Decrease").pressed.connect(adjust.bind(bullet, -1))
		row.get_node("%Increase").pressed.connect(adjust.bind(bullet, 1))
	if ammo_rows.is_empty():
		add_label(%BandolierRows, "No ammunition owned.")
	var items: Array[TrinketData] = []
	for id in run.owned_trinkets:
		items.append(TrinketManager.ITEMS[id])
	items.sort_custom(func(a: TrinketData, b: TrinketData) -> bool:
		if a.rarity != b.rarity:
			return a.rarity < b.rarity
		if a.limit != b.limit:
			return a.limit < b.limit
		return a.title.naturalnocasecmp_to(b.title) < 0
	)
	for item in items:
		var id := item.id
		var row := TRINKET_ROW.instantiate() as PanelContainer
		%TrinketRows.add_child(row)
		row.get_node("%Icon").texture = item.icon
		row.get_node("%Title").text = item.title
		row.get_node("%Description").text = item.description
		display_rarity(row.get_node("%Rarity"), item.rarity)
		var button := row.get_node("%Equip") as Button
		button.pressed.connect(toggle.bind(id))
		trinket_buttons[id] = button
	if trinket_buttons.is_empty():
		add_label(%TrinketRows, "No trinkets acquired.")
	refresh_ammo()
	refresh_summary()

func display_rarity(label: Label, rarity: BulletDefinition.Rarity) -> void:
	var rarity_name: String = BulletDefinition.Rarity.keys()[rarity]
	label.text = rarity_name.capitalize()
	label.add_theme_color_override(&"font_color", RARITY_THEME.get_color(rarity_name.to_lower(), &"Bullet"))

func add_label(parent: Control, caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func add_icon(parent: Control, texture: Texture2D, side: int) -> void:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(side, side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(icon)

func adjust(bullet: BulletDefinition, delta: int) -> void:
	if run.adjust_packed_quantity(bullet, delta):
		refresh_ammo()
		changed.emit()

func refresh_ammo() -> void:
	var total := run.loadout_rounds().size()
	%AmmoBar.max_value = run.pouch_capacity
	%AmmoBar.min_value = BountyRun.MIN_POUCH
	%AmmoBar.value = total
	%Total.text = "Ammo %d / %d\nMinimum %d" % [total, run.pouch_capacity, BountyRun.MIN_POUCH]
	var refreshed: Dictionary[int, bool] = {}
	for bullet in run.pouch:
		if refreshed.has(bullet.id):
			continue
		refreshed[bullet.id] = true
		var row := ammo_rows[bullet.id]
		var packed := run.packed_quantity(bullet)
		var owned := run.copies_of(bullet)
		row.get_node("%Decrease").disabled = packed == 0 or total <= BountyRun.MIN_POUCH
		row.get_node("%Count").text = "%d / %d owned" % [packed, owned]
		row.get_node("%Increase").disabled = packed == owned or total >= run.pouch_capacity

func toggle(id: StringName) -> void:
	var slot := run.equipped_trinkets.find(id)
	if slot < 0:
		slot = run.equipped_trinkets.size()
	if TrinketManager.equip(run, id, slot):
		refresh_summary()
		changed.emit()

func refresh_summary() -> void:
	for child in %Slots.get_children():
		%Slots.remove_child(child)
		child.queue_free()
	for slot in run.max_trinket:
		var row := HBoxContainer.new()
		%Slots.add_child(row)
		var title := "Empty"
		if slot < run.equipped_trinkets.size():
			var item := TrinketManager.ITEMS[run.equipped_trinkets[slot]]
			title = item.title
			add_icon(row, item.icon, 14)
		var label := add_label(row, title)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in trinket_buttons:
		var equipped := id in run.equipped_trinkets
		trinket_buttons[id].text = "Unequip" if equipped else "Equip"
		trinket_buttons[id].disabled = not equipped and run.equipped_trinkets.size() >= run.max_trinket
