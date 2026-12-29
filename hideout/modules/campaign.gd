extends HideoutModule

## The hunts: one wanted poster per chapter, with notes on the chosen one.
const POSTER := preload("res://hideout/wanted_poster.tscn")

var manager: CampaignManager
var posters: Array[WantedPoster] = []
var chosen: ChapterData


func _ready() -> void:
	%LastStandStatus.visible = BuildConfig.allows_last_stand()


func display(campaign: CampaignManager, _loadout: StartingLoadout) -> void:
	manager = campaign
	# The panel is narrow: the town name is already in the notes.
	%CampaignStatus.text = "Campaign:  " + HuntersHideout.campaign_status(campaign).get_slice(",", 0)
	var stand := HuntersHideout.last_stand_status(campaign)
	%LastStandStatus.text = "Last Stand:  " + stand
	%LastStandStatus.tooltip_text = stand
	if posters.is_empty():
		hang_posters()
	var hunted := manager.unfinished_chapter()
	if not hunted:
		hunted = manager.preferred_chapter()
	if not chosen:
		chosen = hunted
	for i in posters.size():
		posters[i].show_chapter(manager.chapters[i], i + 1, state_of(manager.chapters[i]), manager.chapters[i] == hunted)
	show_notes()


func hang_posters() -> void:
	var count := manager.chapters.size()
	var slots: int = %Posters.get_child_count()
	for i in maxi(count, slots):
		var poster: WantedPoster
		if i < slots:
			poster = %Posters.get_child(i)
		else:
			poster = POSTER.instantiate()
			%Posters.add_child(poster)
		poster.visible = i < count
		if not poster.visible:
			continue
		# Center shorter campaigns while preserving each poster's height.
		if count != slots:
			var step := minf(78.0, (462.0 - poster.size.x) / maxf(1, count - 1))
			poster.position.x = floorf((462.0 - poster.size.x - (count - 1) * step) / 2 + i * step)
		poster.pressed.connect(choose.bind(manager.chapters[i]))
		posters.append(poster)


func state_of(chapter: ChapterData) -> WantedPoster.State:
	var profile := manager.data.profile
	if chapter.id not in profile.unlocked_chapter_ids or not chapter.roster_problem().is_empty():
		return WantedPoster.State.LOCKED
	return WantedPoster.State.PAID if chapter.id in profile.completed_chapter_ids else WantedPoster.State.OPEN


func choose(chapter: ChapterData) -> void:
	chosen = chapter
	# Selecting saves and refreshes this page. A locked chapter is only looked at.
	manager.select_chapter(chapter)
	show_notes()


func show_notes() -> void:
	for poster in posters:
		poster.chosen = poster.chapter == chosen
	if not chosen:
		return
	if state_of(chosen) == WantedPoster.State.LOCKED:
		%Heading.text = chosen.display_name
		%Focus.text = locked_text()
		return
	%Heading.text = "%s  -  %s" % [chosen.display_name, chosen.town_name]
	var leader := chosen.gang_leader.display_name if chosen.gang_leader else "Unknown"
	var prefix := "Paid: " if state_of(chosen) == WantedPoster.State.PAID else "Wanted: "
	%Focus.text = "%s%s. %s" % [prefix, leader, chosen.progression_focus]


func locked_text() -> String:
	var problem := chosen.roster_problem()
	if not problem.is_empty():
		return problem
	var before := manager.chapters.find(chosen) - 1
	if before >= 0 and state_of(manager.chapters[before]) != WantedPoster.State.LOCKED:
		return "Locked. Beat %s to find out who is next." % WantedPoster.leader_name(manager.chapters[before])
	return "Locked. Finish the earlier chapters first."
