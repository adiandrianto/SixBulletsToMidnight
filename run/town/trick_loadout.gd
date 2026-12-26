extends VBoxContainer

## The same picker stages a saved starting kit or commits a single town swap.
signal changed
signal draft_changed(ids: PackedStringArray)

const Style := preload("res://ui/loadout_style.gd")
@export var row_scene: PackedScene
var run: RunData
var collection: Collection
var selected := 0
var choices: Dictionary[StringName, Button] = {}
var equipped: Array[TrickDefinition] = []
var candidate: TrickDefinition
var starting := false


func _ready() -> void:
	Style.panel($Body/Choices)
	Style.panel($Body/Comparison)
	Style.action(%Apply)
	Style.label(%Heading, 13, Style.GOLD)
	Style.label(%Swap, 11, Style.GOLD)
	Style.label(%Contents, 10, Style.IVORY)
	Style.label(%Candidate, 10, Style.GOLD)
	for label: Label in [%CurrentEffect, %Effect]:
		label.add_theme_font_override("font", preload("res://ui/font/static/Bitter-Medium.ttf"))
		label.add_theme_color_override("font_color", Style.IVORY)
	%Apply.pressed.connect(apply_choice)
	for i in DuelCatalog.MAX_TRICKS:
		var slot := Button.new()
		Style.row(slot, true)
		slot.custom_minimum_size.y = 35
		slot.add_theme_color_override("icon_disabled_color", Color.WHITE)
		slot.pressed.connect(select_slot.bind(i))
		%Slots.add_child(slot)
		var nameplate := Label.new()
		Style.label(nameplate, 9)
		slot.add_child(nameplate)
		nameplate.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		nameplate.offset_top = -16
		nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nameplate.clip_text = true
		for state in ["normal", "pressed", "hover_pressed", "disabled", "hover"]:
			slot.get_theme_stylebox(state).content_margin_bottom = 15


func display(data: RunData, query: Collection) -> void:
	run = data
	starting = false
	configure(query, run.starting_tricks)


func display_starting(query: Collection, tricks: Array[TrickDefinition]) -> void:
	starting = true
	configure(query, tricks)


func configure(query: Collection, tricks: Array[TrickDefinition]) -> void:
	collection = query
	equipped = tricks.duplicate()
	selected = 0
	%Apply.visible = not starting
	for label: Label in [%CurrentEffect, %Effect]:
		label.add_theme_font_size_override("font_size", 9 if starting else 10)
		label.add_theme_constant_override("line_spacing", -2)
	for row in choices.values():
		row.get_parent().remove_child(row)
		row.queue_free()
	choices.clear()
	if collection:
		for trick in DuelCatalog.all_tricks():
			var id := trick.get_id()
			var row := row_scene.instantiate() as Button
			var list: VBoxContainer = %Available if can_equip(id) else %Locked
			list.add_child(row)
			Style.row(row)
			row.text = trick.title
			row.add_theme_font_size_override("font_size", 9 if starting else 11)
			Style.label(row.get_node("Cost"), 9, Style.GOLD)
			row.pressed.connect(choose.bind(trick))
			row.focus_entered.connect(preview.bind(trick))
			for state in ["normal", "pressed", "hover_pressed", "disabled", "hover"]:
				row.get_theme_stylebox(state).content_margin_right = 28 if starting else 63
			if starting:
				row.mouse_entered.connect(preview.bind(trick))
			choices[id] = row
	refresh()


func can_equip(id: StringName) -> bool:
	if not collection or not collection.is_unlocked(Collection.Kind.TRICK, id):
		return false
	if starting or not run.campaign_trick_progression:
		return true
	var trick := Collection.find(Collection.Kind.TRICK, id)
	if trick in DuelCatalog.STARTING_TRICKS:
		return true
	for condition in Collection.rule_for(trick).conditions:
		var required := collection.chapter_index(condition.chapter_id)
		if required >= 0 and required < collection.chapter_index(run.chapter.id):
			return true
	return false


func select_slot(index: int) -> void:
	if index == DuelCatalog.RELOAD_SLOT or index >= equipped.size():
		return
	selected = index
	refresh()


func choose(trick: TrickDefinition) -> void:
	preview(trick)
	if starting and candidate == trick:
		apply_choice()


func preview(trick: TrickDefinition) -> void:
	if not trick or selected >= equipped.size():
		return
	var row := choices[trick.get_id()]
	if not row.visible or row.disabled:
		return
	candidate = trick
	for id in choices:
		choices[id].set_pressed_no_signal(choices[id] == row)
	var other := equipped.find(trick)
	%Candidate.text = "%s   %d TP" % [trick.title, trick.cost]
	%Effect.text = trick.description
	%Details.scroll_vertical = 0
	%Apply.disabled = false
	%Apply.text = "Swap slots %d & %d" % [selected + 1, other + 1] if other >= 0 else "Equip in slot %d" % (selected + 1)


