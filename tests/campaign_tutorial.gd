extends Node
## Chapter 1 tutorial in the real Campaign: tutorial bandolier, fixed first
## bounties (Drifter, Rustler), lessons and their control lock, staged spins,
## Quickdraw's opening attack, rewards kept as picked, completion, skip, resume.


var checks := 0
var failures := 0
var fixture: CampaignFixture
var game: Node
var runs: RunManager

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func wait_for(condition: Callable, frames := 600) -> bool:
	for i in frames:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()

func boot() -> void:
	fixture = CampaignFixture.new()
	fixture.tutorial = true
	game = fixture.game()
	add_child(game)
	runs = game.get_node("RunManager")

func shut() -> void:
	game.free()
	fixture.clean()

func coach() -> CampaignTutorial:
	return runs.tutorial_coach

func lesson_id() -> StringName:
	return coach().current.id if coach() and coach().current else &""

func town() -> TownHub:
	return runs.current as TownHub

## Starts the offered contract and waits for the tutorial's first lesson.
func fight(contract_id: StringName) -> CombatScreen:
	check(runs.offered.size() == 1 and runs.offered[0].id == contract_id, "Board offers only %s (got %s)" % [contract_id, runs.offered.map(func(c: BountyData) -> StringName: return c.id)])
	var contract: BountyData = runs.offered[0] if not runs.offered.is_empty() else null
	if contract_id == &"quickdraw":
		contract = runs.data.lieutenants.filter(func(c: BountyData) -> bool: return c.id == contract_id).front()
	if not contract:
		return null
	runs.select_contract(contract, town())
	var screen := runs.current as CombatScreen
	check(screen != null, "%s fight opens" % contract_id)
	return screen

## Ends a fight as a win with HP to spare.
func win(screen: CombatScreen) -> void:
	screen.combat_finished.emit(true, 20, screen.duel.pouch)
	await get_tree().process_frame
	await get_tree().process_frame

func press_continue() -> void:
	coach().continue_button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

