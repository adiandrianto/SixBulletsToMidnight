class_name CampaignManager
extends Node

signal campaign_changed(data: CampaignData)
## The last chapter was completed. Emitted once per Campaign victory.
signal campaign_completed(run: RunData)

## Permanent collectible unlocks recorded on the profile, one signal per kind.
## kind is a Collection.Kind; ids are stable item IDs. Never adds to a run's inventory.
signal collectibles_unlocked(kind: int, ids: PackedStringArray)
## Kind-specific forms of collectibles_unlocked, kept for existing listeners.
signal ammunition_unlocked(ids: PackedStringArray)
signal tricks_unlocked(ids: PackedStringArray)
## Hunt XP changed: total after the change, the amount added and what paid it.
signal hunt_xp_changed(total: int, gained: int, source: String)
## Emitted once per rank reached, in order, after the XP that reached it is applied.
## previous is null only below the first rank.
signal hunt_rank_increased(previous: HunterRankData, current: HunterRankData)

## Hunt XP rewards and Hunt Rank thresholds shared by Campaign and Last Stand.
@export var progression: HuntProgressionData = preload("uid://6ims2vr4ohwg")  # res://campaign/hunt_progression.tres
## Ranks in threshold order, read from progression.
var ranks: Array[HunterRankData]:
	get: return progression.sorted_ranks() if progression else ([] as Array[HunterRankData])
@export var chapters: Array[ChapterData] = BuildConfig.load_chapters()
var save_path := SaveManager.DEFAULT_PATH
var data: CampaignData
var resolving_encounter := false
var last_save_error := OK
var storage: SaveManager
var in_hideout := false
var active_attempt: RunData
var current_spin_count := 1
## Shown once in the Hideout when a saved loadout had to be repaired at load.
var loadout_notice := ""
func _ready() -> void:
	storage = SaveManager.new(save_path)
	data = storage.load_campaign()
	var renamed := migrate_trick_ids()
	data.changed.connect(persist)
	if not progression.problem().is_empty():
		push_error("Hunt progression: %s" % progression.problem())
	var settled_rank := settled_rank_number(data.profile)
	var needs_save := data.profile.hunter_rank != settled_rank or renamed or storage.migrated
	data.profile.hunter_rank = settled_rank
	if not chapters.is_empty() and chapters[0].id not in data.profile.unlocked_chapter_ids:
		data.profile.unlocked_chapter_ids.append(chapters[0].id)
		needs_save = true
	for chapter in chapters:
		if chapter.id in data.profile.completed_chapter_ids and find_chapter(chapter.next_chapter_id) and chapter.next_chapter_id not in data.profile.unlocked_chapter_ids:
			data.profile.unlocked_chapter_ids.append(chapter.next_chapter_id)
			needs_save = true
	if sync_chapter_milestones():
		needs_save = true
	# Load-time catch-up is silent: no unlock notices for an old save.
	if not sync_unlocks().is_empty():
		needs_save = true
	for problem in collection.problems():
		push_warning("Collection: %s" % problem)
	var selected := StartingLoadout.new(data.profile, current_rank(), data.campaign.starting_loadout).revolver
	var slot := PackedStringArray([selected.id])
	if not data.campaign.starting_loadout.has("revolver") or data.campaign.starting_loadout["revolver"] != slot:
		data.campaign.starting_loadout["revolver"] = slot
		needs_save = true
	if data.campaign.starting_loadout.has("pouch"):
		# Preserve custom slots from the old 12-round starter.
		var saved_ids := PackedStringArray(data.campaign.starting_loadout["pouch"])
		if saved_ids.size() == 12 and saved_ids.size() < BountyRun.MIN_POUCH:
			saved_ids.append_array(StartingPouch.default_ids().slice(saved_ids.size()))
			data.campaign.starting_loadout["pouch"] = saved_ids
			needs_save = true
		var saved_problem := validate_pouch(data.campaign.starting_loadout["pouch"]).problem
		if not saved_problem.is_empty():
			data.campaign.starting_loadout.erase("pouch")
			loadout_notice = "Saved starting pouch was invalid (%s) and has been reset to the default." % saved_problem.trim_suffix(".")
			push_warning(loadout_notice)
			needs_save = true
	if data.campaign.starting_loadout.has("tricks"):
		var old_ids := PackedStringArray(data.campaign.starting_loadout["tricks"])
		var restored := StartingLoadout.restore_tricks(old_ids, data.profile)
		var updated := PackedStringArray(restored.map(func(t: TrickDefinition): return t.get_id()))
		if updated.is_empty():
			data.campaign.starting_loadout.erase("tricks")
			needs_save = true
		elif updated != old_ids:
			data.campaign.starting_loadout["tricks"] = updated
			needs_save = true
	if needs_save:
		data.emit_changed()

