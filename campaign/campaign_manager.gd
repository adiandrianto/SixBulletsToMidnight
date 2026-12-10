class_name CampaignManager
extends Node

signal campaign_changed(data: CampaignData)
signal money_changed(balance: int)

signal ammunition_unlocked(ids: PackedStringArray)
signal tricks_unlocked(ids: PackedStringArray)
signal rank_changed(previous: HunterRankData, current: HunterRankData)

@export var ranks: Array[HunterRankData] = [
	preload("uid://dtpkpr0mb1w3v"),  # res://campaign/ranks/greenhorn.tres
	preload("uid://c8yxjfrw7cehw"),  # res://campaign/ranks/deputy.tres
	preload("uid://d36dmnxh8htx2"),  # res://campaign/ranks/gunslinger.tres
	preload("uid://c4jyoj4ek51jh"),  # res://campaign/ranks/veteran.tres
	preload("uid://bijdru72uo62j"),  # res://campaign/ranks/marshal.tres
	preload("uid://bfht1lusskhx7"),  # res://campaign/ranks/legend.tres
]
@export var bounty_xp: Dictionary[String, int] = {"Easy": 20, "Medium": 30, "Hard": 40}
@export_range(0, 1000, 1, "or_greater") var lieutenant_xp := 50
@export_range(0, 1000, 1, "or_greater") var gang_leader_xp := 150
@export_range(0, 1000, 1, "or_greater") var showdown_lieutenant_xp := 50
@export_range(0, 1000, 1, "or_greater") var objective_xp := 10
@export var chapters: Array[ChapterData] = []
var save_path := SaveManager.DEFAULT_PATH
var data: CampaignData
var resolving_encounter := false
var storage: SaveManager
var in_hideout := false
var active_attempt: RunData
var current_spin_count := 1
## Shown once in the Hideout when a saved loadout had to be repaired at load.
var loadout_notice := ""
## Shown once in the Hideout when an interrupted expedition was refunded at load.
var expedition_notice := ""

func _ready() -> void:
	storage = SaveManager.new(save_path)
	data = storage.load_campaign()
	var renamed := migrate_trick_ids()
	data.changed.connect(persist)
	ranks.sort_custom(func(a: HunterRankData, b: HunterRankData) -> bool: return a.xp_threshold < b.xp_threshold)
	var derived_rank := rank_number(data.hunter_xp)
	var needs_save := data.hunter_rank != derived_rank or renamed
	data.hunter_rank = derived_rank
	if not chapters.is_empty() and chapters[0].id not in data.unlocked_chapter_ids:
		data.unlocked_chapter_ids.append(chapters[0].id)
		needs_save = true
	for chapter in chapters:
		if chapter.id in data.completed_chapter_ids and find_chapter(chapter.next_chapter_id) and chapter.next_chapter_id not in data.unlocked_chapter_ids:
			data.unlocked_chapter_ids.append(chapter.next_chapter_id)
			needs_save = true
	if grant_revolvers():
		needs_save = true
	# Runs are not saved, so an expedition still open at launch was interrupted:
	# its cash goes back to savings, once.
	if data.expedition_id != 0 and data.checkpoint.get("expedition_id", 0) != data.expedition_id:
		var refund := data.expedition_cash
		data.money += refund
		data.expedition_cash = 0
		data.expedition_id = 0
		needs_save = true
		if refund > 0:
			expedition_notice = "Recovered $%d from an interrupted expedition." % refund
	var selected := StartingLoadout.new(data, current_rank()).revolver
	var slot := PackedStringArray([selected.id])
	if not data.starting_loadout.has("revolver") or data.starting_loadout["revolver"] != slot:
		data.starting_loadout["revolver"] = slot
		needs_save = true
	if not grant_ammunition().is_empty():
		needs_save = true
	if data.starting_loadout.has("pouch"):
		var saved_problem := validate_pouch(data.starting_loadout["pouch"]).problem
		if not saved_problem.is_empty():
			data.starting_loadout.erase("pouch")
			loadout_notice = "Saved starting pouch was invalid (%s) and has been reset to the default." % saved_problem.trim_suffix(".")
			push_warning(loadout_notice)
			needs_save = true
	if not grant_tricks().is_empty():
		needs_save = true
	if data.starting_loadout.has("tricks") and StartingLoadout.resolve_tricks(data.starting_loadout["tricks"], data).is_empty():
		data.starting_loadout.erase("tricks")
		needs_save = true
	if needs_save:
		data.emit_changed()

