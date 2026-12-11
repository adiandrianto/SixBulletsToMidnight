extends Node
## Fan the Hammer, Wild Card, Steady Hand and Speed Loader: rules, previews,
## combat-screen display and the Mulligan save migration.
## Runs as a scene (tests/new_tricks.tscn) so autoloads exist.

const STANDARD := preload("uid://cp2yt4niei8so")  # res://data/bullets/attack.tres
const GUARD := preload("uid://dgpjgsuru7s6h")  # res://data/bullets/guard.tres
const RECOVERY := preload("uid://dmkn6jutc5r02")  # res://data/bullets/recovery.tres
const DRIFTER := preload("uid://dyj3bjf1q5m24")  # res://data/enemies/chapter 1/drifter.tres
var checks := 0
var failures := 0
var duel: Duel

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + why)

func _ready() -> void:
	run.call_deferred()

## A duel in preparation with the given chambers (from 0), all new Tricks and full TP.
func fresh(rounds: Array) -> void:
	if duel:
		duel.free()
	duel = Duel.new()
	duel.max_trick = 8
	duel.tricks = DuelCatalog.all_tricks()
	duel.pouch = DuelCatalog.starting_pouch()
	duel.start(DRIFTER, 40, 5)
	duel.enemy_hp = 200
	duel.tp = duel.max_tp
	var debug := DuelDebugPanel.new()
	for i in rounds.size():
		debug.set_slot(duel.ammo, i, rounds[i])
	# These tests set up exact volleys; Drifter's preparation jam is separate.
	for chamber in duel.ammo.chambers:
		chamber.jammed = false

func use(trick: TrickDefinition, chamber := -1) -> bool:
	if not duel.can_use(trick):
		return false
	duel.use_skill(trick)
	if chamber >= 0:
		if not duel.valid_target(false, chamber):
			duel.cancel_target()
			return false
		duel.target(false, chamber)
	return duel.state == Duel.State.PLAYER_PREPARATION

## Spins (from start, or as Steady Hand/random decides) and resolves the volley.
func fire(start := -1) -> Array[ShotRecord]:
	if start >= 0:
		duel.debug_next_chamber = start
	duel.spin()
	duel.begin_shot_sequence()
	while not duel.pending_chambers.is_empty():
		duel.fire_next_shot()
	var shots: Array[ShotRecord] = []
	shots.assign(duel.combos.recent)
	return shots