func validate_pouch(ids: PackedStringArray) -> StartingPouch:
	return StartingPouch.new(ids, data.profile, current_rank())

func save_pouch(ids: PackedStringArray) -> String:
	var selection := validate_pouch(ids)
	if not selection.problem.is_empty():
		return selection.problem
	var error := _save_loadout_slot("pouch", ids)
	if error.is_empty():
		loadout_notice = ""
	return error

func save_tricks(ids: PackedStringArray) -> String:
	if not in_hideout or active_attempt:
		return "Return to the Hideout to equip Tricks."
	if StartingLoadout.resolve_tricks(ids, data.profile).is_empty():
		return "Equip four or five distinct unlocked Tricks with Quick Load in its fixed slot."
	return _save_loadout_slot("tricks", ids)

func _save_loadout_slot(slot: String, ids: PackedStringArray) -> String:
	# Commit to disk before publishing the new permanent loadout.
	var snapshot := data.duplicate(true) as CampaignData
	snapshot.campaign.starting_loadout[slot] = ids.duplicate()
	var error := storage.save_campaign(snapshot)
	if error != OK:
		return "Could not save loadout: %s" % error_string(error)
	data.campaign.starting_loadout[slot] = ids.duplicate()
	campaign_changed.emit(data)
	return ""

func equip_revolver(id: StringName) -> String:
	if not in_hideout or active_attempt:
		return "Return to the Hideout to equip a revolver."
	if id not in data.profile.unlocked_revolver_ids or not DuelCatalog.revolver_for_id(id):
		return "This revolver is locked."
	return _save_loadout_slot("revolver", PackedStringArray([id]))

## Saves from before Speed Loader replaced Mulligan keep their unlock and loadout.
func migrate_trick_ids() -> bool:
	const RENAMED := {"mulligan": "speed_loader"}
	var changed := false
	for old: String in RENAMED:
		var index := data.profile.unlocked_trick_ids.find(old)
		if index >= 0:
			data.profile.unlocked_trick_ids[index] = RENAMED[old]
			changed = true
		if data.campaign.starting_loadout.has("tricks"):
			var ids := PackedStringArray(data.campaign.starting_loadout["tricks"])
			var slot := ids.find(old)
			if slot >= 0:
				ids[slot] = RENAMED[old]
				data.campaign.starting_loadout["tricks"] = ids
				changed = true
	return changed

# --- Collectible unlocks ----------------------------------------------------------------

## Queries over unlock status, requirements and reward eligibility for this profile.
var collection: Collection:
	get: return Collection.new(data.profile, chapters, ranks)

## Records permanent unlocks. Idempotent: IDs already unlocked, unknown or
## retired are ignored. Returns only the IDs newly unlocked. Caller persists.
func unlock(kind: Collection.Kind, ids: PackedStringArray) -> PackedStringArray:
	var list_name: StringName = Collection.PROFILE_LISTS[kind]
	var owned: PackedStringArray = data.profile.get(list_name)
	var added := PackedStringArray()
	for id in ids:
		if id in owned or id in added or Collection.retired(Collection.find(kind, id)):
			continue
		added.append(id)
	if not added.is_empty():
		owned.append_array(added)
		data.profile.set(list_name, owned)
	return added

## Applies every automatic unlock that is now due (default, milestone and Hunt
## Rank within its chapter gate). Several can unlock at once. Returns
## {Collection.Kind: new IDs} and lists them on the run's summary when given.
func sync_unlocks(run: RunData = null) -> Dictionary:
	var unlocked := {}
	var query := collection
	for kind in Collection.KINDS:
		var added := unlock(kind, query.pending_unlocks(kind))
		if not added.is_empty():
			unlocked[kind] = added
			_note_run_unlocks(run, kind, added)
	return unlocked