func validate_pouch(ids: PackedStringArray) -> StartingPouch:
	return StartingPouch.new(ids, data, current_rank())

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
	if StartingLoadout.resolve_tricks(ids, data).is_empty():
		return "Equip four distinct unlocked Tricks with Quick Load in its fixed slot."
	return _save_loadout_slot("tricks", ids)

func _save_loadout_slot(slot: String, ids: PackedStringArray) -> String:
	# Commit to disk before publishing the new permanent loadout.
	var snapshot := data.duplicate(true) as CampaignData
	snapshot.starting_loadout[slot] = ids.duplicate()
	var error := storage.save_campaign(snapshot)
	if error != OK:
		return "Could not save loadout: %s" % error_string(error)
	data.starting_loadout[slot] = ids.duplicate()
	campaign_changed.emit(data)
	return ""

func equip_revolver(id: StringName) -> String:
	if not in_hideout or active_attempt:
		return "Return to the Hideout to equip a revolver."
	if id not in data.unlocked_revolver_ids or not DuelCatalog.revolver_for_id(id):
		return "This revolver is locked."
	return _save_loadout_slot("revolver", PackedStringArray([id]))

func grant_revolvers(defeated: EnemyDefinition = null) -> bool:
	var added := false
	for revolver in DuelCatalog.REVOLVERS:
		if revolver.id in data.unlocked_revolver_ids:
			continue
		if revolver.minimum_rank and data.hunter_xp < revolver.minimum_rank.xp_threshold:
			continue
		if revolver.required_defeat and revolver.required_defeat != defeated:
			var cleared := false
			for chapter in chapters:
				if chapter.id in data.completed_chapter_ids and chapter.gang_leader and chapter.gang_leader.enemy == revolver.required_defeat:
					cleared = true
					break
			if not cleared:
				continue
		data.unlocked_revolver_ids.append(revolver.id)
		added = true
	return added

## Saves from before Speed Loader replaced Mulligan keep their unlock and loadout.
func migrate_trick_ids() -> bool:
	const RENAMED := {"mulligan": "speed_loader"}
	var changed := false
	for old: String in RENAMED:
		var index := data.unlocked_trick_ids.find(old)
		if index >= 0:
			data.unlocked_trick_ids[index] = RENAMED[old]
			changed = true
		if data.starting_loadout.has("tricks"):
			var ids := PackedStringArray(data.starting_loadout["tricks"])
			var slot := ids.find(old)
			if slot >= 0:
				ids[slot] = RENAMED[old]
				data.starting_loadout["tricks"] = ids
				changed = true
	return changed

func grant_tricks() -> PackedStringArray:
	var added := PackedStringArray()
	for trick in DuelCatalog.all_tricks():
		var id := trick.get_id()
		if id in data.unlocked_trick_ids:
			continue
		if trick in DuelCatalog.STARTING_TRICKS or (trick.minimum_hunter_rank and data.hunter_xp >= trick.minimum_hunter_rank.xp_threshold):
			data.unlocked_trick_ids.append(id)
			added.append(id)
	return added

func grant_ammunition() -> PackedStringArray:
	var added := PackedStringArray()
	for id in DuelCatalog.ammunition_ids_for_xp(data.hunter_xp):
		if id not in data.unlocked_ammunition_ids:
			data.unlocked_ammunition_ids.append(id)
			added.append(id)
	return added

## First activation reveals a combo immediately, even if the encounter is lost.
func record_combo(combo: ComboDefinition) -> void:
	if combo == null or data == null or combo.id in data.discovered_combo_ids:
		return
	for active: ComboDefinition in ComboResolver.ACTIVE_COMBOS.combos:
		if active.id == combo.id:
			data.discovered_combo_ids.append(String(combo.id))
			data.emit_changed()
			return

