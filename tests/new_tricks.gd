extends Node
## Fan the Hammer, Wild Chamber, Steady Hand and Speed Loader: rules, previews,
## combat-screen display and the Mulligan save migration.
## Runs as a scene (tests/new_tricks.tscn) so autoloads exist.

const STANDARD := preload("uid://cp2yt4niei8so")  # res://data/bullets/attack.tres
const QUICK_LOAD := preload("res://data/tricks/quick_load.tres")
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
	duel.max_trick = DuelCatalog.all_tricks().size()
	duel.tricks = DuelCatalog.all_tricks()
	duel.pouch = DuelCatalog.starting_pouch()
	duel.start(DRIFTER, 40, 5)
	duel.enemy_hp = 200
	duel.enemy_block = 0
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
	var luck := preload("res://data/tricks/luck_of_the_draw.tres")
	fresh([])
	check(luck in duel.tricks and luck.icon != null and luck.hovered_icon != null, "Luck is catalogued with both icons")
	var ammo := duel.ammo
	var reserve := ammo.hand.duplicate()
	ammo.eject(1)
	ammo.chambers[2].jammed = true
	var outgoing := ammo.chambers.map(func(c: Chamber): return c.bullet)
	var reloads: Array[int] = []
	duel.automatic_reload.connect(func(indices: Array[int]) -> void: reloads.assign(indices))
	duel.tp = 2
	check(not use(luck) and duel.tp == 2 and not ammo.chambers[1].bullet, "Luck needs 3 TP")
	duel.tp = 3
	check(use(luck) and duel.tp == 0 and reloads.size() == ammo.chambers.size(), "Luck immediately reloads the whole cylinder for 3 TP")
	for chamber in ammo.chambers:
		check(chamber.bullet != null and chamber.bullet not in outgoing, "Draw fresh rounds before recycling")
	check(ammo.hand == reserve and ammo.chambers[2].jammed, "Luck preserves reserve and jams")
	ammo.draw_pile.clear()
	ammo.discard.clear()
	duel.tp = 3
	check(not use(luck) and duel.tp == 3, "No draw available means no TP spent")
	ammo.eject(0)
	check(use(luck) and ammo.loaded_count() == ammo.chambers.size() and not ammo.can_draw(), "A short pouch recycles exactly the remaining rounds")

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

	# --- Wild Chamber ---
	fresh([RECOVERY, STANDARD, RECOVERY])
	check(DuelCatalog.WILD_CARD.cost == 2, "Wild Chamber costs 2 TP")
	var miracle_cure: ComboDefinition = preload("uid://d3e10j8yhsnxm")  # res://data/combos/RRR.tres
	check(not duel.preview_sequence(0).combo_chances.has(miracle_cure), "R, A: no Miracle Cure before Wild Chamber")
	duel.ammo.eject(5)
	check(not use(DuelCatalog.WILD_CARD, 5) and duel.state == Duel.State.PLAYER_PREPARATION, "Wild Chamber cannot target an empty chamber")
	tp = duel.tp
	check(use(DuelCatalog.WILD_CARD, 1) and duel.ammo.chambers[1].bullet.wild_card and duel.tp == tp - 2, "Wild Chamber marks the Standard round for 2 TP")
	check(duel.preview_sequence(0).combo_chances.has(miracle_cure), "Preview: R, Wild, R completes Miracle Cure")
	var enemy_before := duel.enemy_hp
	shots = fire(0)
	check(shots[1].category == BulletDefinition.Category.WILD and shots[2].combo == miracle_cure, "Fired as Wild: Miracle Cure triggers")
	check(enemy_before - duel.enemy_hp >= STANDARD.amount, "The Wild Round deals damage")
	check(duel.combos.recent[1] and not duel.ammo.discard.any(func(r: RoundInstance) -> bool: return r.wild_card), "Wild Chamber clears once fired")

	fresh([STANDARD, STANDARD, GUARD])
	var original := duel.ammo.chambers[2].bullet
	check(use(DuelCatalog.WILD_CARD, 2), "Convert Guard to Wild")
	var critical := preload("res://data/combos/AAA.tres")
	check(duel.preview_sequence(0).combo_chances.has(critical), "A A Wild previews Critical Shot")
	shots = fire(0)
	check(shots[2].combo == critical and shots[2].direct_damage == 3 and duel.block == 0, "Wild Guard fires for 3 damage and triggers Critical Shot")
	check(200 - duel.enemy_hp == shots[0].direct_damage + shots[1].direct_damage + 2 + 9, "Double Tap adds 2 and Critical Shot triples the Wild Round to 9")
	check(duel.ammo.discard.has(original) and original.definition == GUARD and not original.wild_card, "Discard retains the original Guard")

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

	# Reversal is repeatable, with one payment for each successful toggle.
	var reverse := preload("res://data/tricks/reverse_spin.tres")
	fresh([STANDARD, GUARD, GUARD, GUARD, STANDARD, STANDARD])
	duel.tp = 4
	check(use(reverse) and duel.tp == 2 and duel.reverse_spin, "Reverse costs two")
	check(duel.preview_sequence(0).chambers == [0, 5, 4], "Reverse wraps around chamber one")
	check(use(reverse) and duel.tp == 0 and not duel.reverse_spin, "Second activation restores clockwise")
	check(not use(reverse) and not duel.reverse_spin, "Insufficient TP leaves direction unchanged")
	duel.player_status.free_trick = true
	check(use(reverse) and duel.reverse_spin and not duel.player_status.free_trick, "Third activation can use a free Trick")
	duel.tp = 4
	check(use(DuelCatalog.STEADY_HAND, 0), "Steady Hand after reversal")
	duel.tp = 2
	check(use(DuelCatalog.FAN_THE_HAMMER), "Fan after reversal")
	check(duel.preview_sequence(0).chambers == [0, 5, 4, 3], "Four-shot reverse preview")
	shots = fire()
	check(shots.map(func(s: ShotRecord): return s.chamber_index) == [0, 5, 4, 3], "Reverse volley matches preview")
	check(shots[2].combo and shots[2].combo.id == &"AAA", "Critical Shot in reverse")
	duel.finish_shot_sequence()
	check(not duel.reverse_spin and duel.volley_chambers(0) == [0, 1, 2], "Direction resets next turn")
	fresh([STANDARD, STANDARD, GUARD])
	check(use(preload("res://data/tricks/eject.tres"), 0), "Eject chamber one")
	shots = fire(0)
	check(shots[1].combo and shots[1].combo.id == &"EA", "Eject sets up Breath Hold")

	# With a free Steady Hand, the expert can set up a reversed Critical Shot.
	fresh([STANDARD, GUARD, GUARD, GUARD, preload("res://data/bullets/attack++.tres"), STANDARD])
	duel.tricks = [DuelCatalog.STEADY_HAND, reverse]
	duel.player_status.free_trick = true
	check(use(DuelCatalog.STEADY_HAND, 0), "Free Steady Hand sets up a chosen start")
	var expert := PlaytestBot.new(PlaytestProfile.new(PlaytestProfile.Skill.EXPERT), 42)
	var action := expert.decide(PlaytestView.capture(duel))
	check(action.trick == reverse and use(reverse), "Expert selects Reverse Spin for a high-value finishing shot")
	shots = fire()
	check(shots[2].combo and shots[2].combo.id == &"AAA" and shots[2].direct_damage == 7, "Reversal places Deadeye last")
	expert.dispose()

	# --- Speed Loader ---
	fresh([STANDARD, STANDARD, STANDARD])
	tp = duel.tp
	var hand_before := duel.ammo.hand.duplicate()
	check(use(DuelCatalog.SPEED_LOADER) and duel.tp == tp - DuelCatalog.SPEED_LOADER.cost and duel.ammo.hand != hand_before, "Speed Loader redraws the reserve for its listed cost")
	check(duel.free_quick_load and duel.trick_cost(QUICK_LOAD) == 0, "Next Quick Load costs 0 TP")
	duel.use_skill(QUICK_LOAD)
	var slot := duel.ammo.hand.find_custom(func(r: RoundInstance) -> bool: return r != null)
	duel.target(true, slot)
	duel.target(false, 0)
	check(duel.tp == tp - DuelCatalog.SPEED_LOADER.cost and not duel.free_quick_load, "The free Quick Load is spent once")
	check(duel.trick_cost(QUICK_LOAD) == QUICK_LOAD.cost, "Quick Load costs TP again afterwards")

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
	d.max_trick = 5
	d.tricks = [QUICK_LOAD, DuelCatalog.WILD_CARD, DuelCatalog.FAN_THE_HAMMER, DuelCatalog.STEADY_HAND, reverse]
	await get_tree().process_frame
	check(screen.tricks.size() == 5 and screen.tricks[4].def == reverse, "Five Tricks on combat HUD")
	d.tp = d.max_tp
	d.use_skill(reverse)
	check(screen.fire.text.begins_with("REVERSE"), "Fire button reflects direction")
	d.use_skill(reverse)
	check(screen.fire.text.begins_with("SPIN"), "Second use restores fire button")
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
	check(d.steady_start == 2, "Steady Hand retains the selected starting chamber")
	var wild_shown := false
	for i in d.ammo.chambers.size():
		if d.ammo.chambers[i].bullet and d.ammo.chambers[i].bullet.wild_card:
			wild_shown = screen.chambers[i].get_node("BulletArt").modulate == CombatScreen.WILD_TINT
			var art := screen.chambers[i].get_node("BulletArt") as Bullet
			var marker := art.get_node("WildMarker") as BulletPresentation.WildMarker
			check(marker.visible and marker.size == art.size and marker.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Wild marker covers art without blocking input")
			check("WILD" in art.tooltip_text and "until fired" in art.tooltip_text and "3 damage" in art.tooltip_text, "Wild tooltip explains conversion")
			d.ammo.chambers[i].modifier = Chamber.Modifier.GOLDEN
			screen.refresh()
			check(marker.golden and screen.chambers[i].get_node("GoldenFrame").visible, "Golden and Wild badges use separate corners")
			var held := d.ammo.hand[0]
			d.ammo.hand[0] = d.ammo.chambers[i].bullet
			d.ammo.chambers[i].bullet = held
			screen.refresh()
			check(not marker.visible and "Wild Chamber" not in art.tooltip_text, "Chamber clears after swap")
			check(screen.hand[0].get_node("WildMarker").visible and "Wild Chamber" in screen.hand[0].tooltip_text, "Reserve inherits Wild")
			d.ammo.hand[0].wild_card = false
			screen.refresh()
			check(not screen.hand[0].get_node("WildMarker").visible and "Wild Chamber" not in screen.hand[0].tooltip_text, "Reserve clears on same definition")
			break
	check(wild_shown, "Wild Chamber round is tinted")
	screen.free()

	# --- Old saves: Mulligan becomes Speed Loader ---
	var fixture := CampaignFixture.new()
	var save := CampaignData.new()
	save.profile.unlocked_trick_ids = PackedStringArray(["switcheroo", "eject", "quick_load", "chamber_reroll", "mulligan"])
	save.campaign.starting_loadout["tricks"] = PackedStringArray(["mulligan", "quick_load", "chamber_reroll", "switcheroo"])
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
