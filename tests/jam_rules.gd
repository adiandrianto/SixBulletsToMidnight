extends Node
## Jammed chambers vs empty chambers, the Saboteur's JAM intent, Tricks that
## clear jams, previews, the combat screen, and percent Critical Shot damage.
## Runs as a scene (tests/jam_rules.tscn) so autoloads exist.

const C := BulletDefinition.Category
const STANDARD := preload("uid://cp2yt4niei8so")  # res://data/bullets/attack.tres
const RECOVERY := preload("uid://dmkn6jutc5r02")  # res://data/bullets/recovery.tres
const EJECT := preload("uid://cljnwtte56686")  # res://data/tricks/eject.tres
const QUICK_LOAD := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres
const REROLL := preload("uid://p841mij68rn2")  # res://data/tricks/chamber_reroll.tres
const SWITCHEROO := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres
const GREASE := preload("uid://co5r5svqbccfm")  # res://data/tricks/jam_buster.tres
const DRIFTER := preload("uid://dyj3bjf1q5m24")  # res://data/enemies/chapter 1/drifter.tres
const SABOTEUR := preload("uid://bcdsjwoysd7vo")  # res://data/enemies/chapter 4/saboteur.tres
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

## A fresh duel in player preparation with chambers 0..2 loaded as given
## (null = empty) and plenty of TP.
func fresh(rounds: Array, enemy := DRIFTER, combos: Array[ComboDefinition] = []) -> void:
	if duel:
		duel.free()
	duel = Duel.new()
	duel.tricks = [EJECT, QUICK_LOAD, SWITCHEROO, REROLL]
	duel.pouch = DuelCatalog.starting_pouch()
	duel.start(enemy, 40, 7)
	duel.enemy_hp = 200
	duel.tp = duel.max_tp
	if not combos.is_empty():
		duel.combos.definitions = combos
	var debug := DuelDebugPanel.new()
	for i in rounds.size():
		debug.set_slot(duel.ammo, i, rounds[i])
	# Fixture sequences control their own jams; Drifter can jam during preparation.
	for chamber in duel.ammo.chambers:
		chamber.jammed = false

func jam(index: int) -> void:
	duel.ammo.chambers[index].jammed = true

func equip_grease() -> void:
	duel.max_trick = 5
	var selection := duel.tricks.duplicate()
	selection.append(GREASE)
	duel.tricks = selection

## Fires chambers 0, 1, 2; returns the combo titles that fired.
func volley() -> Array[String]:
	var fired: Array[String] = []
	var listener := func(combo: ComboDefinition) -> void: fired.append(combo.title)
	duel.combo_resolved.connect(listener)
	duel.debug_next_chamber = 0
	duel.spin()
	duel.begin_shot_sequence()
	for i in 3:
		duel.fire_next_shot()
	duel.combo_resolved.disconnect(listener)
	return fired

func trick(definition: TrickDefinition, targets: Array[Vector2i]) -> bool:
	if not duel.can_use(definition):
		return false
	duel.use_skill(definition)
	for pick in targets:
		if not duel.valid_target(pick.x == 1, pick.y):
			duel.cancel_target()
			return false
		duel.target(pick.x == 1, pick.y)
	return duel.state == Duel.State.PLAYER_PREPARATION

func permanent_rounds() -> int:
	var count := 0
	var piles: Array[RoundInstance] = []
	piles.append_array(duel.ammo.draw_pile)
	piles.append_array(duel.ammo.discard)
	for round in duel.ammo.hand:
		if round: piles.append(round)
	for chamber in duel.ammo.chambers:
		if chamber.bullet: piles.append(chamber.bullet)
	for round in piles:
		count += int(not round.temporary)
	return count

