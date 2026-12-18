extends HideoutModule

@onready var list: ItemList = %Chapters
var manager: CampaignManager
## Mode status rows above the chapter list.
var campaign_line: Label
var last_stand_line: Label

func _ready() -> void:
	list.item_selected.connect(select_chapter)
	campaign_line = status_row("CampaignStatus")
	last_stand_line = status_row("LastStandStatus")
	last_stand_line.visible = BuildConfig.allows_last_stand()

func status_row(row_name: String) -> Label:
	var label := Label.new()
	label.name = row_name
	label.unique_name_in_owner = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	add_child(label)
	move_child(label, list.get_index())
	label.owner = self
	return label

func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	manager = campaign
	campaign_line.text = "Campaign  /  %s" % HuntersHideout.campaign_status(campaign)
	var stand := HuntersHideout.last_stand_status(campaign)
	last_stand_line.text = "Last Stand  /  %s" % stand
	last_stand_line.theme_type_variation = &"" if HuntersHideout.last_stand_unlocked(campaign) else &"MutedLabel"
	last_stand_line.tooltip_text = stand
	var selected := manager.preferred_chapter()
	list.clear()
	for chapter in manager.chapters:
		var unlocked := chapter.id in manager.data.profile.unlocked_chapter_ids
		var status := "Available" if unlocked else "Locked"
		if chapter.id in manager.data.profile.completed_chapter_ids:
			status = "Completed"
		var index := list.add_item("%s   /   %s" % [chapter.display_name, status])
		list.set_item_metadata(index, chapter)
		list.set_item_disabled(index, not unlocked or not chapter.roster_problem().is_empty())
		var focus := "" if chapter.progression_focus.is_empty() else "\n" + chapter.progression_focus
		list.set_item_tooltip(index, chapter.roster_problem() if not chapter.roster_problem().is_empty() else chapter.description + focus)
		var leader := list.add_item("    Gang leader   %s" % (chapter.gang_leader.display_name if chapter.gang_leader else "Unassigned"))
		list.set_item_selectable(leader, false)
		if chapter == selected:
			list.select(index)

func select_chapter(index: int) -> void:
	manager.select_chapter(list.get_item_metadata(index) as ChapterData)
