extends VBoxContainer

signal changed

@export var row_scene: PackedScene
var run: RunData
var collection: Collection
var selected := 0
var choices: Dictionary[StringName, Button] = {}

func _ready() -> void:
	for slot: Button in %Slots.get_children():
		slot.pressed.connect(select_slot.bind(slot.get_index()))

func display(data: RunData, query: Collection) -> void:
	run = data
	collection = query
	selected = 0
	for row in choices.values():
		row.get_parent().remove_child(row)
		row.queue_free()
	choices.clear()
	if collection:
		for trick in DuelCatalog.all_tricks():
			var id := trick.get_id()
			var row := row_scene.instantiate() as Button
			var unlocked := can_equip(id)
			var list: VBoxContainer = %Available if unlocked else %Locked
			list.add_child(row)
			row.icon = trick.icon
			row.disabled = not unlocked
			row.pressed.connect(equip.bind(trick))
			choices[id] = row
	refresh()

func can_equip(id: StringName) -> bool:
	if not collection.is_unlocked(Collection.Kind.TRICK, id):
		return false
	if not run.campaign_trick_progression:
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
	if index == DuelCatalog.RELOAD_SLOT or index >= run.starting_tricks.size():
		return
	selected = index
	refresh()

func equip(trick: TrickDefinition) -> void:
	if not collection or selected >= run.starting_tricks.size() or selected == DuelCatalog.RELOAD_SLOT:
		return
	if not can_equip(trick.get_id()):
		return
	var next := run.starting_tricks.duplicate()
	var other := next.find(trick)
	if other == selected or other == DuelCatalog.RELOAD_SLOT:
		return
	if other >= 0:
		next[other] = next[selected]
	next[selected] = trick
	var ids := PackedStringArray(next.map(func(t: TrickDefinition): return t.get_id()))
	if StartingLoadout.resolve_tricks(ids, collection.profile).is_empty():
		return
	run.starting_tricks = next
	refresh()
	%Slots.get_child(selected).grab_focus()
	changed.emit()

func refresh() -> void:
	for slot: Button in %Slots.get_children():
		var i := slot.get_index()
		var fixed := i == DuelCatalog.RELOAD_SLOT
		var filled := i < run.starting_tricks.size()
		slot.disabled = fixed or not filled
		slot.set_pressed_no_signal(i == selected and filled)
		slot.icon = run.starting_tricks[i].icon if filled else null
		slot.tooltip_text = "Complete Chapter 1 to equip Wild Chamber."
		if filled:
			var trick := run.starting_tricks[i]
			slot.tooltip_text = "%s   %d TP%s\n%s" % [trick.title, trick.cost, " (fixed)" if fixed else "", trick.description]
	%Heading.text = "EQUIPPED TRICKS   %d / 5" % run.starting_tricks.size()
	if selected < run.starting_tricks.size():
		%Heading.text += "     Swap %s" % run.starting_tricks[selected].title
	for trick in DuelCatalog.all_tricks():
		var id := trick.get_id()
		if not choices.has(id):
			continue
		var row := choices[id]
		var index := run.starting_tricks.find(trick)
		var status := ""
		if index < 0 and row.get_parent() == %Available:
			%Available.move_child(row, 0)
		if not can_equip(id):
			var ways := PackedStringArray()
			for requirement in collection.requirements(Collection.Kind.TRICK, id):
				ways.append(requirement.text)
			status = "    " + " or ".join(ways)
		elif index >= 0:
			status = "    Fixed" if index == DuelCatalog.RELOAD_SLOT else "    Slot %d" % (index + 1)
		row.disabled = index == selected or index == DuelCatalog.RELOAD_SLOT or not can_equip(id)
		row.text = "%s    %d TP%s\n%s" % [trick.title, trick.cost, status, trick.description]
		row.tooltip_text = row.text
	%LockedTitle.visible = %Locked.get_child_count() > 0
