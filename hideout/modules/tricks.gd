extends HideoutModule

var campaign: CampaignManager
var draft := PackedStringArray()
var selected := 0
var catalogue := DuelCatalog.all_tricks()
var choices: Array[Button] = []

func _ready() -> void:
	for i in DuelCatalog.MAX_TRICKS:
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(48, 22)
		slot.expand_icon = true
		slot.toggle_mode = true
		slot.disabled = i == DuelCatalog.RELOAD_SLOT
		slot.text = str(i + 1)
		slot.pressed.connect(select_slot.bind(i))
		%Slots.add_child(slot)
	for trick in catalogue:
		var choice := Button.new()
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.expand_icon = true
		choice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choice.add_theme_font_size_override("font_size", 14)
		choice.add_theme_constant_override("icon_max_width", 22)
		choice.icon = trick.icon if trick.icon else Trick.DEFAULT_ICON
		choice.pressed.connect(equip.bind(trick))
		%Choices.add_child(choice)
		choices.append(choice)
	%Save.pressed.connect(save)
	%Restore.pressed.connect(restore)

func display(manager: CampaignManager, loadout: StartingLoadout) -> void:
	campaign = manager
	if draft.is_empty():
		for trick in loadout.tricks:
			draft.append(trick.get_id())
	refresh()

func select_slot(index: int) -> void:
	if index != DuelCatalog.RELOAD_SLOT:
		selected = index
		refresh()

func equip(trick: TrickDefinition) -> void:
	var ids := draft.duplicate()
	var other := ids.find(trick.get_id())
	if other >= 0:
		ids[other] = ids[selected]
	ids[selected] = String(trick.get_id())
	if not StartingLoadout.resolve_tricks(ids, campaign.data.profile).is_empty():
		draft = ids
		refresh()

func restore() -> void:
	draft = default_ids()
	refresh()

func save() -> void:
	var error := campaign.save_tricks(draft)
	if not error.is_empty():
		%Contents.text = error

func default_ids() -> PackedStringArray:
	var ids := DuelCatalog.default_trick_ids()
	if "wild_card" in campaign.data.profile.unlocked_trick_ids:
		ids.append("wild_card")
	return ids

func refresh() -> void:
	%Slots.get_child(4).visible = draft.size() == 5
	for i in catalogue.size():
		var trick := catalogue[i]
		var id := trick.get_id()
		var slot_index := draft.find(id)
		var status := "Available" if id in campaign.data.profile.unlocked_trick_ids else "Locked"
		if slot_index >= 0:
			var slot: Button = %Slots.get_child(slot_index)
			slot.icon = choices[i].icon
			slot.tooltip_text = "%s (%d TP)\n%s" % [trick.title, trick.cost, trick.description]
			slot.set_pressed_no_signal(slot_index == selected)
			status = "Fixed" if slot.disabled else "Equipped"
			if slot_index == selected:
				%Contents.text = "Slot %d   /   %s" % [selected + 1, trick.title]
		var requirement := campaign.collection.requirement_text(Collection.Kind.TRICK, String(id))
		choices[i].text = "%s   /   %d TP\n%s\n%s" % [
			trick.title, trick.cost, trick.description, status if requirement == "Unlocked" else "%s   /   %s" % [status, requirement]]
		choices[i].disabled = slot_index == selected or slot_index == DuelCatalog.RELOAD_SLOT or id not in campaign.data.profile.unlocked_trick_ids
		choices[i].tooltip_text = choices[i].text
	%Save.disabled = draft == campaign.data.campaign.starting_loadout.get("tricks", default_ids())
	%Restore.disabled = draft == default_ids()
