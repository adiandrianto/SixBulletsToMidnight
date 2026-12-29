class_name SaveManager
extends RefCounted

static var DEFAULT_PATH := BuildConfig.save_path
const COUNTERS := [&"total_attempts", &"total_victories", &"hunter_xp", &"hunter_rank", &"highest_completed_chapter", &"last_stand_personal_best", &"campaign_victories", &"last_stand_runs", &"last_stand_best_cycle"]
## Two-round combos of older builds. Only saves before RESTORED_COMBOS_VERSION
## drop or rename them: the current two-round combos use these IDs again.
const REMOVED_COMBOS := ["AA", "C15", "FF", "RR", "FA"]
const RENAMED_COMBOS := {"PP": "FPP", "BB": "FBB"}
const RESTORED_COMBOS_VERSION := 10
const REMOVED_TRINKETS := ["tooth", "cylinder", "resolve"]
const ID_LISTS := [&"unlocked_chapter_ids", &"completed_chapter_ids", &"unlocked_ammunition_ids",
	&"unlocked_trinket_ids", &"unlocked_revolver_ids", &"unlocked_trick_ids", &"completed_onboarding_milestones",
	&"discovered_combo_ids", &"unlock_flags", &"first_clear_bonus_chapter_ids"]
## First version that nests profile, campaign and last_stand sections.
const NESTED_VERSION := 8

var path: String
var writable := true
var migrated := false

func _init(save_path := DEFAULT_PATH) -> void:
	path = save_path

func load_campaign() -> CampaignData:
	for source: String in [path, path + ".bak"]:
		if not FileAccess.file_exists(source):
			continue
		var loaded := read_campaign(source)
		if loaded:
			return loaded
		if not writable:
			break
		var archive := "%s.corrupt-%d" % [source, Time.get_ticks_usec()]
		if DirAccess.rename_absolute(source, archive) != OK:
			writable = false
			break
		push_warning("Invalid campaign save retained at %s." % archive)
	return CampaignData.new()

