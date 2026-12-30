extends Node
## Engraving for money at the Gunsmith.
## godot --headless --path . res://tests/gunsmith_engraving.tscn

var checks := 0
var failures := 0
var fixture := CampaignFixture.new()

func _ready() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + what)

func run() -> void:
	var game := fixture.game()
	add_child(game)
	await get_tree().process_frame
	var runs: RunManager = game.get_node("RunManager")
	check(runs.new_campaign(true) == OK, "Campaign starts")
	var data := runs.data
	var price := runs.economy.engraving_price
	check(price == 450, "An engraving costs $450")
	var town := runs.current as TownHub
	town.select_service(TownHub.Service.GUNSMITH)
	var shop := town.services.get_child(0) as Gunsmith
	var slot := data.engravable_slots()[0]
	var amount := data.pouch[slot].amount
	data.money = price - 1
	check(not runs.try_buy_engraving(slot, shop) and data.money == price - 1 and data.pouch[slot].amount == amount, "Too poor: nothing happens")
	data.money = price * 3
	shop.refresh()
	# Through the screen, as a player does it.
	check(not shop.engrave.disabled and shop.engrave.text.is_empty() and shop.engraving_tag.text == "$%d" % data.economy.engraving_price, "The service shows its price")
	shop.engrave.mouse_entered.emit()
	check(shop.get_node("%Trinkets").is_ancestor_of(shop.engrave) and shop.engrave.icon != null, "Engraving icon shares the trinket shelf")
	check(shop.get_node("%DetailArt").texture == shop.engrave.icon and "$" not in shop.engrave.tooltip_text, "Engraving preview leaves price on tag")
	shop.engrave.pressed.emit()
	check(shop.bench.visible and shop.bench.confirm.disabled, "The bench opens with nothing chosen")
	var shown := shop.bench.get_node("%Cards").get_child_count()
	check(shown > 0 and shown < data.engravable_slots().size(), "Same rounds share one card")
	(shop.bench.get_node("%Cards").get_child(0) as Button).pressed.emit()
	check(shop.bench.chosen == slot and not shop.bench.confirm.disabled, "Picking a round readies the button")
	shop.bench.confirm.pressed.emit()
	check(data.money == price * 2 and data.pouch[slot].amount == amount + 1 and RunData.engraving(data.pouch[slot]) == 1, "Paid once, +1 once")
	check(shop.bench.chosen == -1 and shop.bench.confirm.disabled and "engraved" in shop.bench.get_node("%Status").text, "Said so, and needs a new pick")
	shop.bench.confirm.pressed.emit()
	check(data.money == price * 2, "No accidental second purchase")
	check(shop.bench.get_node("%Cards").get_child_count() == shown + 1, "The engraved copy has its own card")
	check(runs.try_buy_engraving(slot, shop) and not runs.try_buy_engraving(slot, shop) and data.money == price, "A round stops at +2")
	var focus := DuelCatalog.BULLETS.filter(func(b): return b.category == BulletDefinition.Category.FOCUS).front() as BulletDefinition
	data.pouch.append(focus)
	check(not runs.try_buy_engraving(data.pouch.size()-1, shop) and data.money == price, "Focus cannot be engraved")
	data.pouch.pop_back()
	shop.bench.closed.emit()
	check(not shop.bench.visible and shop.get_node("MarginContainer").visible, "Back to the shelf")
	# The paid round stays packed when a plain copy can wait in town instead.
	var bullet := data.pouch[slot]
	var twin := -1
	for i in data.pouch.size():
		if i != slot and data.pouch[i].id == bullet.id:
			twin = i
	check(twin >= 0, "Setup: a plain copy exists")
	data.set_packed_quantity(bullet, 1)
	check(bullet in data.loadout_rounds() and bullet not in data.loadout_rounds(true), "The engraved copy is packed first")
	check(data.loadout_rounds().size() + data.loadout_rounds(true).size() == data.pouch.size(), "No round lost")
	data.held_back.clear()
	# Not from another screen.
	town.select_service(TownHub.Service.BOARD)
	await get_tree().process_frame
	check(not runs.try_buy_engraving(data.engravable_slots()[0], shop), "Only while the Gunsmith is open")
	# Kept in the campaign save.
	var copy := RunData.new()
	copy.pouch.assign(data.pouch.map(func(b: BulletDefinition) -> BulletDefinition: return DuelCatalog.bullet_by_id(str(b.id))))
	copy.restore_engravings(data.engraving_levels())
	check(RunData.engraving(copy.pouch[slot]) == 2 and copy.pouch[slot].amount == amount + 2, "Saved with the pouch")
	game.queue_free()
	await get_tree().process_frame
	fixture.clean()
	print("Gunsmith engraving: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