func _note_run_unlocks(run: RunData, kind: Collection.Kind, ids: PackedStringArray) -> void:
	if not run:
		return
	match kind:
		Collection.Kind.AMMUNITION: run.new_ammunition_ids.append_array(ids)
		Collection.Kind.TRICK:
			run.new_trick_ids.append_array(ids)
			if "wild_card" in ids and run.starting_tricks.size() == 4 and DuelCatalog.WILD_CARD not in run.starting_tricks:
				run.starting_tricks.append(DuelCatalog.WILD_CARD)
		Collection.Kind.TRINKET: run.new_trinket_ids.append_array(ids)
		Collection.Kind.REVOLVER: run.new_revolver_ids.append_array(ids)

## First-time Campaign reward acquisition. Unlocks the item permanently when it
## was offered through Discovery; acquiring an already unlocked item changes
## nothing. The acquired copy stays in the run. Returns true when newly unlocked.
func acquire_campaign_reward(kind: Collection.Kind, id: String, run: RunData = null) -> bool:
	var item := Collection.find(kind, id)
	if not item or not Collection.rule_for(item).is_discoverable():
		return false
	var added := unlock(kind, PackedStringArray([id]))
	if added.is_empty():
		return false
	_note_run_unlocks(run, kind, added)
	data.emit_changed()
	announce_unlocks({kind: added})
	return true

## First activation reveals a combo immediately, even if the encounter is lost.
func record_combo(combo: ComboDefinition) -> void:
	if combo == null or data == null or combo.id in data.profile.discovered_combo_ids:
		return
	for active: ComboDefinition in ComboResolver.ACTIVE_COMBOS.combos:
		if active.id == combo.id:
			data.profile.discovered_combo_ids.append(String(combo.id))
			data.emit_changed()
			return

func rank_number(xp: int) -> int:
	return progression.rank_number(xp)

## Rank from total XP, never below a rank already reached. A rebalance that
## raises thresholds therefore keeps every hunter at their attained rank.
func settled_rank_number(profile: HunterProfile) -> int:
	var derived := rank_number(profile.hunter_xp)
	return clampi(maxi(derived, profile.hunter_rank), mini(1, derived), ranks.size())

func current_rank() -> HunterRankData:
	var ordered := ranks
	var number := mini(data.profile.hunter_rank, ordered.size())
	return ordered[number - 1] if number > 0 else null

func next_rank() -> HunterRankData:
	var ordered := ranks
	return ordered[data.profile.hunter_rank] if data.profile.hunter_rank < ordered.size() else null

func find_rank(id: StringName) -> HunterRankData:
	for rank in ranks:
		if rank.matches_id(id):
			return rank
	return null

## Adds Hunt XP to the profile and returns every rank reached by it, in order.
## The caller marks the data changed, then calls announce_hunt_xp() so listeners
## read the updated profile.
## Amounts never go negative and the total saturates at GameLimits.MAX_SAFE_INT.
func apply_hunt_xp(amount: int) -> Array[HunterRankData]:
	var reached: Array[HunterRankData] = []
	if amount <= 0:
		return reached
	var profile := data.profile
	var previous := profile.hunter_rank
	profile.hunter_xp = mini(GameLimits.MAX_SAFE_INT, profile.hunter_xp + mini(amount, GameLimits.MAX_SAFE_INT))
	profile.hunter_rank = settled_rank_number(profile)
	var ordered := ranks
	for number in range(previous + 1, profile.hunter_rank + 1):
		reached.append(ordered[number - 1])
	return reached

func announce_hunt_xp(gained: int, source: String, reached: Array[HunterRankData]) -> void:
	if gained <= 0:
		return
	hunt_xp_changed.emit(data.profile.hunter_xp, gained, source)
	var ordered := ranks
	for rank in reached:
		var index := ordered.find(rank)
		hunt_rank_increased.emit(ordered[index - 1] if index > 0 else null, rank)

func announce_unlocks(unlocks: Dictionary) -> void:
	for kind: int in unlocks:
		var ids: PackedStringArray = unlocks[kind]
		if ids.is_empty():
			continue
		collectibles_unlocked.emit(kind, ids)
		if kind == Collection.Kind.TRICK:
			tricks_unlocked.emit(ids)
		elif kind == Collection.Kind.AMMUNITION:
			ammunition_unlocked.emit(ids)

## Records XP from one source in a run's itemized summary.
func _itemize(run: RunData, source: String, amount: int) -> void:
	if run and amount > 0:
		run.xp_breakdown[source] = mini(GameLimits.MAX_SAFE_INT, run.xp_breakdown.get(source, 0) + amount)

static func victory_source(tier: EnemyDefinition.Tier) -> String:
	match tier:
		EnemyDefinition.Tier.ELITE: return "Elite victory"
		EnemyDefinition.Tier.BOSS: return "Boss victory"
		_: return "Regular victory"