func read_campaign(source: String) -> CampaignData:
	var file := FileAccess.open(source, FileAccess.READ)
	if not file:
		writable = false
		push_warning("Cannot read campaign save: %s" % source)
		return null
	var parser := JSON.new()
	var parsed := parser.parse(file.get_as_text())
	file.close()
	if parsed != OK or not parser.data is Dictionary:
		return null
	var fields: Dictionary = parser.data
	var version: Variant = fields.get("save_version")
	if typeof(version) not in [TYPE_FLOAT, TYPE_INT]:
		return null
	if version > CampaignData.VERSION:
		writable = false
		push_warning("Newer campaign save version %s; keeping the file intact." % version)
		return null
	if not (version >= 1 and version <= CampaignData.VERSION and floor(version) == version):
		return null
	var result := CampaignData.new()
	var profile: Variant = fields
	var campaign: Variant = fields
	if version >= NESTED_VERSION:
		profile = fields.get("profile")
		campaign = fields.get("campaign")
		if not profile is Dictionary or not campaign is Dictionary or not fields.has("last_stand"):
			return null
		if fields.last_stand != null:
			result.last_stand = decode_last_stand(fields.last_stand, version < 9)
			if not result.last_stand:
				return null
	result.profile = decode_profile(profile)
	if not result.profile or not campaign.get("checkpoint", {}) is Dictionary:
		return null
	if version < 9:
		# Chapters cleared before the first-clear bonus existed were paid under the
		# old XP table; mark them paid so a replay cannot claim the bonus again.
		result.profile.first_clear_bonus_chapter_ids = result.profile.completed_chapter_ids.duplicate()
	if not decode_starting_loadout(campaign.get("starting_loadout", {}), result.campaign):
		return null
	var selected: Variant = campaign.get("selected_chapter_id", "")
	if not selected is String:
		return null
	result.campaign.selected_chapter_id = StringName(selected)
	result.campaign.checkpoint = campaign.get("checkpoint", {})
	if version < 7:
		if not migrate_wallet(result.campaign.checkpoint, fields):
			return null
	migrated = version < CampaignData.VERSION
	if not valid_campaign_checkpoint(result.campaign.checkpoint):
		return null
	# Old saves only have the latest recoverable checkpoint in the chapter.
	var entry: Variant = campaign.get("chapter_checkpoint", result.campaign.checkpoint)
	if not entry is Dictionary or not valid_campaign_checkpoint(entry):
		return null
	result.campaign.chapter_checkpoint = entry.duplicate(true)
	if version < 10:
		scale_saved_cash(result.profile.last_stand_last_run)
		if result.last_stand:
			result.last_stand.money = scaled_cash(result.last_stand.money)
			scale_saved_cash(result.last_stand.statistics)
			scale_saved_cash(result.last_stand.current_encounter)
	for state in [result.campaign.checkpoint, result.campaign.chapter_checkpoint]:
		if version < 10:
			scale_saved_cash(state)
		if state.has("combos") and version < RESTORED_COMBOS_VERSION:
			for id in REMOVED_COMBOS:
				state.combos.erase(id)
			for id in RENAMED_COMBOS:
				if state.combos.has(id):
					var renamed: String = RENAMED_COMBOS[id]
					state.combos[renamed] = int(state.combos.get(renamed, 0)) + int(state.combos[id])
					state.combos.erase(id)
		for key in ["owned_trinkets", "equipped_trinkets", "eligible_trinkets", "new_trinkets"]:
			if state.has(key):
				state[key] = migrate_trinkets(state[key])
		if state.get("shop_item") == "blood_money":
			state.shop_item = "badge"
		elif state.get("shop_item") in REMOVED_TRINKETS:
			state.shop_item = ""
		if not state.get("pending", {}).is_empty():
			if state.pending.item == "blood_money":
				state.pending.item = "badge"
			elif state.pending.item in REMOVED_TRINKETS:
				state.pending.item = ""
			state.pending.options = migrate_trinkets(state.pending.options, "trinket:")
	# Preserve discoveries when a status combo gains its Focus opener.
	if version < RESTORED_COMBOS_VERSION:
		var discoveries := PackedStringArray()
		for id in result.profile.discovered_combo_ids:
			if id in REMOVED_COMBOS:
				continue
			var current: String = RENAMED_COMBOS.get(id, id)
			if current not in discoveries:
				discoveries.append(current)
		result.profile.discovered_combo_ids = discoveries
	result.profile.unlocked_trinket_ids = PackedStringArray(migrate_trinkets(result.profile.unlocked_trinket_ids))
	if result.last_stand:
		result.last_stand.owned_trinkets = PackedStringArray(migrate_trinkets(result.last_stand.owned_trinkets))
		result.last_stand.equipped_trinkets = PackedStringArray(migrate_trinkets(result.last_stand.equipped_trinkets))
	var claimed: Variant = campaign.get("xp_claimed", [])
	if not valid_strings(claimed):
		return null
	result.campaign.xp_claimed_encounters = PackedStringArray(claimed)
	return result

func migrate_trinkets(ids: Variant, prefix := "") -> Array:
	var values := Array(ids).duplicate()
	for removed in REMOVED_TRINKETS:
		while prefix + removed in values:
			values.erase(prefix + removed)
	var old := prefix + "blood_money"
	var replacement := prefix + "badge"
	while old in values:
		if replacement in values:
			values.erase(old)
		else:
			values[values.find(old)] = replacement
	return values


func valid_campaign_checkpoint(state: Dictionary) -> bool:
	if state.is_empty():
		return true
	for field in ["chapter", "seed", "rng", "shop_item"]:
		if not state.get(field) is String:
			return false
	for field in ["hp", "hunt_stage", "regular_bounty_wins", "money", "money_earned", "xp_encounters"]:
		if not valid_count(state.get(field)):
			return false
	if not valid_count(state.get("max_hp", 25)) or not state.get("encounter", "") is String:
		return false
	for field in ["pouch", "lieutenants", "new_tricks", "new_ammo", "ranks", "eligible", "offers",
			"defeated_lieutenant_ids", "defeated_enemies", "completed_ids", "owned_trinkets", "equipped_trinkets"]:
		if not valid_strings(state.get(field)):
			return false
	if state.has("revolver") and (not state.revolver is String or not valid_strings(state.get("tricks"))):
		return false
	for field in ["eligible_trinkets", "new_trinkets", "new_revolvers", "reserved_ammo"]:
		if state.has(field) and not valid_strings(state[field]):
			return false
	if not state.get("pending") is Dictionary or not state.get("objectives") is Dictionary:
		return false
	for field in ["combos", "xp"]:
		if not state.get(field) is Dictionary:
			return false
		for count: Variant in state[field].values():
			if not valid_count(count):
				return false
	if not state.get("stock") is Array or not state.get("sold") is bool or typeof(state.get("elapsed")) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	for row: Variant in state.stock:
		if not row is Array or row.size() != 2 or not row[0] is String or not row[1] is bool:
			return false
	var pending: Dictionary = state.pending
	if not pending.is_empty():
		for field in ["contract", "objective", "item"]:
			if not pending.get(field) is String:
				return false
		for field in ["objective_status", "recovered", "money"]:
			if not valid_count(pending.get(field)):
				return false
		if not valid_strings(pending.get("options")):
			return false
	return true