func exercise() -> void:
	await full_tutorial()
	await skip_and_resume()
	await contextual_hints()
	print("Campaign tutorial: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

func full_tutorial() -> void:
	boot()
	var profile := runs.campaign.data.profile
	check(not CampaignTutorial.is_complete(profile), "A fresh profile has not done the tutorial")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	var data := runs.data
	check(data and data.tutorial, "A first Campaign starts the tutorial")
	if not data or not data.tutorial:
		shut()
		return

	# Tutorial bandolier: Commons Chapter 1 allows, plus one Wild. Nothing is lost.
	var packed := data.loadout_rounds()
	var wilds := packed.filter(func(b: BulletDefinition) -> bool: return b.category == BulletDefinition.Category.WILD).size()
	check(wilds == 1, "One Wild Round packed (got %d)" % wilds)
	check(packed.all(func(b: BulletDefinition) -> bool: return b.category == BulletDefinition.Category.WILD or (b.rarity == BulletDefinition.Rarity.COMMON and data.chapter.allows_ammunition(b))), "Only Chapter 1 Commons and a Wild are packed")
	check(packed.size() >= BountyRun.MIN_POUCH and data.has_valid_ammo_count(), "The tutorial bandolier is a valid loadout (%d rounds)" % packed.size())
	check(data.pouch.size() == DuelCatalog.starting_pouch().size(), "Every starting round is still owned")
	check(not packed.any(func(b: BulletDefinition) -> bool: return b.category in [BulletDefinition.Category.BURN, BulletDefinition.Category.POISON]), "Chapter 1 starts without status rounds")
	check(coach() and coach().prompt.visible and lesson_id() == &"town", "Town note greets the first fight")
	await press_continue()

	# Fight 1: Drifter.
	var screen := await fight(&"drifter")
	if not screen:
		shut()
		return
	check(await wait_for(func() -> bool: return lesson_id() == &"intent"), "Fight 1 opens on the intent lesson")
	check(screen.fire.disabled, "A lesson waiting for Continue locks SPIN & FIRE")
	var chambers := screen.duel.ammo.chambers
	check(chambers[0].bullet.definition.category == BulletDefinition.Category.ATTACK and chambers[1].bullet.definition.category == BulletDefinition.Category.ATTACK and chambers[2].bullet.definition.category == BulletDefinition.Category.ATTACK, "First spin is staged on three Standard Rounds")
	check(screen.duel.practice_next_chamber == 0, "First spin starts on chamber 1")
	await press_continue()
	check(lesson_id() == &"golden", "Golden chamber lesson follows the intent")
	var golden := coach()._golden_index()
	check(golden == 0 and coach().focus.target == screen.chambers[0], "Golden lesson points at the golden chamber, where the staged spin starts")
	await press_continue()
	check(lesson_id() == &"spin" and not screen.fire.disabled, "Continue unlocks the fight and points at SPIN & FIRE")
	check(coach().focus.target == screen.fire, "Spin lesson points at SPIN & FIRE")
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return coach().combos_seen.has("Critical Shot"), 900), "Staged spin fires Critical Shot")
	check(await wait_for(func() -> bool: return lesson_id() == &"critical_shot", 300), "Critical Shot lesson follows the combo")
	check(await wait_for(func() -> bool: return lesson_id() == &"combo_list", 1800), "Combo list lesson on the next turn")
	check(coach().focus.target == screen.combo_list_button and not screen.combo_list_button.disabled, "Combo list lesson points at an open combo list button")
	screen.combo_list_button.pressed.emit()
	check(await wait_for(func() -> bool: return lesson_id() != &"combo_list", 30), "Opening the combo list closes its lesson")
	check(not coach().prompt.visible, "No lessons over the combo list")
	screen.close_dialog()
	if await wait_for(func() -> bool: return lesson_id() in [&"guard", &"quick_load"], 80):
		if lesson_id() == &"guard":
			await press_continue()
	check(lesson_id() == &"quick_load", "Quick Load does not depend on Guard being available")
	if lesson_id() == &"quick_load":
		await press_continue()
		coach()._trick(&"quick_load").pressed.emit()
		check(await wait_for(func() -> bool: return coach().active_hint != null, 30), "Reserve selection hint appears")
		check(coach().focus.target is Reserve, "Quick Load points to a live reserve slot")
		screen.duel.cancel_target()
	await win(screen)

	# Reward: picked as usual and packed for the next fight.
	var reward := runs.current as RewardScreen
	check(reward != null, "Reward screen after Drifter")
	if reward:
		check(lesson_id() == &"reward", "Reward note explains the pick")
		await press_continue()
		if reward.card_container.get_child_count() > 0:
			var offered := (reward.card_container.get_child(0) as BulletCard).bullet
			var packed_before := data.packed_quantity(offered)
			reward.card_container.get_child(0).pressed.emit()
			await get_tree().process_frame
			check(data.packed_quantity(offered) == packed_before + 1, "The picked reward is packed as it is, not held back")
		else:
			reward.skip_button.pressed.emit()
			await get_tree().process_frame
	check(town() != null and lesson_id() == &"town_2", "Town note before the second fight")
	await press_continue()

	# Fight 2: Rustler, staged on Wild + Guard.
	screen = await fight(&"rustler")
	if not screen:
		shut()
		return
	check(await wait_for(func() -> bool: return lesson_id() == &"wild"), "Fight 2 opens on the Wild lesson")
	chambers = screen.duel.ammo.chambers
	check(chambers[0].bullet.definition.category == BulletDefinition.Category.WILD and chambers[1].bullet.definition.category == BulletDefinition.Category.GUARD and chambers[2].bullet.definition.category == BulletDefinition.Category.GUARD, "Fight 2 is staged on Wild + Guard + Guard")
	await press_continue()
	await win(screen)
	var second := runs.current as RewardScreen
	if second:
		check(coach().current == null or not coach().prompt.visible, "No reward note after the second fight")
		second.skip_button.pressed.emit()
		await get_tree().process_frame
	check(town() != null and lesson_id() == &"town_3", "Town points at the lieutenant")
	check(runs.offered.is_empty(), "No regular bounties once both tutorial fights are won")
	await press_continue()

	# Fight 3: Quickdraw opens with a normal attack.
	var lieutenant: BountyData = data.lieutenants.filter(func(c: BountyData) -> bool: return c.id == &"quickdraw").front()
	check(lieutenant != null and data.can_hunt(lieutenant), "Quickdraw can be hunted after two wins")
	runs.select_contract(lieutenant, town())
	screen = runs.current as CombatScreen
	check(screen != null, "Quickdraw fight opens")
	if not screen:
		shut()
		return
	check(await wait_for(func() -> bool: return lesson_id() == &"lieutenant"), "Fight 3 opens on the lieutenant lesson")
	await press_continue()
	check(lesson_id() == &"" and coach()._intent() == EnemyIntentData.Category.ATTACK, "Quickdraw opens with a normal attack and no status lesson")
	await win(screen)
	check(CampaignTutorial.is_complete(profile) and not data.tutorial, "Beating Quickdraw completes the tutorial")
	var last := runs.current as RewardScreen
	if last:
		last.skip_button.pressed.emit()
		await get_tree().process_frame
	check(town() != null and lesson_id() == &"done", "Town says the tutorial is complete")
	await press_continue()
	check(CampaignTutorial.STATUS_COMPLETE not in profile.completed_onboarding_milestones, "Chapter 2 lesson remains available")
	check(not runs.offered.is_empty() or data.regular_bounty_wins >= data.chapter.regular_limit, "The board works normally after the tutorial")
	var seen := Array(profile.completed_onboarding_milestones).filter(func(m: String) -> bool: return m.begins_with(CampaignTutorial.SEEN))
	check(seen.size() >= 8, "Seen lessons are saved to the profile (%d)" % seen.size())

	runs.select_contract(data.chapter.gang_leader, town())
	await win(runs.current as CombatScreen)
	if runs.current is RewardScreen:
		check((runs.current as RewardScreen).title.text.ends_with("Showdown won"), "The boss ends on its own reward screen")
		runs.current.skip_button.pressed.emit()
		await get_tree().process_frame
	var snake := preload("res://run/contracts/snakebite.tres") as BountyData
	data.regular_bounty_wins = snake.enemy.required_bounty_wins
	runs.select_contract(snake, town())
	screen = runs.current as CombatScreen
	check(await wait_for(func() -> bool: return lesson_id() == &"poison_intent"), "Snakebite teaches Poison in Chapter 2")
	check(coach()._intent() == EnemyIntentData.Category.POISON and screen.fire.disabled, "Poison is the opening intent")
	await press_continue()
	check(lesson_id() == &"burn_intent" and screen.fire.disabled, "Burn follows Poison")
	await press_continue()
	await win(screen)
	check(CampaignTutorial.STATUS_COMPLETE in profile.completed_onboarding_milestones, "Status lesson completion persists")
	if runs.current is RewardScreen:
		runs.current.skip_button.pressed.emit()
		await get_tree().process_frame

	# A later Campaign has no tutorial and packs the full starting pouch.
	runs.return_to_menu(town())
	check(runs.new_campaign(true) == OK and not runs.data.tutorial, "A later Campaign skips the tutorial")
	check(runs.data.loadout_rounds().size() == mini(DuelCatalog.starting_pouch().size(), runs.data.pouch_capacity), "A normal Campaign packs the usual bandolier")
	shut()