## XP tier of a Campaign encounter. The Gang Leader showdown always pays as a boss.
func encounter_tier(run: RunData, contract: BountyData) -> EnemyDefinition.Tier:
	if contract == run.chapter.gang_leader or contract.contract_type == BountyData.ContractType.BOSS:
		return EnemyDefinition.Tier.BOSS
	if run.is_veteran(contract) or contract in run.chapter.lieutenant_pool or contract.contract_type == BountyData.ContractType.LIEUTENANT:
		return EnemyDefinition.Tier.ELITE
	return EnemyDefinition.Tier.NORMAL

## Pays Hunt XP for one resolved Campaign victory, exactly once.
## The caller appends contract.id to run.completed_ids first; that completion
## ordinal is claimed here, and both are checkpointed together, so replaying a
## reward screen or reloading a save can never pay the same victory twice.
## Replaying a completed chapter still pays encounter XP.
func reward_encounter(run: RunData, contract: BountyData, objective_complete: bool, _showdown := false) -> void:
	if run != active_attempt or not run or run.status != RunData.Status.ACTIVE:
		return
	# Contract IDs can repeat on later stages. Claim the completion ordinal before emitting signals.
	if run.contracts_completed != run.xp_encounters + 1 or run.completed_ids.back() != contract.id:
		return
	run.xp_encounters += 1
	# Retrying a chapter from its checkpoint replays the same encounter slots.
	var key := encounter_key(run)
	if key in data.campaign.xp_claimed_encounters:
		return
	data.campaign.xp_claimed_encounters.append(key)
	var tier := encounter_tier(run, contract)
	var source := victory_source(tier)
	var amount := progression.victory_xp(tier)
	_itemize(run, source, amount)
	if objective_complete:
		_itemize(run, "Optional objectives", progression.objective_bonus_xp)
		amount += progression.objective_bonus_xp
	var reached := apply_hunt_xp(amount)
	run.ranks_gained.append_array(reached)
	var unlocks := sync_unlocks(run)
	data.emit_changed()
	announce_unlocks(unlocks)
	announce_hunt_xp(amount, source, reached)

## Identifies a Campaign encounter slot: chapter and Campaign-wide victory ordinal.
static func encounter_key(run: RunData) -> String:
	return "%s:%d" % [run.chapter.id, run.contracts_completed]

## A fresh Campaign: no checkpoints, and every encounter can pay XP again.
## Profile unlocks, Hunt XP and Hunt Rank are untouched.
func begin_new_campaign() -> void:
	data.campaign.checkpoint.clear()
	data.campaign.chapter_checkpoint.clear()
	data.campaign.xp_claimed_encounters.clear()

## The chapter of the unfinished Campaign (live or chapter checkpoint), or null.
func unfinished_chapter() -> ChapterData:
	for state: Dictionary in [data.campaign.checkpoint, data.campaign.chapter_checkpoint]:
		if not state.is_empty():
			var chapter := find_chapter(state.get("chapter", ""))
			if chapter:
				return chapter
	return null

func is_final_chapter(chapter: ChapterData) -> bool:
	return chapter != null and find_chapter(chapter.next_chapter_id) == null

## Counts a defeat against the chapter checkpoint, so it survives closing the
## game. Returns true when the next retry brings the Doctor's help.
func record_chapter_defeat(economy: EconomyData) -> bool:
	var entry := data.campaign.chapter_checkpoint
	if entry.is_empty():
		return false
	entry["deaths"] = int(entry.get("deaths", 0)) + 1
	return help_due(entry, economy)

func help_due(entry: Dictionary, economy: EconomyData) -> bool:
	if economy.retry_help_deaths <= 0 or economy.retry_help_max_hp <= 0:
		return false
	var given := int(entry.get("help", 0)) / economy.retry_help_max_hp
	return given < economy.retry_help_times and int(entry.get("deaths", 0)) >= economy.retry_help_deaths * (given + 1)

## Counts a retry from the chapter checkpoint as a new attempt.
func count_attempt() -> void:
	data.profile.total_attempts = mini(GameLimits.MAX_SAFE_INT, data.profile.total_attempts + 1)