func valid_strings(values: Variant) -> bool:
	if typeof(values) not in [TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY]:
		return false
	for entry: Variant in values:
		if not entry is String or entry.is_empty():
			return false
	return true

## Only balances assigned to this checkpoint are spendable. Old savings stay retired.
func migrate_wallet(state: Dictionary, fields: Dictionary) -> bool:
	var expedition: Variant = fields.get("expedition_id", 0)
	var cash: Variant = fields.get("expedition_cash", 0)
	var serial: Variant = fields.get("expedition_serial", 0)
	if not valid_count(expedition) or not valid_count(cash) or not valid_count(serial):
		return false
	if expedition > serial or (expedition == 0 and cash > 0):
		return false
	if state.is_empty() or expedition == 0 or state.get("expedition_id") != expedition:
		state.clear()
		return true
	var favors: Variant = state.get("favors", 0)
	var earned: Variant = state.get("money_earned", 0)
	var favor_earned: Variant = state.get("favors_earned", 0)
	if not valid_count(favors) or not valid_count(earned) or not valid_count(favor_earned):
		return false
	if not GameLimits.can_add(int(cash), int(favors)) or not GameLimits.can_add(int(earned), int(favor_earned)):
		return false
	state.money = int(cash) + int(favors)
	state.money_earned = int(earned) + int(favor_earned)
	for field in ["favors", "favors_earned", "expedition_id", "expedition_budget", "money_deposited"]:
		state.erase(field)
	var pending: Variant = state.get("pending", {})
	if not pending is Dictionary:
		return false
	if not pending.is_empty():
		if not valid_count(pending.get("money", 0)) or not valid_count(pending.get("favor", 0)):
			return false
		if not GameLimits.can_add(int(pending.get("money", 0)), int(pending.get("favor", 0))):
			return false
		pending.money = int(pending.get("money", 0)) + int(pending.get("favor", 0))
		pending.erase("favor")
	return true

func decode_profile(fields: Dictionary) -> HunterProfile:
	var result := HunterProfile.new()
	for key: StringName in COUNTERS:
		var value: Variant = fields.get(key, result.get(key))
		if not valid_count(value):
			return null
		result.set(key, int(value))
	if result.total_victories > result.total_attempts:
		return null
	for key: StringName in ID_LISTS:
		var entries: Variant = fields.get(key, [])
		if not entries is Array:
			return null
		var ids := PackedStringArray()
		for entry: Variant in entries:
			if not entry is String or entry.is_empty():
				return null
			if entry not in ids:
				ids.append(entry)
		result.set(key, ids)
	var last_run: Variant = fields.get("last_stand_last_run", {})
	if not last_run is Dictionary or not valid_json_value(last_run):
		return null
	result.last_stand_last_run = last_run.duplicate(true)
	var mastery: Variant = fields.get("mastery_progress", {})
	if not mastery is Dictionary:
		return null
	for id: String in mastery:
		if id.is_empty() or not valid_count(mastery[id]):
			return null
		result.mastery_progress[id] = int(mastery[id])
	return result

func decode_starting_loadout(loadout: Variant, result: CampaignState) -> bool:
	if not loadout is Dictionary:
		return false
	for slot: String in loadout:
		if slot in ["pouch", "tricks", "revolver"] and not loadout[slot] is Array:
			result.starting_loadout[slot] = PackedStringArray()
			continue
		if slot.is_empty() or not loadout[slot] is Array:
			return false
		var items := PackedStringArray()
		for id: Variant in loadout[slot]:
			if not id is String or id.is_empty():
				if slot in ["pouch", "tricks", "revolver"]:
					items.clear()
					break
				return false
			items.append(id)
		result.starting_loadout[slot] = items
	return true