func apply_choice() -> void:
	if not candidate or selected >= equipped.size() or selected == DuelCatalog.RELOAD_SLOT:
		return
	if not can_equip(candidate.get_id()):
		return
	var next := equipped.duplicate()
	var other := next.find(candidate)
	if other == selected or other == DuelCatalog.RELOAD_SLOT:
		return
	if other >= 0:
		next[other] = next[selected]
	next[selected] = candidate
	var ids := PackedStringArray(next.map(func(t: TrickDefinition): return t.get_id()))
	if StartingLoadout.resolve_tricks(ids, collection.profile).is_empty():
		return
	equipped = next
	refresh()
	%Slots.get_child(selected).grab_focus()
	if starting:
		draft_changed.emit(ids)
	else:
		run.starting_tricks = next
		changed.emit()


func refresh() -> void:
	%Heading.text = "%s Tricks    %d / %d" % ["Starting" if starting else "Equipped", equipped.size(), DuelCatalog.MAX_TRICKS]
	for slot: Button in %Slots.get_children():
		var i := slot.get_index()
		var fixed := i == DuelCatalog.RELOAD_SLOT
		var filled := i < equipped.size()
		slot.disabled = fixed or not filled
		slot.set_pressed_no_signal(i == selected and filled)
		slot.text = str(i + 1) + ("  FIXED" if fixed else "")
		slot.add_theme_font_size_override("font_size", 8 if fixed and starting else 10)
		var nameplate := slot.get_child(0) as Label
		var font_size := 9 if starting else 10
		nameplate.add_theme_font_size_override("font_size", font_size)
		if filled:
			var trick := equipped[i]
			slot.icon = trick.icon
			nameplate.text = trick.title
			slot.tooltip_text = "%s   %d TP%s\n%s" % [trick.title, trick.cost, " (fixed)" if fixed else "", trick.description]
		else:
			slot.icon = Style.LOCK
			nameplate.text = "Clear Ch. 1"
			slot.tooltip_text = "Complete Chapter 1 to equip Wild Chamber."
		# Center the full caption in the narrowest slot, including Fan the Hammer.
		var width := ceilf(Style.BODY.get_string_size(nameplate.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 2
		nameplate.anchor_left = 0.5
		nameplate.anchor_right = 0.5
		nameplate.offset_left = -width / 2
		nameplate.offset_right = width / 2
		nameplate.pivot_offset.x = width / 2
		nameplate.scale.x = minf(1.0, (58.0 if starting else 88.0) / width)
	if selected < equipped.size():
		var current := equipped[selected]
		%Contents.text = "Slot %d  /  %s   %d TP" % [selected + 1, current.title, current.cost]
		%CurrentEffect.text = current.description
	candidate = null
	%Apply.disabled = true
	%Candidate.text = "No swaps available"
	%Effect.text = ""
	for trick in DuelCatalog.all_tricks():
		var id := trick.get_id()
		if not choices.has(id):
			continue
		var row := choices[id]
		var index := equipped.find(trick)
		row.visible = index != selected and index != DuelCatalog.RELOAD_SLOT
		var locked := not can_equip(id)
		row.disabled = not row.visible or locked
		row.icon = Style.LOCK if locked else trick.icon
		row.modulate.a = 0.78 if locked else 1.0
		row.add_theme_color_override("icon_disabled_color", Color.WHITE)
		var cost := "%d TP" % trick.cost
		var status := ""
		if locked:
			var ways := PackedStringArray()
			for requirement in collection.requirements(Collection.Kind.TRICK, id):
				ways.append(requirement.text)
			status = " or ".join(ways)
			if not starting:
				for condition in Collection.rule_for(trick).conditions:
					var chapter := collection.chapter_index(condition.chapter_id)
					if chapter >= 0:
						cost += "    Ch. %d" % (chapter + 1)
						break
		elif index < 0:
			%Available.move_child(row, 0)
		elif not starting:
			cost += "    Slot %d" % (index + 1)
		row.get_node("Cost").text = cost
		row.tooltip_text = "%s   %d TP\n%s" % [trick.title, trick.cost, trick.description]
		if status:
			row.tooltip_text += "\n" + status
	%List.scroll_vertical = 0
	for row: Button in %Available.get_children():
		if row.visible:
			preview(Collection.find(Collection.Kind.TRICK, choices.find_key(row)))
			break
