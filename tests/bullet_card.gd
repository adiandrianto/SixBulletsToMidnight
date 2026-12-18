extends Node
## BulletCard behaves like a button (clicks, disabled, focus, keyboard, toggle,
## UI sound) and colours its frame and rarity badge by rarity.

const SCENE := preload("uid://c8pndexpqy8y1")  # res://prefabs/bullet_card.tscn
var checks := 0
var failures := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + why)

func _ready() -> void:
	run.call_deferred()

func click(card: Control) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = card.get_global_rect().get_center()
		e.global_position = e.position
		get_viewport().push_input(e, true)

func bullet_of(rarity: int) -> BulletDefinition:
	for b in DuelCatalog.BULLETS:
		if b.rarity == rarity:
			return b
	return null

func run() -> void:
	get_window().size = Vector2i(480, 270)
	var card := SCENE.instantiate() as BulletCard
	card.position = Vector2(10, 10)
	card.size = Vector2(220, 96)
	add_child(card)
	var bullet := bullet_of(BulletDefinition.Rarity.UNCOMMON)
	card.setup(bullet)
	card.set_action("BUY", "7F")
	await get_tree().process_frame

	check(card.get_node("%NameLabel").text == bullet.title.trim_suffix(" Round"), "Name shown")
	check(card.get_node("%RarityLabel").text == "UNCOMMON", "Rarity label shown")
	check(card.get_node("%Icon").texture == BulletPresentation.side_art(bullet), "Category icon shown")
	check(card.get_node("%ActionLabel").text == "BUY" and card.get_node("%PriceLabel").text == "7F", "Action bar shows BUY and price")
	check(card.text.begins_with(bullet.title) and bullet.description in card.tooltip_text, "Summary text and tooltip")

	# Rarity colours: frame border and badge background differ per rarity.
	var colors := {}
	for rarity in [0, 1, 2]:
		card.setup(bullet_of(rarity))
		var frame := card.get_theme_stylebox(&"panel") as StyleBoxFlat
		var badge := (card.get_node("%RarityBadge") as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
		var expected := card.get_theme_color(BulletDefinition.Rarity.keys()[rarity].to_lower(), &"Bullet")
		check(frame.border_color == expected and badge.bg_color == expected, "Rarity %d: frame and badge use the rarity colour" % rarity)
		colors[frame.border_color] = true
	check(colors.size() == 3, "Three rarities, three different colours")
	card.setup(bullet)

	# Clicks.
	var presses := [0]
	card.pressed.connect(func() -> void: presses[0] += 1)
	click(card)
	check(presses[0] == 1, "Clicking the card emits pressed")
	card.disabled = true
	click(card)
	check(presses[0] == 1 and card.modulate != Color.WHITE, "A disabled card ignores clicks and looks dimmed")
	card.disabled = false
	card.interactive = false
	click(card)
	check(presses[0] == 1 and card.modulate == Color.WHITE, "A display-only card ignores clicks at full colour")
	card.interactive = true

	# Sound choice set on the card reaches the clickable layer.
	card.set_meta(&"sfx", &"")
	click(card)
	check(card.get_node("%HitArea").get_meta(&"sfx", &"x") == &"", "set_meta(\"sfx\") on the card applies to its clicks")

	# Focus and keyboard.
	card.grab_focus()
	await get_tree().process_frame
	check(card.get_node("%HitArea").has_focus(), "grab_focus() on the card focuses its clickable layer")
	var before: int = presses[0]
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	get_viewport().push_input(accept)
	accept = accept.duplicate()
	accept.pressed = false
	get_viewport().push_input(accept)
	await get_tree().process_frame
	check(presses[0] == before + 1, "Enter / controller accept presses the focused card")

	# Toggle (hideout loadout).
	card.toggle_mode = true
	card.set_pressed_no_signal(true)
	check(card.button_pressed and presses[0] == before + 1, "Toggle cards can be set pressed without a signal")

	var chamber := preload("res://prefabs/bullet_prefab.tscn").instantiate()
	var reserve := preload("res://prefabs/reserve_prefab.tscn").instantiate() as Reserve
	add_child(chamber)
	add_child(reserve)
	var art := chamber.get_node("BulletArt") as Bullet
	for round_def: BulletDefinition in [preload("res://data/bullets/phantom.tres"), preload("res://data/bullets/loaded.tres")]:
		var phantom := round_def.effect == BulletDefinition.Effect.COPY
		var top := preload("res://assets/bullets_topdown/phantom_topdown.png") if phantom else preload("res://assets/bullets_topdown/loaded_topdown.png")
		var side := preload("res://assets/bullets_side/bullet_phantom_side.png") if phantom else preload("res://assets/bullets_side/bullet_loaded_side.png")
		art.setup(round_def)
		card.setup(round_def)
		reserve.setup(round_def)
		check(art.texture == top and not art.amount_label.visible, round_def.title + " chamber art")
		check(card.get_node("%Icon").texture == side and reserve.texture_normal == side, round_def.title + " card and reserve art")
		var shot := ShotRecord.new()
		shot.bullet_id = round_def.id
		shot.category = BulletDefinition.Category.ATTACK if phantom else round_def.category
		check(Bullet.shot_art(shot) == top, round_def.title + " keeps its icon after firing")

	# The real screens use the card.
	var reward_card := preload("uid://c0yipxck6fuwt").instantiate()  # res://run/rewards/bullet_reward_card.tscn
	check(reward_card is BulletRewardCard, "Reward card scene loads")
	reward_card.free()
	print("Bullet card: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
