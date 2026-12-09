extends HideoutModule

func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	var career := campaign.data
	%Contents.text = "Hunts started    %d\nVictories    %d\nChapters completed    %d" % [
		career.total_attempts, career.total_victories, career.completed_chapter_ids.size()]
