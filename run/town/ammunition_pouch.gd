class_name AmmunitionPouch
extends PanelContainer

func display(pouch: Array[BulletDefinition]) -> void:
	%Total.text = "Master pouch  ·  %d rounds" % pouch.size()
	var counts: Dictionary[BulletDefinition, int] = {}
	for bullet in pouch:
		counts[bullet] = counts.get(bullet, 0) + 1
	for child in %Rounds.get_children():
		%Rounds.remove_child(child)
		child.queue_free()
	for bullet: BulletDefinition in counts:
		var card := preload("uid://c8pndexpqy8y1").instantiate() as BulletCard  # res://prefabs/bullet_card.tscn
		card.interactive = false
		%Rounds.add_child(card)
		card.setup(bullet)
		card.set_context("%d owned" % counts[bullet])
		card.set_action("OWNED", "×%d" % counts[bullet])