func run() -> void:
	# 1. Your play: emptying the middle of A-R-A makes A-E-A, ending in E → A.
	fresh([STANDARD, RECOVERY, STANDARD])
	check(volley().is_empty(), "A-R-A alone has no A → A")
	fresh([STANDARD, RECOVERY, STANDARD])
	check(trick(EJECT, [Vector2i(0, 1)]), "Eject the middle Recovery round")
	check(duel.ammo.chambers[1].bullet == null and not duel.ammo.chambers[1].jammed, "Ejected chamber is plain empty")
	check(duel.preview_sequence(0).combo_chances.has(duel.combos.definitions.filter(func(c: ComboDefinition) -> bool: return c.title == "Breath Hold")[0]), "Preview shows Breath Hold for A, Empty, A")
	var fired := volley()
	check(Array(fired) == ["Breath Hold"], "A, Empty, A fires Breath Hold: %s" % [fired])
	var empty_finish := ComboDefinition.new()
	empty_finish.id = &"AE_TEST"
	empty_finish.title = "Empty Finish"
	empty_finish.pattern.assign([C.ATTACK, C.MISFIRE])
	empty_finish.reward = ComboDefinition.Reward.BLOCK
	empty_finish.amount = 2
	fresh([STANDARD, null, null], DRIFTER, [empty_finish])
	fired = volley()
	check(Array(fired) == ["Empty Finish"] and duel.combos.recent[1].combo == empty_finish and duel.block == 2, "A real Empty can finish and pay an A → E combo")
	fresh([STANDARD, STANDARD, null], DRIFTER, [empty_finish])
	jam(1)
	check(volley().is_empty(), "A jam never finishes an A → E combo")

	# 2. Enemy jam: A, jam, A breaks the combo, then the chamber is clear.
	fresh([STANDARD, STANDARD, STANDARD])
	jam(1)
	var preview := duel.preview_sequence(0)
	check(preview.combo_chances.is_empty() and is_equal_approx(preview.misfire_chance, 1.0), "Preview: A, jam, A has no combo")
	fired = volley()
	check(fired.is_empty(), "A, jam, A breaks the sequence: %s" % [fired])
	check(duel.combos.recent[1].jammed and duel.combos.recent[1].misfire, "The jam is recorded as a jammed misfire")
	check(not duel.ammo.chambers[1].jammed and duel.ammo.chambers[1].bullet != null, "Firing clears the jam but leaves its round loaded")
	check(duel.logs.any(func(line: String) -> bool: return "jammed!" in line), "Combat log reports the jam")

	# 3. Refill skips jammed chambers.
	fresh([STANDARD, STANDARD, STANDARD])
	jam(2)
	duel.ammo.eject(2)
	duel.ammo.eject(4)
	var refilled := duel.ammo.refill_chambers()
	check(4 in refilled and 2 not in refilled and duel.ammo.chambers[2].jammed and duel.ammo.chambers[2].bullet == null, "Auto reload fills empty chambers but not jammed ones")

	# 4. Chamber tricks leave jams in place; Grease clears one selected jam.
	fresh([STANDARD, STANDARD, STANDARD])
	jam(1)
	check(trick(EJECT, [Vector2i(0, 1)]) and duel.ammo.chambers[1].jammed and duel.ammo.chambers[1].bullet == null, "Eject removes the round but leaves its chamber jammed")
	fresh([STANDARD, STANDARD, STANDARD])
	jam(1)
	var hand_slot := duel.ammo.hand.find_custom(func(r: RoundInstance) -> bool: return r != null)
	check(trick(QUICK_LOAD, [Vector2i(1, hand_slot), Vector2i(0, 1)]) and duel.ammo.chambers[1].jammed and duel.ammo.chambers[1].bullet != null, "Quick Load changes the round while the chamber stays jammed")
	fresh([STANDARD, STANDARD, STANDARD])
	jam(1)
	check(trick(REROLL, [Vector2i(0, 1)]) and duel.ammo.chambers[1].jammed and duel.ammo.chambers[1].bullet != null, "Chamber Reroll changes the round but leaves the jam")
	fresh([STANDARD, STANDARD, STANDARD])
	jam(1)
	check(trick(SWITCHEROO, [Vector2i(0, 0), Vector2i(0, 1)]) and duel.ammo.chambers[1].jammed and duel.ammo.chambers[1].bullet != null and not duel.ammo.chambers[0].jammed, "Switcheroo moves rounds while the jam stays on its chamber")
	fresh([STANDARD, null, STANDARD])
	jam(0)
	check(trick(SWITCHEROO, [Vector2i(0, 0), Vector2i(0, 1)]) and duel.ammo.chambers[0].jammed and duel.ammo.chambers[0].bullet == null and duel.ammo.chambers[1].bullet != null, "Swapping a jammed round into an empty chamber leaves the jam behind")
	fresh([STANDARD, null, STANDARD])
	var first_round := duel.ammo.chambers[0].bullet
	var last_index := duel.ammo.chambers.size() - 1
	var switch_tp := duel.tp
	duel.use_skill(SWITCHEROO)
	duel.target(false, 0)
	duel.target(false, 2)
	check(duel.first_target == 0 and duel.tp == switch_tp and duel.ammo.chambers[0].bullet == first_round, "A non-adjacent Switcheroo target leaves the swap pending")
	duel.target(false, last_index)
	check(duel.ammo.chambers[last_index].bullet == first_round and duel.tp == switch_tp - SWITCHEROO.cost, "Switcheroo can swap across the end of the cylinder")
	fresh([STANDARD, STANDARD, STANDARD])
	for i in duel.ammo.chambers.size():
		jam(i)
	check(duel.can_use(EJECT), "Eject can remove rounds from jammed chambers")
	fresh([STANDARD, STANDARD, STANDARD])
	equip_grease()
	check(GREASE in DuelCatalog.all_tricks() and GREASE.unlock.conditions[0].kind == UnlockCondition.Kind.CAMPAIGN_MILESTONE and GREASE.unlock.conditions[0].chapter_id == &"chapter_03",
		"Grease unlocks by completing Chapter 3")
	jam(0)
	jam(1)
	var tp_before := duel.tp
	check(GREASE.cost == 1 and duel.can_use(GREASE) and trick(GREASE, [Vector2i(0, 0)]) and duel.tp == tp_before - 1, "Grease clears one selected jam for 1 TP")
	check(not duel.ammo.chambers[0].jammed and duel.ammo.chambers[0].bullet != null and duel.ammo.chambers[1].jammed, "Grease leaves the round and the other jam untouched")
	check(not trick(GREASE, [Vector2i(0, 0)]) and duel.ammo.chambers[1].jammed, "Grease rejects an unjammed chamber")

	# 5. The Saboteur jams one loaded chamber at the start of your turn.
	var jammer := SABOTEUR.duplicate() as EnemyDefinition
	jammer.actions = [EnemyActionSlot.new([preload("res://data/enemy_actions/jam_1.tres")])]
	for seed_value: int in [7, 8]:
		if duel:
			duel.free()
		duel = Duel.new()
		duel.pouch = DuelCatalog.starting_pouch()
		var signalled: Array[int] = []
		duel.chambers_jammed.connect(func(indices: Array[int]) -> void: signalled.assign(indices))
		duel.start(jammer, 40, seed_value)
		var jammed: Array[int] = []
		for chamber in duel.ammo.chambers:
			if chamber.jammed:
				jammed.append(chamber.index)
		check(duel.state == Duel.State.PLAYER_PREPARATION and jammed.size() == 1 and signalled == jammed, "Saboteur jams 1 chamber before you spin (seed %d): %s" % [seed_value, jammed])
		check(duel.ammo.chambers[jammed[0]].bullet != null and permanent_rounds() == duel.pouch.size(), "The jammed round stays in its chamber; no round is lost")
		var intents := EnemyIntentData.from_duel(duel)
		check(intents[0].category == EnemyIntentData.Category.JAM and "Jams 1" in intents[0].details, "Intent shows Jam: Jams 1 chamber")
	var replay := Duel.new()
	replay.pouch = DuelCatalog.starting_pouch()
	replay.start(jammer, 40, 8)
	var same := true
	for i in replay.ammo.chambers.size():
		same = same and replay.ammo.chambers[i].jammed == duel.ammo.chambers[i].jammed
	check(same, "Same seed jams the same chamber")
	replay.free()

	# 6. Critical Shot as 200% final shot damage: the third Attack hits 3×.
	var crit := ComboDefinition.new()
	crit.id = &"CRIT"
	crit.title = "Critical Shot"
	crit.pattern.assign([C.ATTACK, C.ATTACK, C.ATTACK])
	crit.reward = ComboDefinition.Reward.FINAL_DAMAGE
	crit.amount = 200
	for amount in [0, 200]:
		crit.amount = amount
		fresh([STANDARD, STANDARD, STANDARD], DRIFTER, [crit])
		duel.debug_next_chamber = 0
		duel.spin()
		duel.begin_shot_sequence()
		duel.fire_next_shot()
		duel.fire_next_shot()
		var before := duel.enemy_hp
		duel.fire_next_shot()
		var direct := duel.combos.recent[2].direct_damage
		var expected := direct * (3 if amount == 200 else 2)
		check(before - duel.enemy_hp == expected, "Critical Shot amount %d: final shot deals %d (direct %d), got %d" % [amount, expected, direct, before - duel.enemy_hp])
	check(ComboText.effect_of(crit) == "+200% final shot damage" and ComboText.parse_effect("+200% final shot damage").amount == 200 and ComboText.parse_effect("+final shot damage").amount == 0, "Combo Lab notation for percent final damage")

	# 7. Combat screen overlays the jam on the round; Eject leaves the overlay.
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.configure_group([SABOTEUR] as Array[EnemyDefinition], 40, 40, DuelCatalog.starting_pouch(), 9)
	add_child(screen)
	await get_tree().process_frame
	screen.turn_sequence_id += 1
	if screen.duel.state == Duel.State.TURN_START:
		screen.duel.prepare_turn()
	await get_tree().process_frame
	var index := -1
	for chamber in screen.duel.ammo.chambers:
		if chamber.jammed:
			index = chamber.index
	var slot := screen.chambers[index]
	var art: Bullet = slot.get_node("BulletArt")
	var overlay: TextureRect = slot.get_node("JamOverlay")
	check(index >= 0 and slot.get_node("Caption").text == "Jammed" and art.texture != null and overlay.visible and overlay.texture == CombatScreen.JAMMED_ICON, "Jam icon overlays the still-visible round")
	screen.duel.tp = screen.duel.max_tp
	screen.duel.tricks = [EJECT, QUICK_LOAD, SWITCHEROO, REROLL]
	screen.duel.use_skill(EJECT)
	screen.duel.target(false, index)
	await get_tree().process_frame
	check(slot.get_node("Caption").text == "Jammed" and art.texture == null and overlay.visible, "After Eject the empty chamber still shows its jam")
	screen.duel.max_trick = 5
	var selection := screen.duel.tricks.duplicate()
	selection.append(GREASE)
	screen.duel.tricks = selection
	screen.duel.use_skill(GREASE)
	screen.duel.target(false, index)
	await get_tree().process_frame
	check(slot.get_node("Caption").text == "Empty" and not overlay.visible, "Grease removes the jam overlay")
	screen.free()

	# 8. Simulated players handle jams without rule breaks.
	var bad := 0
	var jams := 0
	var grease_uses := 0
	var grease_loadout: Array[TrickDefinition] = DuelCatalog.STARTING_TRICKS.duplicate()
	grease_loadout.append(GREASE)
	PlaytestSim.trick_loadout = grease_loadout
	for profile: PlaytestProfile in [PlaytestProfile.new(PlaytestProfile.Skill.RANDOM, PlaytestProfile.Personality.NONE, true),
			PlaytestProfile.new(PlaytestProfile.Skill.EXPERT, PlaytestProfile.Personality.COMBO, true)]:
		for i in 10:
			var battle := PlaytestSim.duel(profile, "saboteur", [SABOTEUR], 1000 + i, false)
			bad += battle.invariant_failures.size() + battle.invalid_actions + int(battle.timeout or battle.stuck)
			jams += battle.jams
			grease_uses += battle.trick_counts.get("Grease", 0)
	PlaytestSim.trick_loadout.clear()
	check(bad == 0, "Bots fight the Saboteur with no invalid actions or broken rules (%d)" % bad)
	check(jams > 0, "Some jams were fired in simulation (%d)" % jams)
	check(grease_uses > 0, "Bots use Grease against jammed chambers (%d uses)" % grease_uses)

	duel.free()
	print("Jam rules: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