## Pays the first-clear bonus for this chapter once per profile. Returns the XP paid.
## Called from complete_chapter, which commits with the run's checkpoint.
func reward_first_clear(chapter: ChapterData, run: RunData = null) -> int:
	if chapter.id in data.profile.first_clear_bonus_chapter_ids:
		return 0
	data.profile.first_clear_bonus_chapter_ids.append(chapter.id)
	var amount := progression.chapter_first_clear_xp
	var source := "First clear: %s" % chapter.display_name
	_itemize(run, source, amount)
	var reached := apply_hunt_xp(amount)
	if run:
		run.ranks_gained.append_array(reached)
	var unlocks := sync_unlocks(run)
	data.emit_changed()
	announce_unlocks(unlocks)
	announce_hunt_xp(amount, source, reached)
	return amount

## Pays one Last Stand victory, scaled by the run's difficulty, exactly once.
## Record the win first (state.encounters_completed += 1); that ordinal is
## claimed against state.xp_encounters, and the state and profile are written
## in one save. Returns the XP paid, or -1 when the victory was already paid
## or was never recorded.
func reward_last_stand_encounter(state: LastStandState, tier: EnemyDefinition.Tier) -> int:
	return pay_last_stand_xp(state, tier, true)

## As reward_last_stand_encounter; with save false the caller writes the state
## and profile together (the Last Stand run saves at its next checkpoint).
## The multiplier comes from state.difficulty, which is the Last Stand cycle.
func pay_last_stand_xp(state: LastStandState, tier: EnemyDefinition.Tier, save := true, run: RunData = null) -> int:
	if not state or state.encounters_completed != state.xp_encounters + 1:
		return -1
	state.xp_encounters += 1
	var amount := progression.last_stand_victory_xp(tier, state.difficulty)
	state.hunt_xp_earned = mini(GameLimits.MAX_SAFE_INT, state.hunt_xp_earned + amount)
	var reached := apply_hunt_xp(amount)
	if run:
		run.ranks_gained.append_array(reached)
	var unlocks := sync_unlocks(run)
	if save:
		var error := store_last_stand(state)
		if error != OK:
			push_warning("Last Stand XP save failed: %s" % error_string(error))
	announce_unlocks(unlocks)
	announce_hunt_xp(amount, "Last Stand " + victory_source(tier).to_lower(), reached)
	return amount

func persist() -> void:
	if not resolving_encounter:
		last_save_error = storage.save_campaign(data)
		if last_save_error != OK and storage.writable:
			push_warning("Campaign save failed: %s" % error_string(last_save_error))
	campaign_changed.emit(data)

## Commit the run and personal best in one atomic write.
func store_last_stand(state: LastStandState, previous_best := 0) -> Error:
	if not storage.valid_count(previous_best):
		return ERR_INVALID_DATA
	var snapshot := data.duplicate(true) as CampaignData
	snapshot.last_stand = state.duplicate(true)
	snapshot.profile.last_stand_personal_best = maxi(data.profile.last_stand_personal_best, maxi(previous_best, state.encounters_completed))
	var error := storage.save_campaign(snapshot)
	if error == OK:
		data.last_stand = snapshot.last_stand
		data.profile.last_stand_personal_best = snapshot.profile.last_stand_personal_best
		campaign_changed.emit(data)
	return error

## Ends a Last Stand for good: records its statistics and personal bests, and
## empties the slot, discarding the run's Money and inventory. Hunt XP and
## unlocks were already applied as they were earned.
func finish_last_stand(state: LastStandState, summary: Dictionary) -> Error:
	var snapshot := data.duplicate(true) as CampaignData
	snapshot.last_stand = null
	var profile := snapshot.profile
	profile.last_stand_runs = mini(GameLimits.MAX_SAFE_INT, profile.last_stand_runs + 1)
	profile.last_stand_personal_best = maxi(profile.last_stand_personal_best, state.encounters_completed)
	profile.last_stand_best_cycle = maxi(profile.last_stand_best_cycle, int(summary.get("cycle", 0)))
	profile.last_stand_last_run = summary.duplicate(true)
	var error := storage.save_campaign(snapshot)
	if error == OK or not storage.writable:
		data.last_stand = null
		data.profile.last_stand_runs = profile.last_stand_runs
		data.profile.last_stand_personal_best = profile.last_stand_personal_best
		data.profile.last_stand_best_cycle = profile.last_stand_best_cycle
		data.profile.last_stand_last_run = profile.last_stand_last_run
		campaign_changed.emit(data)
	return error

func find_chapter(id: StringName) -> ChapterData:
	for chapter in chapters:
		if chapter.id == id:
			return chapter
	return null

