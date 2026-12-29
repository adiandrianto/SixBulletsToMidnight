extends HideoutModule

## The revolvers hang on the wall. The panel compares the chosen one with the
## default revolver.
const PEG := preload("res://hideout/revolver_peg.tscn")
const BETTER := Color("58bba7")
const WORSE := Color("e0705f")

var campaign: CampaignManager
var inspected: RevolverData
var pegs: Array[RevolverPeg] = []
@onready var equip: Button = %Equip


func _ready() -> void:
	equip.pressed.connect(equip_selected)
	for i in DuelCatalog.REVOLVERS.size():
		var peg := PEG.instantiate() as RevolverPeg
		%Wall.add_child(peg)
		peg.pressed.connect(inspect.bind(i))
		pegs.append(peg)


func display(manager: CampaignManager, loadout: StartingLoadout) -> void:
	campaign = manager
	if not inspected:
		inspected = loadout.revolver
	show_details(loadout.revolver)


func inspect(index: int) -> void:
	inspected = DuelCatalog.REVOLVERS[index]
	show_details(DuelCatalog.revolver_for_id(campaign.data.campaign.starting_loadout["revolver"][0]))


func is_unlocked(revolver: RevolverData) -> bool:
	return revolver.id in campaign.data.profile.unlocked_revolver_ids


func show_details(equipped: RevolverData) -> void:
	for i in pegs.size():
		var revolver := DuelCatalog.REVOLVERS[i]
		pegs[i].show_revolver(revolver, is_unlocked(revolver), revolver == equipped, revolver == inspected)
	var base := DuelCatalog.DEFAULT_REVOLVER
	var r := inspected
	%Contents.text = r.display_name
	%Details.text = r.description
	%Perk.visible = r.free_trick_each_turn != null
	if r.free_trick_each_turn:
		%Perk.text = "First %s each turn costs 0 TP." % r.free_trick_each_turn.title
	var unlocked := is_unlocked(r)
	%Requirement.visible = not unlocked
	%Requirement.text = campaign.collection.requirement_text(Collection.Kind.REVOLVER, String(r.id))
	var golden := PackedStringArray()
	for index in r.golden_indices:
		golden.append("#%d" % (index + 1))
	set_stat(%Chambers, "Chambers", str(r.chamber_count), r.chamber_count - base.chamber_count)
	set_stat(%Golden, "Golden " + ", ".join(golden), plain(r.golden_multiplier) + "x", r.golden_multiplier - base.golden_multiplier)
	set_stat(%MaxTP, "Max TP", str(r.max_tp), r.max_tp - base.max_tp)
	set_stat(%Reserve, "Reserve", str(r.reserve_capacity), r.reserve_capacity - base.reserve_capacity)
	equip.disabled = r == equipped or not unlocked
	equip.text = "Equipped" if r == equipped else ("Equip" if unlocked else "Locked")


## "2" rather than "2.0", but "1.5" stays.
static func plain(value: float) -> String:
	return ("%.2f" % value).rstrip("0").rstrip(".")


## A large figure, coloured when it differs from the default revolver.
func set_stat(column: VBoxContainer, caption: String, value: String, difference: float) -> void:
	var figure: Label = column.get_node("Figure")
	var note: Label = column.get_node("Caption")
	figure.remove_theme_color_override("font_color")
	figure.text = value
	note.text = caption
	if not is_zero_approx(difference):
		note.text += " (%s%s)" % ["+" if difference > 0 else "", plain(difference)]
		figure.add_theme_color_override("font_color", BETTER if difference > 0 else WORSE)


func equip_selected() -> void:
	var problem := campaign.equip_revolver(inspected.id)
	if not problem.is_empty():
		%Requirement.show()
		%Requirement.text = problem
