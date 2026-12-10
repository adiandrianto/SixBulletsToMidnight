class_name RankProgressBar
extends VBoxContainer

func display(xp: int, current: HunterRankData, upcoming: HunterRankData) -> void:
	%Rank.text = current.display_name if current else "Unranked"
	%Icon.texture = current.icon if current else null
	tooltip_text = current.description if current else ""
	var bar: ProgressBar = %Progress
	if upcoming:
		var floor_xp := current.xp_threshold if current else 0
		bar.max_value = upcoming.xp_threshold - floor_xp
		bar.value = clampi(xp - floor_xp, 0, int(bar.max_value))
		%ProgressText.text = "%d / %d XP   >   %s" % [xp, upcoming.xp_threshold, upcoming.display_name]
	else:
		bar.max_value = 1
		bar.value = 1
		%ProgressText.text = "%d XP   |   Max rank" % xp
