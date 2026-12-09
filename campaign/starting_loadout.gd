class_name StartingLoadout
extends RefCounted

var revolver: RevolverData
var pouch: Array[BulletDefinition] = []
var tricks: Array[TrickDefinition] = []
var problem := ""
## Set when a saved pouch failed validation and the default pouch was used instead.
var notice := ""

func _init(career: CampaignData, rank: HunterRankData) -> void:
	var slots := career.starting_loadout
	var ids: PackedStringArray = slots.get("revolver", PackedStringArray())
	if ids.size() == 1 and ids[0] in career.unlocked_revolver_ids:
		revolver = DuelCatalog.revolver_for_id(ids[0])
	if not revolver:
		revolver = DuelCatalog.DEFAULT_REVOLVER
	var selection := StartingPouch.new(slots.get("pouch", StartingPouch.default_ids()), career, rank)
	if not selection.problem.is_empty() and slots.has("pouch"):
		# An older or edited save can break current rules. Never start a run with it,
		# and never block the player: fall back to the default pouch.
		notice = "Saved starting pouch was invalid (%s) and has been reset to the default." % selection.problem.trim_suffix(".")
		selection = StartingPouch.new(StartingPouch.default_ids(), career, rank)
	pouch = selection.rounds
	if not selection.problem.is_empty():
		problem = selection.problem
	tricks = resolve_tricks(slots.get("tricks", DuelCatalog.default_trick_ids()), career)
	if tricks.is_empty():
		tricks = DuelCatalog.STARTING_TRICKS.duplicate()

static func resolve_tricks(ids: PackedStringArray, career: CampaignData) -> Array[TrickDefinition]:
	var equipped: Array[TrickDefinition] = []
	if ids.size() != DuelCatalog.STARTING_TRICKS.size() or ids[DuelCatalog.RELOAD_SLOT] != DuelCatalog.STARTING_TRICKS[DuelCatalog.RELOAD_SLOT].get_id():
		return []
	var catalogue := DuelCatalog.all_tricks()
	for id in ids:
		var index := catalogue.find_custom(func(t: TrickDefinition) -> bool: return t.get_id() == id)
		if index < 0 or id not in career.unlocked_trick_ids or catalogue[index] in equipped:
			return []
		equipped.append(catalogue[index])
	return equipped
