class_name EnemyIntentRow
extends HBoxContainer

const DISPLAY := preload("uid://1vjhlmkltv5e")  # res://ui/enemy_intent_display.tscn
@export var style: EnemyIntentStyle = EnemyIntentStyle.new()
var duel: Duel
var items: Dictionary[StringName, EnemyIntentDisplay] = {}
# -1 follows the duel focus; otherwise always describes this roster index.
@export var enemy_index := -1
@export var show_action_names := false

func bind_duel(value: Duel) -> void:
	if duel != null:
		duel.changed.disconnect(refresh)
		duel.damage_resolved.disconnect(on_damage)
		duel.enemy_action_resolved.disconnect(on_execution)
	duel = value
	duel.changed.connect(refresh)
	duel.damage_resolved.connect(on_damage)
	duel.enemy_action_resolved.connect(on_execution)
	refresh()

func refresh() -> void:
	if duel == null:
		return
	var subject := duel.enemy
	if enemy_index >= 0:
		subject = duel.enemies[enemy_index].definition if enemy_index < duel.enemies.size() else null
	var entries: Array[EnemyIntentData] = []
	if enemy_index < 0:
		entries = EnemyIntentData.from_duel(duel)
	elif subject and duel.enemies[enemy_index].alive:
		# Dead enemies cannot act, so their intent is cleared.
		entries = duel.describe_enemy(enemy_index)
	var keep: Array[StringName] = []
	for entry in entries:
		keep.append(entry.key)
		if not items.has(entry.key):
			var display := DISPLAY.instantiate() as EnemyIntentDisplay
			display.style = style
			add_child(display)
			if show_action_names:
				display.icon.custom_minimum_size = Vector2(15, 15)
				display.value.add_theme_font_size_override("font_size", 10)
				display.value.add_theme_color_override("font_color", Color("fff0d4"))
			items[entry.key] = display
		items[entry.key].display(entry)
		# Keep stacked effects clear of the enemy health panel.
		items[entry.key].action.visible = show_action_names and entries.size() == 1
	for key in items.keys():
		if key not in keep:
			var display := items[key]
			remove_child(display)
			display.queue_free()
			items.erase(key)

func on_damage(_player: bool, _absorbed: int, _loss: int) -> void:
	refresh()

func on_execution(_action: int, _amount: int, _hits: int) -> void:
	if enemy_index >= 0 and duel.acting_index != enemy_index:
		return
	refresh()
	if items.has(&"primary"):
		items[&"primary"].pulse(true)
