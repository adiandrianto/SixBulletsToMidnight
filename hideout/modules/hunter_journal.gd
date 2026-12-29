extends HideoutModule

## Career totals, and every Hunt Rank with what it allows in the starting pouch.
const ROW := preload("res://hideout/rank_row.tscn")
const DIM := Color("8d7d66")
const BRIGHT := Color("f2c26e")


func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	var profile := campaign.data.profile
	%Started.text = str(profile.total_attempts)
	%Victories.text = str(profile.total_victories)
	%Chapters.text = "%d / %d" % [profile.completed_chapter_ids.size(), campaign.chapters.size()]
	for child in %Ranks.get_children():
		%Ranks.remove_child(child)
		child.queue_free()
	var current := campaign.current_rank()
	var reached := campaign.ranks.find(current)
	for i in campaign.ranks.size():
		%Ranks.add_child(rank_row(campaign.ranks[i], i <= reached, i == reached))


static func perk_text(rank: HunterRankData) -> String:
	if rank.pouch_replacements == 0:
		return "No ammo swaps"
	return "%d ammo swap%s, budget %d" % [rank.pouch_replacements, "" if rank.pouch_replacements == 1 else "s", rank.pouch_budget]


func rank_row(rank: HunterRankData, reached: bool, current: bool) -> PanelContainer:
	var row := ROW.instantiate() as PanelContainer
	row.tooltip_text = rank.description
	row.get_node("%Highlight").visible = current
	var title: Label = row.get_node("%Title")
	var perk: Label = row.get_node("%Perk")
	var xp: Label = row.get_node("%XP")
	title.text = rank.display_name
	perk.text = perk_text(rank)
	xp.text = "%d XP" % rank.xp_threshold
	if current:
		title.add_theme_color_override("font_color", BRIGHT)
	if not reached:
		for label: Label in [title, perk, xp]:
			label.add_theme_color_override("font_color", DIM)
	return row