func run() -> void:
	# --- Fan the Hammer ---
	fresh([GUARD, GUARD, GUARD, STANDARD, STANDARD, STANDARD])
	var tp := duel.tp
	check(use(DuelCatalog.FAN_THE_HAMMER) and duel.tp == tp - 2, "Fan the Hammer costs 2 TP")
	check(duel.shots_this_turn() == 4 and duel.preview_sequence(0).chambers.size() == 4, "Fan the Hammer: 4 shots, and previews show 4")
	check(not duel.can_use(DuelCatalog.FAN_THE_HAMMER), "Fan the Hammer once per turn")
	var shots := fire(0)
	check(shots.size() == 4 and shots[3].bullet_id == STANDARD.id, "The volley fires a 4th chamber")
	var block_after_volley := duel.block
	var hp_before := duel.hp
	var attack: int = duel.focus.base_amount() * duel.focus.hit_count() if duel.focus.action() == EnemyDefinition.Action.ATTACK else 0
	duel.finish_shot_sequence()
	check(block_after_volley > 0 and duel.block == 0 and duel.hp == hp_before - attack, "Fan the Hammer discards volley block (%d); the enemy deals %d damage" % [block_after_volley, attack])
	check(duel.shots_this_turn() == 3 and not duel.fan_the_hammer, "Next turn is back to 3 shots")

	# --- Wild Card ---
	fresh([RECOVERY, STANDARD, GUARD])
	check(DuelCatalog.WILD_CARD.cost == 1, "Wild Card costs 1 TP")
	var field_dressing: ComboDefinition = preload("uid://b7aknbx6rrnlh")  # res://data/combos/RR.tres
	check(not duel.preview_sequence(0).combo_chances.has(field_dressing), "R, A: no Field Dressing before Wild Card")
	duel.ammo.eject(5)
	check(not use(DuelCatalog.WILD_CARD, 5) and duel.state == Duel.State.PLAYER_PREPARATION, "Wild Card cannot target an empty chamber")
	tp = duel.tp
	check(use(DuelCatalog.WILD_CARD, 1) and duel.ammo.chambers[1].bullet.wild_card and duel.tp == tp - 1, "Wild Card marks the Standard round for 1 TP")
	check(duel.preview_sequence(0).combo_chances.has(field_dressing), "Preview: R, Wild completes Field Dressing")
	var enemy_before := duel.enemy_hp
	shots = fire(0)
	check(shots[1].category == BulletDefinition.Category.WILD and shots[1].combo == field_dressing, "Fired as Wild: Field Dressing triggers")
	check(enemy_before - duel.enemy_hp >= STANDARD.amount, "The round keeps its own effect (damage)")
	check(duel.combos.recent[1] and not duel.ammo.discard.any(func(r: RoundInstance) -> bool: return r.wild_card), "Wild Card clears once fired")

	# --- Steady Hand ---
	fresh([STANDARD, STANDARD, STANDARD, GUARD, GUARD, GUARD])
	tp = duel.tp
	check(DuelCatalog.STEADY_HAND.cost == 4 and use(DuelCatalog.STEADY_HAND, 3) and duel.tp == tp - 4 and duel.steady_start == 3, "Steady Hand costs 4 TP and picks chamber #4")
	check(not duel.can_use(DuelCatalog.STEADY_HAND), "Steady Hand once per fight")
	duel.spin()
	check(duel.selected == 3 and duel.steady_start == -1, "The spin starts at the chosen chamber")
	duel.begin_shot_sequence()
	check(Array(duel.pending_chambers) == [3, 4, 5], "Volley fires #4, #5, #6")
	var steady_screen := duel.steady_hand_used
	duel.reset_encounter()
	check(steady_screen and not duel.steady_hand_used, "Steady Hand is available again next fight")

	# --- Speed Loader ---
	fresh([STANDARD, STANDARD, STANDARD])
	tp = duel.tp
	var hand_before := duel.ammo.hand.duplicate()
	check(use(DuelCatalog.SPEED_LOADER) and duel.tp == tp - 1 and duel.ammo.hand != hand_before, "Speed Loader redraws the reserve for 1 TP")
	check(duel.free_quick_load and duel.trick_cost(DuelCatalog.STARTING_TRICKS[2]) == 0, "Next Quick Load costs 0 TP")
	duel.use_skill(DuelCatalog.STARTING_TRICKS[2])
	var slot := duel.ammo.hand.find_custom(func(r: RoundInstance) -> bool: return r != null)
	duel.target(true, slot)
	duel.target(false, 0)
	check(duel.tp == tp - 1 and not duel.free_quick_load, "The free Quick Load is spent once")
	check(duel.trick_cost(DuelCatalog.STARTING_TRICKS[2]) == DuelCatalog.STARTING_TRICKS[2].cost, "Quick Load costs TP again afterwards")

	# --- Combat screen ---
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.configure_group([DRIFTER] as Array[EnemyDefinition], 40, 40, DuelCatalog.starting_pouch(), 6)
	add_child(screen)
	await get_tree().process_frame
	screen.turn_sequence_id += 1
	if screen.duel.state == Duel.State.TURN_START:
		screen.duel.prepare_turn()
	var d := screen.duel
	d.max_trick = 8
	d.tricks = DuelCatalog.all_tricks()
	d.tp = d.max_tp
	d.use_skill(DuelCatalog.FAN_THE_HAMMER)
	await get_tree().process_frame
	var hud_tiles := screen.find_children("Shot*", "", true, false).filter(func(n: Node) -> bool: return n is Control and n.visible and n.get_parent().name == "Slots")
	check(screen.get_node("%Fire").text.ends_with("×4") and hud_tiles.size() == 4, "Fire button ×4 and four volley tiles shown")
	d.tp = d.max_tp
	d.use_skill(DuelCatalog.STEADY_HAND)
	d.target(false, 2)
	d.tp = d.max_tp
	d.use_skill(DuelCatalog.WILD_CARD)
	for i in d.ammo.chambers.size():
		if d.valid_target(false, i):
			d.target(false, i)
			break
	await get_tree().process_frame
	var marked: String = screen.chambers[2].get_node("SlotLabel").text
	check("►" in marked and "Steady Hand" in screen.chambers[2].tooltip_text, "Steady Hand chamber shows ► and a tooltip")
	var wild_shown := false
	for i in d.ammo.chambers.size():
		if d.ammo.chambers[i].bullet and d.ammo.chambers[i].bullet.wild_card:
			wild_shown = screen.chambers[i].get_node("BulletArt").modulate == CombatScreen.WILD_TINT and "Wild Card" in screen.chambers[i].tooltip_text
	check(wild_shown, "Wild Card round is tinted with a tooltip")
	screen.free()

	# --- Old saves: Mulligan becomes Speed Loader ---
	var fixture := CampaignFixture.new()
	var save := CampaignData.new()
	save.profile.unlocked_trick_ids = PackedStringArray(["switcheroo", "eject", "quick_load", "chamber_reroll", "mulligan"])
	save.campaign.starting_loadout["tricks"] = PackedStringArray(["mulligan", "eject", "quick_load", "chamber_reroll"])
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	SaveManager.new(fixture.path).save_campaign(save)
	var game := fixture.game()
	add_child(game)
	await get_tree().process_frame
	var data := (game.get_node("RunManager") as RunManager).campaign.data
	check("speed_loader" in data.profile.unlocked_trick_ids and "mulligan" not in data.profile.unlocked_trick_ids and PackedStringArray(data.campaign.starting_loadout["tricks"])[0] == "speed_loader", "Old saves: Mulligan unlock and loadout become Speed Loader")
	game.queue_free()
	await get_tree().process_frame
	fixture.clean()

	duel.free()
	print("New tricks: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
