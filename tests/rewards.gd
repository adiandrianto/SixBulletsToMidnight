extends Node
## Campaign rewards: regular bounties offer 2 rounds; lieutenants offer a random
## mix of Uncommon/Rare rounds, Heal (15% max HP) and, from chapter 4,
## Engraving; engravings raise a round's value, cap at +2 and survive a save.
## The boss reward (+3 max HP, rounds or a trinket) is covered in campaign.gd.

var checks := 0
var failures := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	choices_and_draws()
	engraving_rules()
	await campaign_rewards()
	print("Rewards: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)

func choices_and_draws() -> void:
	var bullet: BulletDefinition = DuelCatalog.BULLETS[0]
	for choice in [RewardChoice.ammo(bullet), RewardChoice.heal(4), RewardChoice.engrave(), RewardChoice.item(TrinketManager.ITEMS.values()[0])]:
		var back := RewardChoice.parse(choice.save())
		check(back != null and back.kind == choice.kind and back.amount == choice.amount and back.bullet == choice.bullet and back.trinket == choice.trinket,
			"RewardChoice %s survives a save" % choice.save())
	check(RewardChoice.parse(str(bullet.id)).kind == RewardChoice.Kind.AMMO, "A bare round id from an older save is a round")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var uncommons := DuelCatalog.BULLETS.filter(func(b: BulletDefinition) -> bool: return b.rarity == BulletDefinition.Rarity.UNCOMMON).size()
	var drawn := AmmunitionRewards.draw_by_rarity(rng, DuelCatalog.BULLETS, 3, 0.0)
	check(drawn.size() == 3 and (uncommons < 3 or drawn.all(func(b: BulletDefinition) -> bool: return b.rarity == BulletDefinition.Rarity.UNCOMMON)), "No rare chance: Uncommon rounds")
	drawn = AmmunitionRewards.draw_by_rarity(rng, DuelCatalog.BULLETS, 2, 1.0)
	check(drawn.all(func(b: BulletDefinition) -> bool: return b.rarity == BulletDefinition.Rarity.RARE), "Full rare chance: Rare rounds")
	check(drawn.size() == 2 and drawn[0] != drawn[1], "Draws never repeat a round")
	check(AmmunitionRewards.draw_by_rarity(rng, [DuelCatalog.BULLETS[0]], 3, 0.5).size() == 1, "A small pool gives fewer options")
	check(RewardRules.heal_amount(30) == 4 and RewardRules.heal_amount(33) == 4 and RewardRules.heal_amount(40) == 6, "Heal is 15% of max HP rounded down")

func engraving_rules() -> void:
	for base in DuelCatalog.BULLETS:
		var sample := RunData.new()
		sample.pouch.assign([base, base])
		if base.category == BulletDefinition.Category.FOCUS:
			check(not sample.engrave(0), "Exclude " + base.title)
			continue
		check(sample.engrave(0) and sample.engrave(0) and not sample.engrave(0), "Two levels for " + base.title)
		var saved := sample.engraving_levels()
		sample.pouch[0] = base
		sample.restore_engravings(saved)
		var bonus := 50 if base.effect == BulletDefinition.Effect.LOAD else 2
		var secondary := 2 if base.effect in [BulletDefinition.Effect.COUNTER, BulletDefinition.Effect.LUCKY] else 0
		check(sample.pouch[0].amount == base.amount + bonus and sample.pouch[0].secondary == base.secondary + secondary and sample.pouch[1] == base, "Restore one " + base.title)
	var run := RunData.new()
	var attack: BulletDefinition = DuelCatalog.BULLETS.filter(func(b: BulletDefinition) -> bool: return RunData.can_engrave(b)).front()
	var focus: BulletDefinition = DuelCatalog.BULLETS.filter(func(b: BulletDefinition) -> bool: return b.category == BulletDefinition.Category.FOCUS).front()
	run.pouch.assign([attack, attack, focus])
	check(run.engravable_slots() == [0, 1], "Exclude Focus from the picker")
	check(run.engrave(0) and run.pouch[0].amount == attack.amount + 1 and run.pouch[1] == attack, "Engraving raises one round by 1")
	check(attack.amount == DuelCatalog.bullet_by_id(str(attack.id)).amount and RunData.engraving(attack) == 0, "The catalog round is untouched")
	check(run.engrave(0) and run.pouch[0].amount == attack.amount + 2 and RunData.engraving(run.pouch[0]) == 2, "A second engraving stacks to +2")
	check(not run.engrave(0) and run.engravable_slots() == [1], "+2 is the cap")
	check(not run.engrave(2), "Focus rounds can't be engraved")
	check(run.pouch[0].id == attack.id and run.copies_of(attack) == 2, "An engraved round is still a copy of the same round")
	var restored := RunData.new()
	restored.pouch.assign([attack, attack, focus])
	restored.restore_engravings(run.engraving_levels())
	check(restored.pouch[0].amount == attack.amount + 2 and RunData.engraving(restored.pouch[0]) == 2 and restored.pouch[1] == attack, "Engravings restore per pouch slot")

func campaign_rewards() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	var manager: RunManager = game.get_node("RunManager")
	(manager.current.get_node("%StartHunt") as Button).pressed.emit()
	await get_tree().process_frame
	var run := manager.data
	check(manager.current is TownHub, "Campaign opens in town")
	check_trinket_rolls(manager)

	# Regular bounty: two rounds.
	var town := manager.current as TownHub
	town.contract_selected.emit(manager.offered[0])
	var combat := manager.current as CombatScreen
	combat.combat_finished.emit(true, 20, combat.duel.pouch)
	await get_tree().process_frame
	var screen := manager.current as RewardScreen
	check(run.owned_trinkets.is_empty(), "Regular bounties never grant a trinket")
	check(screen != null and screen.choices.size() == RewardRules.REGULAR_AMMO and screen.only_rounds(), "Regular bounty offers %d rounds" % RewardRules.REGULAR_AMMO)
	if screen:
		screen.choice_requested.emit(AmmunitionRewards.SKIP)
		await get_tree().process_frame

	# Lieutenant rewards, chapters 1 and 4.
	var pool := run.addable(manager.campaign.collection.campaign_ammunition(run.chapter, run.eligible_ammunition_ids))
	var saw_heal := false
	var saw_engrave := false
	for i in 40:
		var choices := manager.lieutenant_choices(pool)
		check(choices.size() == RewardRules.LIEUTENANT_CARDS, "Lieutenant offers %d cards" % RewardRules.LIEUTENANT_CARDS)
		for c in choices:
			if c.kind == RewardChoice.Kind.HEAL:
				saw_heal = true
				check(c.amount == RewardRules.heal_amount(run.max_hp), "Heal card is 15% of max HP")
			check(c.kind != RewardChoice.Kind.ENGRAVE, "No Engraving before chapter %d" % RewardRules.ENGRAVE_FROM_CHAPTER)
		check(choices.filter(func(c: RewardChoice) -> bool: return c.kind == RewardChoice.Kind.HEAL).size() <= 1, "At most one Heal card")
	check(saw_heal, "Lieutenants sometimes offer Heal")
	run.chapter = manager.campaign.chapters[3]
	for i in 40:
		var choices := manager.lieutenant_choices(pool)
		saw_engrave = saw_engrave or choices.any(func(c: RewardChoice) -> bool: return c.kind == RewardChoice.Kind.ENGRAVE)
	check(saw_engrave, "Chapter 4 lieutenants sometimes offer Engraving")
	run.chapter = manager.campaign.chapters[0]

	# Claiming Heal and Engraving through the screen.
	run.max_hp = 30
	manager.set_hp(10)
	var offered: Array[RewardChoice] = [RewardChoice.ammo(pool[0]), RewardChoice.heal(4), RewardChoice.engrave()]
	screen = manager.open_reward(run.lieutenants[0], 0, offered, 0, null, null)
	await get_tree().process_frame
	check(screen.card_container.get_child_count() == 3 and screen.card_container.get_child(1) is RewardOptionCard and screen.card_container.get_child(2) is RewardOptionCard,
		"Heal and Engraving use their own card scenes")
	check(screen.instruction.text == "Choose one reward" and screen.skip_button.text == "Skip reward", "Mixed rewards say so")
	screen.choice_requested.emit(1)
	await get_tree().process_frame
	check(run.hp == 14 and manager.current is TownHub, "Heal card restores HP and returns to town")

	var slot: int = run.engravable_slots().front()
	var before := run.pouch[slot].amount
	screen = manager.open_reward(run.lieutenants[0], 0, offered, 0, null, null)
	await get_tree().process_frame
	screen.choice_requested.emit(2)
	await get_tree().process_frame
	var distinct := {}
	for i in run.engravable_slots():
		distinct["%d/%d" % [run.pouch[i].id, RunData.engraving(run.pouch[i])]] = true
	check(screen.engraving and manager.current == screen and screen.card_container.get_child_count() == distinct.size(), "Engraving opens the round picker, one card per round")
	screen.skip_button.pressed.emit()
	check(not screen.engraving and screen.card_container.get_child_count() == 3, "Back returns to the reward cards")
	screen.choice_requested.emit(2)
	screen.engrave_requested.emit(slot)
	await get_tree().process_frame
	check(run.pouch[slot].amount == before + 1 and manager.current is TownHub, "Picking a round engraves it")
	var state := manager.run_snapshot({}, &"")
	check(int(state.engravings[slot]) == 1, "Engraving is saved with the run")

	# Leave only Silver Spur in the chapter 1 pool for the free drop.
	run.owned_trinkets.assign([&"badge", &"flask"])
	var restored := manager.parse_choices(["trinket:badge"], run.chapter)
	check(restored.size() == 1 and restored[0].trinket.id == &"spur", "Saved boss cards cannot duplicate owned trinkets")
	manager.rng.seed = 13
	manager.show_reward(run.lieutenants[0], 0, 0, null)
	check(run.owned_trinkets == [&"badge", &"flask", &"spur"], "Lieutenant grants an unowned trinket alongside the cards")
	check(not run.shop_trinket or run.shop_trinket.id not in run.owned_trinkets, "Shop excludes free drops")
	check(manager.campaign_trinket(run.chapter) == null, "Exhausted chapter pool never repeats")
	check(manager.parse_choices(["trinket:badge"], run.chapter).is_empty(), "No duplicate saved card when the pool is exhausted")
	run.owned_trinkets.erase(&"flask")
	# Simulate the next town rolling the same item as a boss card.
	run.shop_trinket = TrinketManager.ITEMS[&"flask"]
	var boss_choices := [DuelCatalog.BULLETS[0], DuelCatalog.BULLETS[1], RewardChoice.item(run.shop_trinket)]
	screen = manager.open_reward(run.chapter.gang_leader, 0, boss_choices, 20, null, null, true)
	screen.add_note("Trick unlocked: Wild Chamber (2 TP)")
	await get_tree().process_frame
	await get_tree().process_frame
	check(screen.title.text == "%s · Showdown won" % run.chapter.gang_leader.display_name, "Boss reward title uses a clean separator")
	var bounds := screen.get_viewport_rect()
	check(bounds.encloses(screen.get_global_rect()), "Boss reward panel fits the viewport")
	for card: Control in screen.card_container.get_children():
		check(bounds.encloses(card.get_global_rect()), "Boss reward card fits the viewport")
	screen.choice_requested.emit(2)
	check(&"flask" in run.owned_trinkets and run.shop_trinket and run.shop_trinket.id not in run.owned_trinkets, "Boss pickup replaces a conflicting shop offer")
	run.owned_trinkets.assign(TrinketManager.ITEMS.keys())
	manager.refresh_shop_trinket()
	check(run.shop_trinket == null, "No shop offer after all trinkets are owned")

	game.free()
	fixture.clean()


func check_trinket_rolls(manager: RunManager) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 472
	var drops := 0
	var trials := 0
	for chapter in manager.campaign.chapters:
		for elite in chapter.lieutenant_pool:
			var successes := 0
			for i in 1000:
				successes += int(elite.awards_trinket(rng))
			check(successes > 140 and successes < 260, "%s uses the Lieutenant chance" % elite.id)
			drops += successes
			trials += 1000
	check(absf(float(drops) / trials - 0.20) < 0.015, "One in five Lieutenant victories grants a trinket")
	var counts := [0, 0, 0]
	var pool := TrinketManager.ITEMS.values()
	for i in 10000:
		var item := TrinketManager.campaign_draw(rng, pool, [])
		counts[item.rarity] += 1
	print("Lieutenant drops %d/%d, rarity draws %s" % [drops, trials, counts])
	for rarity in 3:
		check(absi(counts[rarity] - [6000, 3000, 1000][rarity]) < 200, "Rarity %d is weighted independently of pool size" % rarity)
