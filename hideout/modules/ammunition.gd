extends HideoutModule

const CARD := preload("uid://c0yipxck6fuwt")  # res://run/rewards/bullet_reward_card.tscn

var campaign: CampaignManager
var defaults := StartingPouch.default_ids()
var draft := PackedStringArray()
var selected := 0
var cards: Dictionary[BulletDefinition, BulletRewardCard] = {}

func _ready() -> void:
	for i in defaults.size():
		var slot := Button.new()
		slot.toggle_mode = true
		slot.expand_icon = true
		slot.custom_minimum_size = Vector2(39, 20)
		slot.add_theme_font_size_override("font_size", 13)
		slot.pressed.connect(select_slot.bind(i))
		%Slots.add_child(slot)
	for bullet in DuelCatalog.BULLETS:
		var card := CARD.instantiate() as BulletRewardCard
		%Choices.add_child(card)
		card.display(bullet)
		card.toggle_mode = true
		card.pressed.connect(replace_slot.bind(bullet))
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
		%Details.text = error

func refresh() -> void:
	var selection := campaign.validate_pouch(draft)
	var rank := campaign.current_rank()
	%Limits.text = "Replacements %d/%d    Budget %d/%d" % [
		selection.replacements, rank.pouch_replacements if rank else 0,
		selection.cost, rank.pouch_budget if rank else 0]
	for i in draft.size():
		var bullet := DuelCatalog.bullet_by_id(draft[i])
		var slot: Button = %Slots.get_child(i)
		var modified := draft[i] != defaults[i]
		slot.icon = Bullet.CATEGORY_ART.get(bullet.category)
		slot.text = "%d%s" % [i + 1, "*" if modified else ""]
		slot.tooltip_text = Bullet.describe(bullet)
		slot.self_modulate = Color.WHEAT if modified else Color.WHITE
		slot.set_pressed_no_signal(i == selected)
	%Details.text = "Slot %d   /   %s" % [selected + 1, DuelCatalog.bullet_by_id(draft[selected]).title]
	for bullet in cards:
		var id := str(bullet.id)
		var card := cards[bullet]
		card.visible = id == defaults[selected] or (bullet.starting_loadout_eligible and not bullet.requires_redesign and id in campaign.data.profile.unlocked_ammunition_ids)
		if card.visible:
			var reason := campaign.validate_pouch(candidate(bullet)).problem
			var equipped := id == draft[selected]
			card.set_pressed_no_signal(equipped)
			card.set_context("Cost %d · Max %d%s" % [bullet.replacement_cost(), StartingPouch.copy_limit(bullet), " · Equipped" if equipped else ""])
			card.set_action("EQUIPPED" if equipped else "EQUIP", "Cost %d" % bullet.replacement_cost())
			card.disabled = equipped or not reason.is_empty()
			card.tooltip_text = card.text if reason.is_empty() else card.text + "\n" + reason
	%Save.disabled = draft == saved_ids() or not selection.problem.is_empty()
	%Restore.disabled = draft == defaults
