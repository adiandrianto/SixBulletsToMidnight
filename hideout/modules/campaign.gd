extends HideoutModule

@onready var list: ItemList = %Chapters
var manager: CampaignManager

func _ready() -> void:
	list.item_selected.connect(select_chapter)

func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	manager = campaign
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
		list.set_item_tooltip(index, chapter.roster_problem() if not chapter.roster_problem().is_empty() else chapter.description)
		var leader := list.add_item("    Gang leader   %s" % (chapter.gang_leader.display_name if chapter.gang_leader else "Unassigned"))
		list.set_item_selectable(leader, false)
		if chapter == selected:
			list.select(index)

func select_chapter(index: int) -> void:
	manager.select_chapter(list.get_item_metadata(index) as ChapterData)