func skip_and_resume() -> void:
	boot()
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	var data := runs.data
	check(data.tutorial and runs.offered.size() == 1, "Second profile starts the tutorial")
	# Resume keeps the tutorial: back to the Hideout, then Continue.
	runs.return_to_menu(town())
	check(runs.continue_campaign() == OK and runs.data.tutorial, "Continue resumes the tutorial")
	check(runs.data.loadout_rounds().size() == data.loadout_rounds().size(), "Resume keeps the tutorial bandolier")
	data = runs.data
	var packed_before := data.loadout_rounds().size()
	# Skip asks twice, then the board offers every bounty again.
	coach().skip_button.pressed.emit()
	check(data.tutorial and coach().skip_button.text != "Skip tutorial", "Skip asks for a second click")
	coach().skip_button.pressed.emit()
	await get_tree().process_frame
	check(CampaignTutorial.STATUS_COMPLETE in runs.campaign.data.profile.completed_onboarding_milestones, "Skip also disables Chapter 2 lessons")
	check(not data.tutorial and CampaignTutorial.is_complete(runs.campaign.data.profile), "Skip ends the tutorial for good")
	check(runs.offered.size() > 1, "After a skip the board offers every bounty (%d)" % runs.offered.size())
	check(data.loadout_rounds().size() == packed_before, "Skipping leaves the bandolier as it was")
	check(not coach().prompt.visible, "No prompt after skipping")
	check(CampaignTutorial.SKIPPED in runs.campaign.data.profile.completed_onboarding_milestones, "Skip persists for later hints")
	shut()

