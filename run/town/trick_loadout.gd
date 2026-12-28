extends VBoxContainer

## The same picker stages a saved starting kit or commits a single town swap.
signal changed
signal draft_changed(ids: PackedStringArray)

@export var lock_icon: Texture2D
@export_group("Loadout text")
@export var equipped_heading := "Equipped Tricks"
@export var starting_heading := "Starting Tricks"
@export var no_swaps := "No swaps available"
@export var swap_text := "Swap slots %d & %d"
@export var equip_text := "Equip in slot %d"
@export var locked_caption := "Clear Ch. 1"
@export var locked_hint := "Complete Chapter 1 to equip Wild Chamber."

var run: RunData
var collection: Collection
var selected := 0
var choices: Dictionary[StringName, Button] = {}
var equipped: Array[TrickDefinition] = []
var candidate: TrickDefinition
var starting := false


func _ready() -> void:
	for slot: Button in %Slots.get_children():
		slot.pressed.connect(select_slot.bind(slot.get_index()))

	# The scene owns every row. Its node name matches the catalogue ID so
	# the demo can omit trick resources without loading them from the scene.
	for list: VBoxContainer in [%Available, %Locked]:
		for row: Button in list.get_children():
			choices[row.name] = row
	for trick in DuelCatalog.all_tricks():
		var row := choices[trick.get_id()]
		row.get_node("Line/Title").text = trick.title
		row.pressed.connect(choose.bind(trick))
		row.focus_entered.connect(preview.bind(trick))
		row.mouse_entered.connect(hover_choice.bind(trick))


func hover_choice(trick: TrickDefinition) -> void:
	if starting:
		preview(trick)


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
	for row in choices.values():
		row.hide()
	if not collection:
		refresh()
		return
	for trick in DuelCatalog.all_tricks():
		var id := trick.get_id()
		var row := choices[id]
		var list: VBoxContainer = %Available if can_equip(id) else %Locked
		if row.get_parent() != list:
			row.reparent(list, false)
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
	%Apply.text = swap_text % [selected + 1, other + 1] if other >= 0 else equip_text % (selected + 1)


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
	%Heading.text = "%s    %d / %d" % [starting_heading if starting else equipped_heading, equipped.size(), DuelCatalog.MAX_TRICKS]
	for slot: Button in %Slots.get_children():
		var i := slot.get_index()
		var fixed := i == DuelCatalog.RELOAD_SLOT
		var filled := i < equipped.size()
		slot.disabled = fixed or not filled
		slot.set_pressed_no_signal(i == selected and filled)
		var nameplate: Label = slot.get_node("Nameplate")
		var icon: TextureRect = slot.get_node("Header/Icon")
		if filled:
			var trick := equipped[i]
			icon.texture = trick.icon
			nameplate.text = trick.title
			slot.tooltip_text = "%s   %d TP%s\n%s" % [trick.title, trick.cost, " (fixed)" if fixed else "", trick.description]
		else:
			icon.texture = lock_icon
			nameplate.text = locked_caption
			slot.tooltip_text = locked_hint
	if selected < equipped.size():
		var current := equipped[selected]
		%Contents.text = "Slot %d  /  %s   %d TP" % [selected + 1, current.title, current.cost]
		%CurrentEffect.text = current.description
	candidate = null
	%Apply.disabled = true
	%Candidate.text = no_swaps
	%Effect.text = ""
	if not collection:
		return
	for trick in DuelCatalog.all_tricks():
		var id := trick.get_id()
		var row := choices[id]
		var index := equipped.find(trick)
		row.visible = index != selected and index != DuelCatalog.RELOAD_SLOT
		var locked := not can_equip(id)
		row.disabled = not row.visible or locked
		row.get_node("Line/Icon").texture = lock_icon if locked else trick.icon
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
		row.get_node("Line/Cost").text = cost
		row.tooltip_text = "%s   %d TP\n%s" % [trick.title, trick.cost, trick.description]
		if status:
			row.tooltip_text += "\n" + status
	%List.scroll_vertical = 0
	for row: Button in %Available.get_children():
		if row.visible:
			preview(Collection.find(Collection.Kind.TRICK, row.name))
			break
