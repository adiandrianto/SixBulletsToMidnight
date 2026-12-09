class_name SaveManager
extends RefCounted

const DEFAULT_PATH := "user://campaign.json"
# Missing counters keep their CampaignData default, so older saves load money as 0.
# Expedition fields (version 4) and combo discoveries (version 5) use defaults for older saves.
const COUNTERS := [&"total_attempts", &"total_victories", &"hunter_xp", &"hunter_rank", &"money",
	&"expedition_cash", &"expedition_id", &"expedition_serial"]
const ID_LISTS := [&"unlocked_chapter_ids", &"completed_chapter_ids", &"unlocked_ammunition_ids",
	&"unlocked_trinket_ids", &"unlocked_revolver_ids", &"unlocked_trick_ids", &"completed_onboarding_milestones",
	&"discovered_combo_ids"]

var path: String
var writable := true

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
	# Versions 2-5 add optional fields (3: permanent money, 4: expedition
	# ledger, 5: combo discoveries). Version 1 uses the same IDs and counters.
	if not (version >= 1 and version <= CampaignData.VERSION and floor(version) == version):
		return null
	return decode(fields)

func decode(fields: Dictionary) -> CampaignData:
	var result := CampaignData.new()
	if not fields.get("checkpoint", {}) is Dictionary:
		return null
	result.checkpoint = fields.get("checkpoint", {})
	var selected: Variant = fields.get("selected_chapter_id", "")
	if selected is String:
		result.selected_chapter_id = StringName(selected)
	for key: StringName in COUNTERS:
		var value: Variant = fields.get(key, result.get(key))
		if not valid_count(value):
			return null
		result.set(key, int(value))
	if result.total_victories > result.total_attempts:
		return null
	# An open expedition always has an id at or below the serial; cash needs an id.
	if result.expedition_id > result.expedition_serial or (result.expedition_cash > 0 and result.expedition_id == 0):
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
	var loadout: Variant = fields.get("starting_loadout", {})
	var mastery: Variant = fields.get("mastery_progress", {})
	if not loadout is Dictionary or not mastery is Dictionary:
		return null
	for slot: String in loadout:
		if slot in ["pouch", "tricks", "revolver"] and not loadout[slot] is Array:
			result.starting_loadout[slot] = PackedStringArray()
			continue
		if slot.is_empty() or not loadout[slot] is Array:
			return null
		var items := PackedStringArray()
		for id: Variant in loadout[slot]:
			if not id is String or id.is_empty():
				if slot in ["pouch", "tricks", "revolver"]:
					items.clear()
					break
				return null
			items.append(id)
		result.starting_loadout[slot] = items
	for id: String in mastery:
		if id.is_empty() or not valid_count(mastery[id]):
			return null
		result.mastery_progress[id] = int(mastery[id])
	return result

func valid_count(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 0 and value <= GameLimits.MAX_SAFE_INT and floor(value) == value

func save_campaign(data: CampaignData) -> Error:
	if not writable:
		return ERR_UNAVAILABLE
	var fields := {"checkpoint": data.checkpoint, "save_version": data.save_version, "selected_chapter_id": data.selected_chapter_id, "starting_loadout": data.starting_loadout, "mastery_progress": data.mastery_progress}
	for key: StringName in COUNTERS + ID_LISTS:
		fields[key] = data.get(key)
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