func contextual_hints() -> void:
	var screen := preload("res://ui/combat_screen.tscn").instantiate() as CombatScreen
	var twins := preload("res://run/contracts/silver_tongue.tres")
	screen.configure_group(twins.group(), 32, 40, DuelCatalog.starting_pouch(), 7)
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	add_child(screen)
	var guide := preload("res://tutorial/campaign_tutorial.tscn").instantiate() as CampaignTutorial
	guide.profile = HunterProfile.new()
	CampaignTutorial.mark_complete(guide.profile)
	add_child(guide)
	guide.attach_combat(screen, twins.id, false)
	check(await wait_for(func() -> bool: return guide.active_hint != null), "Returning players get contextual hints")
	var direction := screen.get_node("%Direction") as Polygon2D
	check(direction.is_visible_in_tree() and direction.transform.x.x > 0, "Clockwise arrow points right")
	var panel := guide.get_node("%Hint") as Control
	var dismiss := guide.get_node("%Dismiss") as Button
	var duel := screen.duel
	check(guide.focus.target == screen.enemy_views[duel.target_index], "Group hint highlights the target")
	check(not screen.fire.disabled and not panel.get_global_rect().intersects(screen.fire.get_global_rect()), "Hint leaves Fire usable")
	dismiss.pressed.emit()
	await get_tree().process_frame
	check(not panel.visible, "Dismiss closes the hint")
	for id in [&"reverse", &"wild_chamber", &"jam", &"empty"]:
		match id:
			&"reverse": duel.reverse_spin = true
			&"wild_chamber": duel.ammo.chambers[0].bullet.wild_card = true
			&"jam": duel.ammo.chambers[1].jammed = true
			&"empty": duel.ammo.chambers[2].bullet = null
		duel.changed.emit()
		check(await wait_for(func() -> bool: return guide.active_hint != null and guide.active_hint.id == id, 30), "Context hint: " + id)
		check(not screen.fire.disabled and panel.visible, "Nonblocking hint: " + id)
		dismiss.pressed.emit()
		await get_tree().process_frame
	check(direction.transform.x.x < 0, "Reverse Spin arrow points left")
	guide.attach_combat(screen, twins.id, false)
	await get_tree().process_frame
	check(not panel.visible, "Seen hints stay dismissed when the fight restarts")
	# A missing reserve must not prevent another eligible lesson.
	duel.ammo.hand.fill(null)
	guide.lessons.assign([
		TutorialLesson.make(&"no_reserve", "Unavailable", func() -> bool: return guide._first_reserve() != null),
		TutorialLesson.make(&"available", "Available", func() -> bool: return true).when_available()
	])
	guide._queue_evaluate()
	await get_tree().process_frame
	check(guide.current != null and guide.current.id == &"available", "Unavailable ammunition does not stall an independent lesson")
	guide.trick_unlock_note()
	check(guide.prompt.visible and "swap any equipped Trick" in guide.prompt_text.text, "First unlock explains swaps")
	guide.continue_button.pressed.emit()
	guide.trick_unlock_note()
	check(not guide.prompt.visible, "Unlock note appears once")
	guide.free()
	screen.free()
