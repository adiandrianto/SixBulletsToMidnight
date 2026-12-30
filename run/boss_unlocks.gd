extends RefCounted

## Capture the start of this showdown's grants before encounter XP is paid.
## Run totals also contain earlier encounters and can include replayed Tricks.
const K := Collection.Kind
const LISTS := {
	K.TRICK: &"new_trick_ids", K.REVOLVER: &"new_revolver_ids",
	K.AMMUNITION: &"new_ammunition_ids", K.TRINKET: &"new_trinket_ids",
}
var offsets := {}
var owned_tricks: PackedStringArray
var rank_count: int
var had_stand: bool
var next_locked: bool

func _init(run: RunData, profile: HunterProfile) -> void:
	for kind in LISTS:
		offsets[kind] = run.get(LISTS[kind]).size()
	owned_tricks = profile.unlocked_trick_ids.duplicate()
	rank_count = run.ranks_gained.size()
	had_stand = "last_stand" in profile.unlock_flags
	next_locked = run.chapter.next_chapter_id not in profile.unlocked_chapter_ids

## Store identifiers only. The same payload can be presented after Continue
## without awarding XP, running the unlock rules or rolling options again.
func collect(run: RunData, manager: CampaignManager, beaten: ChapterData) -> Dictionary:
	var entries: Array[String] = []
	for kind in LISTS:
		var ids: PackedStringArray = run.get(LISTS[kind])
		for id in ids.slice(offsets[kind]):
			var group: String = Collection.Kind.keys()[kind]
			if kind == K.TRICK and id in owned_tricks:
				group = "REPEAT"
			var key := "%s:%s" % [group, id]
			if key not in entries:
				entries.append(key)
	for rank in run.ranks_gained.slice(rank_count):
		entries.append("RANK:" + String(rank.id))
	if not had_stand and BuildConfig.allows_last_stand() and "last_stand" in manager.data.profile.unlock_flags:
		entries.append("MODE:last_stand")
	var next := manager.find_chapter(beaten.next_chapter_id)
	var opened := next_locked and next != null and next.id in manager.data.profile.unlocked_chapter_ids
	if entries.is_empty() and not opened:
		return {}
	return {"entries": entries, "next": String(next.id) if opened else ""}
