extends HideoutModule

const Style := preload("res://ui/loadout_style.gd")
var campaign: CampaignManager
var draft := PackedStringArray()


func _ready() -> void:
	Style.action(%Save)
	Style.row(%Restore)
	%Restore.toggle_mode = false
	%Restore.alignment = HORIZONTAL_ALIGNMENT_CENTER
	%Picker.draft_changed.connect(update_draft)
	%Save.pressed.connect(save)
	%Restore.pressed.connect(restore)


func display(manager: CampaignManager, loadout: StartingLoadout) -> void:
	campaign = manager
	if draft.is_empty():
		%Picker.display_starting(campaign.collection, loadout.tricks)
		update_draft(PackedStringArray(loadout.tricks.map(func(t: TrickDefinition): return t.get_id())))
	else:
		update_draft(draft)


func update_draft(ids: PackedStringArray) -> void:
	draft = ids
	%Save.disabled = draft == campaign.data.campaign.starting_loadout.get("tricks", default_ids())
	%Restore.disabled = draft == default_ids()


func restore() -> void:
	update_draft(default_ids())
	%Picker.display_starting(campaign.collection, StartingLoadout.resolve_tricks(draft, campaign.data.profile))


func save() -> void:
	var error := campaign.save_tricks(draft)
	if not error.is_empty():
		%Picker.get_node("%Heading").text = error
	else:
		update_draft(draft)


func default_ids() -> PackedStringArray:
	var ids := DuelCatalog.default_trick_ids()
	if "wild_card" in campaign.data.profile.unlocked_trick_ids:
		ids.append("wild_card")
	return ids
