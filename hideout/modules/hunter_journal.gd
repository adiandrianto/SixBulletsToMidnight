extends HideoutModule

func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	var career := campaign.data
	%Contents.text = "Hunts started    %d\nVictories    %d\nChapters completed    %d" % [
		career.profile.total_attempts, career.profile.total_victories, career.profile.completed_chapter_ids.size()]
