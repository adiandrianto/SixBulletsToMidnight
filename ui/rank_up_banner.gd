class_name RankUpBanner
extends HBoxContainer

func display(gained: Array[HunterRankData]) -> void:
	visible = not gained.is_empty()
	if visible:
		var names := PackedStringArray()
		for rank in gained:
			names.append(rank.display_name)
		%Icon.texture = gained.back().icon
		%Promotion.text = "Promoted to " + " > ".join(names)