const STAND_COUNTS := ["encounters_completed", "xp_encounters", "hunt_xp_earned", "difficulty", "money", "max_hp", "hp"]
const STAND_LISTS := ["pouch", "owned_trinkets", "equipped_trinkets", "tricks"]
const STAND_FIELDS := STAND_COUNTS + STAND_LISTS + ["revolver", "current_encounter", "statistics"]

## legacy: a version 8 Last Stand, saved before XP claims. Its completed
## encounters count as already paid, so loading it never pays them again.
func decode_last_stand(raw: Variant, legacy := false) -> LastStandState:
	if not raw is Dictionary:
		return null
	var result := LastStandState.new()
	for key: String in STAND_COUNTS:
		var value: Variant = raw.get(key)
		if legacy and value == null:
			value = raw.get("encounters_completed") if key == "xp_encounters" else 0
		if not valid_count(value):
			return null
		result.set(key, int(value))
	if result.hp > result.max_hp or result.max_hp == 0 or result.difficulty == 0:
		return null
	if result.xp_encounters > result.encounters_completed:
		return null
	for key: String in STAND_LISTS:
		if not valid_strings(raw.get(key)):
			return null
		result.set(key, PackedStringArray(raw[key]))
	if not raw.get("revolver") is String:
		return null
	result.revolver = raw.revolver
	for key: String in ["current_encounter", "statistics"]:
		if not raw.get(key) is Dictionary or not valid_json_value(raw[key]):
			return null
		result.set(key, raw[key].duplicate(true))
	return result

func valid_json_value(value: Variant, depth := 0) -> bool:
	if depth > 32:
		return false
	match typeof(value):
		TYPE_DICTIONARY:
			for key: Variant in value:
				if not key is String or not valid_json_value(value[key], depth + 1):
					return false
		TYPE_ARRAY:
			for entry: Variant in value:
				if not valid_json_value(entry, depth + 1):
					return false
		TYPE_FLOAT:
			return is_finite(value) and absf(value) <= GameLimits.MAX_SAFE_INT
		TYPE_INT:
			return value >= -GameLimits.MAX_SAFE_INT and value <= GameLimits.MAX_SAFE_INT
		TYPE_NIL, TYPE_BOOL, TYPE_STRING:
			return true
		_:
			return false
	return true

## Version 10 multiplies prices and payouts by ten. Preserve old buying power.
func scaled_cash(amount: int) -> int:
	return mini(GameLimits.MAX_SAFE_INT, amount * 10)

func scale_saved_cash(state: Dictionary) -> void:
	for key in ["money", "money_earned"]:
		if valid_count(state.get(key)):
			state[key] = scaled_cash(int(state[key]))
	if state.get("pending") is Dictionary and valid_count(state.pending.get("money")):
		state.pending.money = scaled_cash(int(state.pending.money))

func valid_count(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 0 and value <= GameLimits.MAX_SAFE_INT and floor(value) == value

func save_campaign(data: CampaignData) -> Error:
	if not writable:
		return ERR_UNAVAILABLE
	var profile := {"mastery_progress": data.profile.mastery_progress, "last_stand_last_run": data.profile.last_stand_last_run}
	for key: StringName in COUNTERS + ID_LISTS:
		profile[key] = data.profile.get(key)
	var fields := {"save_version": CampaignData.VERSION, "profile": profile,
		"campaign": {"starting_loadout": data.campaign.starting_loadout, "chapter_checkpoint": data.campaign.chapter_checkpoint,
			"selected_chapter_id": data.campaign.selected_chapter_id, "checkpoint": data.campaign.checkpoint,
			"xp_claimed": data.campaign.xp_claimed_encounters},
		"last_stand": null}
	if data.last_stand:
		var stand := {}
		for key: String in STAND_FIELDS:
			stand[key] = data.last_stand.get(key)
		if not decode_last_stand(stand):
			return ERR_INVALID_DATA
		fields.last_stand = stand
	var temporary := "%s.%d.tmp" % [path, OS.get_process_id()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	var written := file.store_string(JSON.stringify(fields, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK:
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(path):
		error = DirAccess.rename_absolute(path, path + ".bak")
		if error != OK:
			return error
	return DirAccess.rename_absolute(temporary, path)