func rank_number(xp: int) -> int:
	var number := 0
	for rank in ranks:
		if xp < rank.xp_threshold:
			break
		number += 1
	return number

func current_rank() -> HunterRankData:
	return ranks[data.hunter_rank - 1] if data.hunter_rank > 0 else null

func next_rank() -> HunterRankData:
	return ranks[data.hunter_rank] if data.hunter_rank < ranks.size() else null

func reward_encounter(run: RunData, contract: BountyData, objective_complete: bool, showdown := false) -> void:
	if run != active_attempt or not run or run.status != RunData.Status.ACTIVE:
		return
	# Contract IDs can repeat on later stages. Claim the completion ordinal before emitting signals.
	if run.contracts_completed != run.xp_encounters + 1 or run.completed_ids.back() != contract.id:
		return
	run.xp_encounters += 1
	var source := contract.difficulty + " bounty"
	# Midnight clock: a Gang Leader beaten early pays XP for every hour left.
	var early_xp := 0
	var amount := maxi(0, bounty_xp.get(contract.difficulty, 0))
	if showdown:
		source = "Showdown lieutenant"
		amount = showdown_lieutenant_xp
	elif contract == run.chapter.gang_leader or contract.contract_type == BountyData.ContractType.BOSS:
		source = "Gang leader"
		amount = gang_leader_xp
		early_xp = maxi(0, run.early_showdown_bonus().y)
	elif run.is_veteran(contract):
		source = "Veteran lieutenant"
		amount = run.chapter.veteran_variant.xp
	elif contract in run.chapter.lieutenant_pool or contract.contract_type == BountyData.ContractType.LIEUTENANT:
		source = "Lieutenant"
		amount = lieutenant_xp
	run.xp_breakdown[source] = run.xp_breakdown.get(source, 0) + amount
	if early_xp > 0:
		run.xp_breakdown["Before midnight"] = run.xp_breakdown.get("Before midnight", 0) + early_xp
		amount += early_xp
	if objective_complete:
		run.xp_breakdown["Optional objectives"] = run.xp_breakdown.get("Optional objectives", 0) + objective_xp
		amount += objective_xp
	var previous := data.hunter_rank
	data.hunter_xp += amount
	data.hunter_rank = rank_number(data.hunter_xp)
	grant_revolvers(contract.enemy)
	var attained := ranks.slice(previous, data.hunter_rank)
	run.ranks_gained.append_array(attained)
	var added := PackedStringArray()
	var new_tricks := PackedStringArray()
	if not attained.is_empty():
		new_tricks = grant_tricks()
		run.new_trick_ids.append_array(new_tricks)
		added = grant_ammunition()
		run.new_ammunition_ids.append_array(added)
	data.emit_changed()
	if not new_tricks.is_empty():
		tricks_unlocked.emit(new_tricks)
	if not added.is_empty():
		ammunition_unlocked.emit(added)
	for i in range(previous, previous + attained.size()):
		rank_changed.emit(ranks[i - 1] if i > 0 else null, ranks[i])

func can_spend_money(amount: int) -> bool:
	return amount > 0 and amount <= data.money

# Permanent money is saved immediately after every change.
func add_money(amount: int) -> bool:
	if amount <= 0 or not GameLimits.can_add(data.money, amount):
		return false
	data.money += amount
	_publish_money()
	return true

func spend_money(amount: int) -> bool:
	if not can_spend_money(amount):
		return false
	data.money -= amount
	_publish_money()
	return true

# --- Expedition ledger -----------------------------------------------------
# The only path between savings and a run. Every change is a single save, and
# each call names its expedition id, so stale or repeated calls do nothing.

## Largest allocation allowed now: savings, capped and rounded down to the step.
## pending_refund counts cash an open expedition is about to return to savings.
func max_expedition_budget(cap: int, step: int, pending_refund := 0) -> int:
	var limit := mini(data.money + maxi(pending_refund, 0), maxi(cap, 0))
	return limit - limit % step if step > 0 else limit

