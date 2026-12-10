extends HideoutModule

var campaign: CampaignManager
var inspected: RevolverData
@onready var picker: OptionButton = %Picker
@onready var details: RichTextLabel = %Details
@onready var equip: Button = %Equip

func _ready() -> void:
	picker.item_selected.connect(inspect)
	equip.pressed.connect(equip_selected)

func display(manager: CampaignManager, loadout: StartingLoadout) -> void:
	campaign = manager
	if not inspected:
		inspected = loadout.revolver
	picker.clear()
	for revolver in DuelCatalog.REVOLVERS:
		var suffix := ""
		if revolver == loadout.revolver:
			suffix = " (equipped)"
		elif revolver.id not in campaign.data.profile.unlocked_revolver_ids:
			suffix = " (locked)"
		picker.add_item(revolver.display_name + suffix)
	picker.select(DuelCatalog.REVOLVERS.find(inspected))
	show_details(loadout.revolver)

func inspect(index: int) -> void:
	inspected = DuelCatalog.REVOLVERS[index]
	show_details(DuelCatalog.revolver_for_id(campaign.data.campaign.starting_loadout["revolver"][0]))

func show_details(equipped: RevolverData) -> void:
	var base := DuelCatalog.DEFAULT_REVOLVER
	var r := inspected
	%Contents.text = r.display_name
	%Artwork.texture = r.icon
	var chambers := PackedStringArray()
	for i in r.chamber_count:
		var number := str(i + 1)
		chambers.append("[color=#ffd991][b]%s*[/b][/color]" % number if i in r.golden_indices else number)
	var passive := "No passive"
	if r.free_trick_each_turn:
		passive = "[color=#a3e2b9]+ First %s each turn costs 0 TP[/color]" % r.free_trick_each_turn.title
	details.text = "%s\n%s chambers   %s\n* Golden Chamber   %s\n%s   |   %s\n%s\n%s" % [
		r.description, r.chamber_count, "   ".join(chambers),
		stat("%sx" % r.golden_multiplier, r.golden_multiplier - base.golden_multiplier),
		stat("%d max TP" % r.max_tp, r.max_tp - base.max_tp),
		stat("%d reserve" % r.reserve_capacity, r.reserve_capacity - base.reserve_capacity),
		passive, campaign.collection.requirement_text(Collection.Kind.REVOLVER, String(r.id))]
	var unlocked := r.id in campaign.data.profile.unlocked_revolver_ids
	equip.disabled = r == equipped or not unlocked
	equip.text = "Equipped" if r == equipped else ("Equip" if unlocked else "Locked")

func stat(label: String, difference: float) -> String:
	if is_zero_approx(difference):
		return label
	return "[color=%s]%s (%+d)[/color]" % ["#a3e2b9" if difference > 0 else "#ffac99", label, difference]

func equip_selected() -> void:
	var problem := campaign.equip_revolver(inspected.id)
	if not problem.is_empty():
		details.append_text("\n" + problem)
