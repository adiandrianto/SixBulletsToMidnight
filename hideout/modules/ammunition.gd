extends HideoutModule

## The starting pouch on its shelf. Pick a cartridge, then what replaces it.
const SLOT := preload("res://hideout/pouch_slot.tscn")
const CHOICE := preload("res://hideout/round_choice.tscn")

var campaign: CampaignManager
var defaults := StartingPouch.default_ids()
var draft := PackedStringArray()
var selected := 0
var cards: Dictionary[BulletDefinition, RoundChoice] = {}


func _ready() -> void:
	for i in defaults.size():
		var slot := SLOT.instantiate() as PouchSlot
		slot.pressed.connect(select_slot.bind(i))
		%Slots.add_child(slot)
	for bullet in DuelCatalog.BULLETS:
		var card := CHOICE.instantiate() as RoundChoice
		%Choices.add_child(card)
		card.show_round(bullet)
		card.pressed.connect(replace_slot.bind(bullet))
		card.mouse_entered.connect(show_hint.bind(bullet))
		card.focus_entered.connect(show_hint.bind(bullet))
		cards[bullet] = card
	%Save.pressed.connect(save)
	%Restore.pressed.connect(restore)


func display(manager: CampaignManager, _loadout: StartingLoadout) -> void:
	campaign = manager
	if draft.is_empty():
		draft = saved_ids().duplicate()
		if not campaign.validate_pouch(draft).problem.is_empty():
			draft = defaults.duplicate()
	refresh()


func saved_ids() -> PackedStringArray:
	return campaign.data.campaign.starting_loadout.get("pouch", defaults)


func select_slot(index: int) -> void:
	selected = index
	refresh()


func candidate(bullet: BulletDefinition) -> PackedStringArray:
	var ids := draft.duplicate()
	ids[selected] = str(bullet.id)
	return ids


func replace_slot(bullet: BulletDefinition) -> void:
	var ids := candidate(bullet)
	if campaign.validate_pouch(ids).problem.is_empty():
		draft = ids
	refresh()


func restore() -> void:
	draft = defaults.duplicate()
	refresh()


func save() -> void:
	var error := campaign.save_pouch(draft)
	if not error.is_empty():
		%Hint.text = error


## What the round does, or why it cannot be packed right now.
func show_hint(bullet: BulletDefinition) -> void:
	var reason := campaign.validate_pouch(candidate(bullet)).problem
	%Hint.text = bullet.description if reason.is_empty() or str(bullet.id) == draft[selected] else reason


func refresh() -> void:
	var selection := campaign.validate_pouch(draft)
	var rank := campaign.current_rank()
	var swaps := rank.pouch_replacements if rank else 0
	%Limits.text = "Swaps %d/%d    Budget %d/%d" % [selection.replacements, swaps, selection.cost, rank.pouch_budget if rank else 0]
	%Hint.text = "Pick a round for this slot."
	if swaps == 0:
		var next := campaign.next_rank()
		%Hint.text = "Reach %s (%d XP) to swap rounds." % [next.display_name, next.xp_threshold] if next else ""
	for i in draft.size():
		var bullet := DuelCatalog.bullet_by_id(draft[i])
		var slot: PouchSlot = %Slots.get_child(i)
		slot.show_round(bullet, draft[i] != defaults[i], i == selected)
		slot.tooltip_text = "Slot %d%s\n%s" % [i + 1, " (swapped)" if slot.modified else "", Bullet.describe(bullet)]
	%Details.text = "Slot %d   /   %s" % [selected + 1, DuelCatalog.bullet_by_id(draft[selected]).title]
	for bullet in cards:
		var id := str(bullet.id)
		var card := cards[bullet]
		card.visible = id in [defaults[selected], draft[selected]] or (bullet.starting_loadout_eligible and not Collection.retired(bullet) and id in campaign.data.profile.unlocked_ammunition_ids)
		if card.visible:
			card.show_state(id == draft[selected], campaign.validate_pouch(candidate(bullet)).problem)
	%Save.disabled = draft == saved_ids() or not selection.problem.is_empty()
	%Restore.disabled = draft == defaults