## Whether amount is a legal allocation (ignoring any expedition still open).
func expedition_budget_allowed(amount: int, cap: int, step: int, pending_refund := 0) -> bool:
	if amount < 0 or amount > max_expedition_budget(cap, step, pending_refund):
		return false
	return step <= 0 or amount % step == 0

## Moves amount from savings to a new expedition. Returns its id, or 0 when
## refused (invalid amount, or another expedition still holds funds).
func open_expedition(amount: int, cap: int, step: int) -> int:
	if data.expedition_id != 0 or not expedition_budget_allowed(amount, cap, step):
		return 0
	data.money -= amount
	data.expedition_serial += 1
	data.expedition_id = data.expedition_serial
	data.expedition_cash = amount
	_publish_money()
	return data.expedition_id

## Records the run's current cash so an interruption can refund it.
func record_expedition_cash(id: int, cash: int) -> bool:
	if id == 0 or id != data.expedition_id or cash < 0:
		return false
	if cash != data.expedition_cash:
		data.expedition_cash = cash
		data.emit_changed()
	return true

## Returns the expedition's cash to savings and closes it. Only the first call
## for an id pays; later ones return -1.
func settle_expedition(id: int) -> int:
	if id == 0 or id != data.expedition_id:
		return -1
	var returned := data.expedition_cash
	data.checkpoint.clear()
	data.money += returned
	data.expedition_cash = 0
	data.expedition_id = 0
	_publish_money()
	return returned

func _publish_money() -> void:
	data.emit_changed()
	money_changed.emit(data.money)

func persist() -> void:
	if storage.writable and not resolving_encounter:
		var error := storage.save_campaign(data)
		if error != OK:
			push_warning("Campaign save failed: %s" % error_string(error))
	campaign_changed.emit(data)

func find_chapter(id: StringName) -> ChapterData:
	for chapter in chapters:
		if chapter.id == id:
			return chapter
	return null

func select_chapter(chapter: ChapterData) -> bool:
	if not chapter or chapter not in chapters or chapter.id not in data.unlocked_chapter_ids:
		return false
	if data.selected_chapter_id != chapter.id:
		data.selected_chapter_id = chapter.id
		data.emit_changed()
	return true

func preferred_chapter() -> ChapterData:
	var selected := find_chapter(data.selected_chapter_id)
	if selected and selected.id in data.unlocked_chapter_ids:
		return selected
	for chapter in chapters:
		if chapter.id in data.unlocked_chapter_ids and chapter.id not in data.completed_chapter_ids:
			return chapter
	return chapters[0] if not chapters.is_empty() else null

## Adds or removes full rotations before the selected chamber lines up.
func adjust_cylinder_spin_count(count: int) -> void:
	current_spin_count = maxi(0, current_spin_count + count)


func setup_chapter_spin_count(chapter: ChapterData) -> void:
	current_spin_count = 1
	if chapter.id == &"chapter_01":
		adjust_cylinder_spin_count(2 if chapter.id in data.completed_chapter_ids else 1)


func begin_attempt(run: RunData) -> void:
	if run == active_attempt or run.status != RunData.Status.ACTIVE:
		return
	active_attempt = run
	setup_chapter_spin_count(run.chapter)
	data.selected_chapter_id = run.chapter.id
	data.total_attempts += 1
	data.emit_changed()

func finish_attempt(run: RunData) -> void:
	if not run or run != active_attempt or run.status == RunData.Status.ACTIVE:
		return
	active_attempt = null
	if run.status == RunData.Status.VICTORY:
		data.total_victories += 1
		complete_chapter(run.chapter)
	data.emit_changed()

func complete_chapter(chapter: ChapterData) -> void:
	if chapter.id not in data.completed_chapter_ids:
		data.completed_chapter_ids.append(chapter.id)
		if chapter.id == &"chapter_01":
			adjust_cylinder_spin_count(1)
	var next := find_chapter(chapter.next_chapter_id)
	if next and next.id not in data.unlocked_chapter_ids:
		data.unlocked_chapter_ids.append(next.id)
