class_name TrinketInventory
extends VBoxContainer

const CARD := preload("uid://cyvd8ax3m0ms5")  # res://trinkets/trinket_card.tscn
var run: RunData

func display(data: RunData) -> void:
	run = data
	for id in run.owned_trinkets:
		var card := CARD.instantiate() as TrinketCard
		%Items.add_child(card)
		card.pressed.connect(toggle.bind(id))
	%Empty.visible = run.owned_trinkets.is_empty()
	refresh()

func refresh() -> void:
	%Slot.clear()
	for i in run.max_trinket:
		var title := "Empty"
		if i < run.equipped_trinkets.size():
			title = TrinketManager.ITEMS[run.equipped_trinkets[i]].title
		%Slot.add_item("Slot %d · %s" % [i + 1, title])
		%Slot.set_item_disabled(i, i > run.equipped_trinkets.size())
	if run.max_trinket > 0:
		%Slot.select(mini(run.equipped_trinkets.size(), run.max_trinket - 1))
	for i in run.owned_trinkets.size():
		var id := run.owned_trinkets[i]
		var item := TrinketManager.ITEMS[id]
		var action := "Unequip" if id in run.equipped_trinkets else "Equip"
		(%Items.get_child(i) as TrinketCard).display(item, "%s · %s" % [action, item.title])

func toggle(id: StringName) -> void:
	if is_inside_tree() and TrinketManager.equip(run, id, %Slot.selected):
		refresh()