func select_chapter(chapter: ChapterData) -> bool:
	if not chapter or chapter not in chapters or chapter.id not in data.profile.unlocked_chapter_ids:
		return false
	if data.campaign.selected_chapter_id != chapter.id:
		data.campaign.selected_chapter_id = chapter.id
		data.emit_changed()
	return true

func preferred_chapter() -> ChapterData:
	var selected := find_chapter(data.campaign.selected_chapter_id)
	if selected and selected.id in data.profile.unlocked_chapter_ids:
		return selected
	for chapter in chapters:
		if chapter.id in data.profile.unlocked_chapter_ids and chapter.id not in data.profile.completed_chapter_ids:
			return chapter
	return chapters[0] if not chapters.is_empty() else null

## Adds or removes full rotations before the selected chamber lines up.
func adjust_cylinder_spin_count(count: int) -> void:
	current_spin_count = maxi(0, current_spin_count + count)


func setup_chapter_spin_count(chapter: ChapterData) -> void:
	current_spin_count = 1
	if chapter.id == &"chapter_01":
		adjust_cylinder_spin_count(2 if chapter.id in data.profile.completed_chapter_ids else 1)


func begin_attempt(run: RunData) -> void:
	if run == active_attempt or run.status != RunData.Status.ACTIVE:
		return
	active_attempt = run
	setup_chapter_spin_count(run.chapter)
	data.campaign.selected_chapter_id = run.chapter.id
	data.profile.total_attempts += 1
	data.emit_changed()

func finish_attempt(run: RunData) -> void:
	if not run or run != active_attempt or run.status == RunData.Status.ACTIVE:
		return
	active_attempt = null
	if run.status == RunData.Status.VICTORY:
		data.profile.total_victories += 1
		complete_chapter(run.chapter, run)
		if is_final_chapter(run.chapter):
			run.campaign_complete = true
			data.profile.campaign_victories = mini(GameLimits.MAX_SAFE_INT, data.profile.campaign_victories + 1)
			data.campaign.xp_claimed_encounters.clear()
			data.emit_changed()
			campaign_completed.emit(run)
			return
	elif progression.defeat_xp > 0:
		_itemize(run, "Defeat", progression.defeat_xp)
		var reached := apply_hunt_xp(progression.defeat_xp)
		run.ranks_gained.append_array(reached)
		var unlocks := sync_unlocks(run)
		data.emit_changed()
		announce_unlocks(unlocks)
		announce_hunt_xp(progression.defeat_xp, "Defeat", reached)
		return
	data.emit_changed()

## Hunt Rank plays no part here: chapters unlock by completion alone.
## Milestone unlocks, and Hunt Rank unlocks waiting on the newly reached
## chapter, apply here.
func complete_chapter(chapter: ChapterData, run: RunData = null) -> void:
	if chapter.id not in data.profile.completed_chapter_ids:
		data.profile.completed_chapter_ids.append(chapter.id)
		if chapter.id == &"chapter_01":
			adjust_cylinder_spin_count(1)
	var next := find_chapter(chapter.next_chapter_id)
	if next and next.id not in data.profile.unlocked_chapter_ids:
		data.profile.unlocked_chapter_ids.append(next.id)
	sync_chapter_milestones()
	# A repeat clear earns the campaign reward even when the profile already owns it.
	if run and run.campaign_trick_progression:
		for trick in DuelCatalog.UNLOCKABLE_TRICKS:
			for condition in Collection.rule_for(trick).conditions:
				if condition.chapter_id == chapter.id and collection.is_unlocked(Collection.Kind.TRICK, trick.get_id()):
					_note_run_unlocks(run, Collection.Kind.TRICK, PackedStringArray([trick.get_id()]))
	reward_first_clear(chapter, run)
	var unlocks := sync_unlocks(run)
	if not unlocks.is_empty():
		data.emit_changed()
		announce_unlocks(unlocks)

func sync_chapter_milestones() -> bool:
	var previous := data.profile.highest_completed_chapter
	for index in chapters.size():
		if chapters[index].id in data.profile.completed_chapter_ids:
			data.profile.highest_completed_chapter = maxi(data.profile.highest_completed_chapter, index + 1)
	if not BuildConfig.is_demo and &"chapter_03" in data.profile.completed_chapter_ids and "last_stand" not in data.profile.unlock_flags:
		data.profile.unlock_flags.append("last_stand")
		return true
	return previous != data.profile.highest_completed_chapter
