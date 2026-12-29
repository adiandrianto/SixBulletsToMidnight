class_name RankProgressBar
extends HBoxContainer

## One line: Hunt Rank, progress and XP. The tooltip names the next rank.

func display(xp: int, current: HunterRankData, upcoming: HunterRankData) -> void:
	%Rank.text = current.display_name if current else "Unranked"
	tooltip_text = current.description if current else ""
	var bar: ProgressBar = %Progress
	if upcoming:
		var floor_xp := current.xp_threshold if current else 0
		bar.max_value = upcoming.xp_threshold - floor_xp
		bar.value = clampi(xp - floor_xp, 0, int(bar.max_value))
		%ProgressText.text = "%d / %d XP" % [xp, upcoming.xp_threshold]
		tooltip_text = "%s\nNext rank: %s" % [tooltip_text, upcoming.display_name]
	else:
		bar.max_value = 1
		bar.value = 1
		%ProgressText.text = "%d XP  -  Max rank" % xp
