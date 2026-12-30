class_name RunManager
extends Node

## Decides which screen comes next in a run and applies encounter results.
## Run Money lives in RunWallet; screen swapping lives in ScreenRouter.

signal money_changed(balance: int)
signal hp_changed(hp: int)
signal run_finished(run: RunData)

const STOCK_COUNTS: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 3,
	BulletDefinition.Rarity.UNCOMMON: 2,
	BulletDefinition.Rarity.RARE: 1,
}
const UiSfxPlayer := preload("uid://mbu8saa7k4j3")  # res://sounds/ui_sfx.gd
const TITLE := preload("res://ui/title_screen.tscn")
const HIDEOUT := preload("uid://cm52u13dnl680")  # res://hideout/hideout.tscn
const TOWN := preload("uid://6y8pnvtsngoi")  # res://run/town/town_hub.tscn
const COMBAT := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn
const RESULT := preload("uid://btjlli41hckxj")  # res://run/run_result.tscn
const BossUnlocks := preload("res://run/boss_unlocks.gd")
const BOSS_BANNER := preload("res://ui/boss_unlock_banner.tscn")
const REWARD := preload("uid://fupkhf4gspp3")  # res://run/rewards/reward_screen.tscn
const OBJECTIVE_TRACKER := preload("uid://c7qlxnqk6hvie")  # res://objectives/objective_tracker.tscn
const TUTORIAL := preload("res://tutorial/campaign_tutorial.tscn")
const CHAPTER_INTRO := preload("res://campaign/story/chapter_intro_screen.tscn")

@export var objectives: Array[BountyObjectiveData] = [
	preload("uid://x1oao5h58t4a"),  # res://objectives/combos.tres
	preload("uid://d3kjr8jelxerc"),  # res://objectives/turns.tres
	preload("uid://bs5q0piel2fcq"),  # res://objectives/block.tres
	preload("uid://o437fycabl7n"),  # res://objectives/hp_loss.tres
	preload("uid://5dduu6y1lupf"),  # res://objectives/golden.tres
	preload("uid://uasw8xxmevqr"),  # res://objectives/tricks.tres
	preload("uid://cpwo28u0sxtbh"),  # res://objectives/combo_discipline.tres
]
## Run rewards and service prices.
@export var economy: EconomyData = preload("uid://cwqhm18bsmpaj")  # res://run/economy/default_economy.tres
## Combat rules shared with every Duel (slots, HP, TP).
@export var duel_config: DuelConfig = DuelConfig.default_config()
## Last Stand cycles, enemy pools, scaling and rewards.
@export var last_stand_config: LastStandConfig = null if BuildConfig.is_demo else load("res://run/last_stand/last_stand_config.tres")

const GameMode := CampaignData.GameMode
var play_story := true
var active_mode: GameMode = GameMode.CAMPAIGN
## Editable only during a Last Stand session. Saved slots never alias runtime data.
var last_stand: LastStandState
var data: RunData
var wallet: RunWallet
var router: ScreenRouter
var rng := RandomNumberGenerator.new()
## Shared by the guided fights and later contextual campaign hints.
var tutorial_coach: CampaignTutorial
## Shows the "tutorial complete" note at the next town.
var tutorial_done_note := false
## The retry being restored just earned the Doctor's help (see retry_chapter).
var retry_helped := false
## The screen currently shown (see ScreenRouter).
var current: Node:
	get: return router.current if router else null
var offered: Array[BountyData]:
	get: return data.current_offers

@onready var container: Node = $"../SceneContainer"
@onready var campaign: CampaignManager = $"../CampaignManager"


func _ready() -> void:
	router = ScreenRouter.new(container)
	FeedbackManager.quit_confirmed.connect(save_before_quit)
	if container.is_node_ready():
		open_start_screen()
	else:
		container.ready.connect(open_start_screen, CONNECT_ONE_SHOT)


func open_start_screen() -> void:
	# Only the standalone game shows the title. Embedded games open at the Hideout.
	if get_parent() == get_tree().current_scene:
		var title := router.open(TITLE)
		title.enter_requested.connect(open_campaign, CONNECT_ONE_SHOT)
	else:
		open_campaign()


func _process(delta: float) -> void:
	if is_active() and not get_tree().paused:
		data.elapsed_seconds += delta


func is_active() -> bool:
	return data != null and data.status == RunData.Status.ACTIVE


func replace_scene(next: Node) -> void:
	router.show(next)


# --- Screens ----------------------------------------------------------------------

func show_hideout() -> void:
	if is_active():
		return
	if tutorial_coach:
		tutorial_coach.detach()
	data = null
	wallet = null
	Music.stop_music()
	router.open(HIDEOUT, setup_hideout, bind_hideout)


func setup_hideout(hideout: HuntersHideout) -> void:
	hideout.campaign = campaign
	hideout.resume_chapter = campaign.unfinished_chapter()


func bind_hideout(hideout: HuntersHideout) -> void:
	hideout.hunt_requested.connect(start_from_hideout.bind(hideout))
	hideout.new_campaign_requested.connect(new_campaign_from_hideout.bind(hideout))
	hideout.last_stand_requested.connect(last_stand_from_hideout.bind(hideout))


## The Hideout's main button: Continue an unfinished Campaign, otherwise start
## (or replay) one from Chapter 1.
func start_from_hideout(screen: HuntersHideout) -> void:
	if router.is_current(screen):
		if has_unfinished_campaign():
			continue_campaign()
		else:
			new_campaign()


## Continue the suspended Last Stand, or start one.
func last_stand_from_hideout(screen: HuntersHideout) -> void:
	if router.is_current(screen):
		if campaign.data.last_stand:
			continue_last_stand()
		else:
			start_last_stand()


## The player confirmed replacing the unfinished Campaign in the Hideout.
func new_campaign_from_hideout(screen: HuntersHideout) -> void:
	if router.is_current(screen):
		new_campaign(true)


func show_town() -> void:
	fit_bandolier()
	Music.stop_music()
	if not data.offers_generated:
		generate_offers()
	router.open(TOWN, Callable(), bind_town)
	checkpoint()
	if data.help_note:
		data.help_note = false
		tutorial().doctor_help_note(data.chapter_help)
	elif data.tutorial:
		tutorial().town_note(data.regular_bounty_wins, false)
	elif tutorial_done_note:
		tutorial_done_note = false
		tutorial().town_note(0, true)
	elif not data.stand and not data.new_trick_ids.is_empty() and CampaignTutorial.SKIPPED not in campaign.data.profile.completed_onboarding_milestones:
		tutorial().trick_unlock_note()
	elif tutorial_coach:
		tutorial_coach.detach()


func bind_town(town: TownHub) -> void:
	town.trick_collection = campaign.collection
	town.display(data, offered, data.chapter.gang_leader, can_buy_treatment)
	town.contract_selected.connect(select_contract.bind(town))
	town.treatment_requested.connect(try_buy_treatment.bind(town))
	town.gunsmith_opened.connect(open_gunsmith)
	town.loadout_changed.connect(save_town_equipment)
	money_changed.connect(town.refresh_stats.unbind(1))
	hp_changed.connect(town.refresh_stats.unbind(1))


func save_town_equipment() -> void:
	checkpoint()
	# Continue keeps town Trick choices. Retry still uses the chapter-entry kit.
	var saved := campaign.data.campaign.checkpoint
	if active_mode == GameMode.CAMPAIGN and saved.get("chapter", "") == data.chapter.id:
		var ids := data.starting_tricks.map(func(t: TrickDefinition): return String(t.get_id()))
		if ids != saved.get("tricks", []):
			saved.tricks = ids
			campaign.data.emit_changed()


func refresh_town() -> void:
	checkpoint()
	if current is TownHub:
		(current as TownHub).refresh_stats()


func show_reward(contract: BountyData, recovered: int, payout: int, progress: ObjectiveProgress) -> void:
	var query := campaign.collection
	var item: TrinketData = null
	if data.stand:
		# Last Stand: permanently unlocked items only; nothing is discovered here.
		if data.stand.awards_trinket(contract, rng):
			item = TrinketManager.draw(rng, query.last_stand_trinkets(), data.owned_trinkets, contract.reward_profile)
			if item:
				data.owned_trinkets.append(item.id)
		var stand_options := AmmunitionRewards.draw(rng, contract.reward_profile, data.addable(query.last_stand_ammunition())) if data.stand.awards_ammunition(contract) else ([] as Array[BulletDefinition])
		finish_reward(contract, recovered, RewardChoice.from_bullets(stand_options), payout, item, progress)
		return
	if contract.awards_trinket(rng):
		item = campaign_trinket(data.chapter)
	if item:
		data.owned_trinkets.append(item.id)
		# Saved with the reward checkpoint below.
		campaign.acquire_campaign_reward(Collection.Kind.TRINKET, String(item.id), data)
	var pool := data.addable(query.campaign_ammunition(data.chapter, data.eligible_ammunition_ids))
	var choices: Array[RewardChoice] = []
	if contract in data.lieutenants:
		choices = lieutenant_choices(pool, contract.awards_ammunition())
	elif contract.awards_ammunition():
		choices = RewardChoice.from_bullets(AmmunitionRewards.draw(rng, contract.reward_profile, pool, RewardRules.REGULAR_AMMO, data.chapter))
	finish_reward(contract, recovered, choices, payout, item, progress)


## 1-based position of a chapter in the campaign (1 when it isn't listed).
func chapter_number(chapter: ChapterData = null) -> int:
	return maxi(1, campaign.chapters.find(chapter if chapter else data.chapter) + 1)


## Lieutenant reward: a random mix of Uncommon/Rare rounds, maybe a Heal card
## and, from chapter 4, maybe an Engraving card (RewardRules).
func lieutenant_choices(pool: Array[BulletDefinition], with_rounds := true) -> Array[RewardChoice]:
	var number := chapter_number()
	var specials: Array[RewardChoice] = []
	if rng.randf() < RewardRules.LIEUTENANT_HEAL_CHANCE:
		specials.append(RewardChoice.heal(RewardRules.heal_amount(data.max_hp)))
	if number >= RewardRules.ENGRAVE_FROM_CHAPTER and not data.engravable_slots().is_empty() \
			and rng.randf() < RewardRules.LIEUTENANT_ENGRAVE_CHANCE:
		specials.append(RewardChoice.engrave())
	var choices: Array[RewardChoice] = []
	if with_rounds:
		var count := RewardRules.LIEUTENANT_CARDS - specials.size()
		choices = RewardChoice.from_bullets(AmmunitionRewards.draw_by_rarity(rng, pool, count, RewardRules.lieutenant_rare_chance(number)))
	choices.append_array(specials)
	return choices


func campaign_trinket(chapter: ChapterData) -> TrinketData:
	var pool := campaign.collection.campaign_trinkets(chapter, data.eligible_trinket_ids)
	return TrinketManager.campaign_draw(rng, pool, data.owned_trinkets)


## Boss reward: Uncommon rounds (Rare from chapter 4) or a random trinket.
## The first boss offers two trinkets, so the first one is a real choice.
func boss_choices(chapter: ChapterData) -> Array[RewardChoice]:
	var number := chapter_number(chapter)
	var pool := data.addable(campaign.collection.campaign_ammunition(chapter, data.eligible_ammunition_ids))
	var trinkets: Array[TrinketData] = []
	var owned := data.owned_trinkets.duplicate()
	for i in RewardRules.boss_trinkets(number):
		var trinket := TrinketManager.campaign_draw(rng, campaign.collection.campaign_trinkets(chapter, data.eligible_trinket_ids), owned)
		if trinket:
			trinkets.append(trinket)
			owned.append(trinket.id)
	var rounds := RewardRules.boss_ammo(trinkets.size())
	var choices := RewardChoice.from_bullets(AmmunitionRewards.draw_by_rarity(rng, pool, rounds, RewardRules.boss_rare_chance(number)))
	for trinket in trinkets:
		choices.append(RewardChoice.item(trinket))
	return choices


func finish_reward(contract: BountyData, recovered: int, choices: Array[RewardChoice], payout: int, item: TrinketData, progress: ObjectiveProgress) -> void:
	refresh_shop_stock()
	checkpoint(reward_pending(contract, choices, recovered, payout, item, progress))
	open_reward(contract, recovered, choices, payout, item, progress)


func reward_pending(contract: BountyData, choices: Array[RewardChoice], recovered: int, payout: int, item: TrinketData, progress: ObjectiveProgress, boss := false) -> Dictionary:
	return {"contract": contract.id, "options": choices.map(func(c: RewardChoice): return c.save()),
		"objective": progress.objective.id if progress else "",
		"objective_status": progress.status if progress else 0, "recovered": recovered, "money": payout,
		"item": item.id if item else "", "boss": boss}


## after runs once the reward is claimed (show_town for hunts).
func open_reward(contract: BountyData, recovered: int, choices: Array, payout: int, item: TrinketData, progress: ObjectiveProgress, boss := false) -> RewardScreen:
	var screen := router.open(REWARD) as RewardScreen
	var offered: Array[RewardChoice] = []
	for option in choices:
		offered.append(option if option is RewardChoice else RewardChoice.ammo(option))
	screen.display(contract, recovered, offered, payout, item, progress)
	if boss:
		screen.title.text = "%s · Showdown won" % contract.display_name
		screen.add_note("+%d Max HP" % RewardRules.BOSS_MAX_HP)
	if data.loadout_rounds().size() >= data.pouch_capacity:
		screen.note_full_bandolier(data.pouch_capacity)
	var after := enter_after_boss if boss else show_town
	screen.choice_requested.connect(claim_reward.bind(screen, offered, after))
	screen.engrave_requested.connect(claim_engraving.bind(screen, after))
	if data.tutorial:
		tutorial().reward_note(data.regular_bounty_wins)
	return screen


func claim_reward(index: int, screen: RewardScreen, choices: Array[RewardChoice], after: Callable = show_town) -> void:
	if not router.is_current(screen):
		return
	if index != AmmunitionRewards.SKIP:
		if index < 0 or index >= choices.size():
			return
		var choice := choices[index]
		match choice.kind:
			RewardChoice.Kind.AMMO:
				# A reward always joins the master pouch. With the bandolier packed full,
				# show_town() holds the new round back in town for the Loadout.
				data.pouch.append(choice.bullet)
				# First-time acquisition of a Discovery round unlocks it; saved by show_town().
				campaign.acquire_campaign_reward(Collection.Kind.AMMUNITION, str(choice.bullet.id), data)
			RewardChoice.Kind.HEAL:
				set_hp(mini(data.max_hp, data.hp + choice.amount))
			RewardChoice.Kind.TRINKET:
				if choice.trinket.id not in data.owned_trinkets:
					data.owned_trinkets.append(choice.trinket.id)
					campaign.acquire_campaign_reward(Collection.Kind.TRINKET, String(choice.trinket.id), data)
					# The next town's stock was rolled before the boss card was picked.
					if data.shop_trinket and data.shop_trinket.id == choice.trinket.id:
						refresh_shop_trinket()
			RewardChoice.Kind.ENGRAVE:
				# Second step: the player picks the round (engrave_requested).
				screen.show_engraving(data.pouch, data.engravable_slots())
				return
	UiSfxPlayer.cue(self, &"reward_collected" if index != AmmunitionRewards.SKIP else &"ui_click")
	if data.stand and data.boss_completed:
		advance_stand_cycle()
	after.call()


func claim_engraving(slot: int, screen: RewardScreen, after: Callable = show_town) -> void:
	if not router.is_current(screen) or not data.engrave(slot):
		return
	UiSfxPlayer.cue(self, &"reward_collected")
	after.call()


func parse_choices(saved: Array, boss_chapter: ChapterData = null) -> Array[RewardChoice]:
	var choices: Array[RewardChoice] = []
	for text in saved:
		var choice := RewardChoice.parse(str(text))
		# Legacy saves may reference an owned, merged or removed boss reward.
		if boss_chapter and str(text).begins_with("trinket:") and (not choice or choice.trinket.id in data.owned_trinkets):
			var replacement := campaign_trinket(boss_chapter)
			if not replacement:
				continue
			choice = RewardChoice.item(replacement)
		if choice:
			choices.append(choice)
	return choices


## The boss reward is claimed: re-commit the new chapter's entry (so a Retry
## keeps the reward) and go there.
func enter_after_boss() -> void:
	if active_mode == GameMode.CAMPAIGN and not data.stand:
		campaign.data.campaign.chapter_checkpoint.clear()
	checkpoint()
	enter_chapter()


func open_boss_reward(beaten: ChapterData, choices: Array, payout: int, reveal: Dictionary) -> void:
	var screen := open_reward(beaten.gang_leader, 0, choices, payout, null, null, true)
	var focus := screen.skip_button as Control
	if screen.card_container.get_child_count():
		focus = screen.card_container.get_child(0)
	show_boss_unlocks(screen, screen.get_node("Margin"), focus, beaten, reveal)


func show_boss_unlocks(screen: Control, content: Control, focus: Control, beaten: ChapterData, reveal: Dictionary) -> void:
	if reveal.is_empty():
		return
	var banner := BOSS_BANNER.instantiate()
	screen.add_child(banner)
	content.hide()
	banner.dismissed.connect(func() -> void:
		if not router.is_current(screen):
			return
		banner.hide()
		banner.queue_free()
		content.show()
		focus.grab_focus()
		if screen is RewardScreen:
			var saves := campaign.data.campaign
			for snapshot: Dictionary in [saves.checkpoint, saves.chapter_checkpoint]:
				if snapshot.has("pending"):
					snapshot.pending.erase("reveal")
			campaign.data.emit_changed()
	, CONNECT_ONE_SHOT)
	banner.display(campaign, beaten, reveal)


func show_result(_won: bool, reveal := {}) -> void:
	var result := router.open(RESULT) as RunResult
	result.chapter_count = campaign.chapters.size()
	result.display(data)
	if not reveal.is_empty():
		show_boss_unlocks(result, result.get_node("Center"), result.focus_target, data.chapter, reveal)
	if data.stand:
		result.retry_requested.connect(func() -> void: if router.is_current(result): start_last_stand(), CONNECT_ONE_SHOT)
	else:
		result.retry_requested.connect(retry_from_result.bind(result, data.campaign_complete))
	result.hideout_requested.connect(return_from_result.bind(result))


## Defeat: retry the chapter from its checkpoint. Campaign victory: replay from Chapter 1.
func retry_from_result(result: RunResult, replay: bool) -> void:
	if not router.is_current(result):
		return
	if replay:
		new_campaign(true)
	elif retry_chapter() != OK:
		new_campaign(true)


func return_from_result(result: RunResult) -> void:
	if router.is_current(result):
		show_hideout()


# --- Run lifecycle -------------------------------------------------------------------

## Start fresh or resume explicitly. Last Stand currently has persistence only.
## A new Campaign over an unfinished one needs confirmed (else ERR_ALREADY_EXISTS).
func start_mode(mode: GameMode, confirmed := false) -> Error:
	match mode:
		GameMode.CAMPAIGN:
			return new_campaign(confirmed)
		GameMode.LAST_STAND:
			return start_last_stand()
	return ERR_INVALID_PARAMETER


func load_mode(mode: GameMode) -> Error:
	match mode:
		GameMode.CAMPAIGN:
			return continue_campaign()
		GameMode.LAST_STAND:
			return continue_last_stand()
	return ERR_INVALID_PARAMETER


# --- Last Stand -----------------------------------------------------------------------

## Leaves the current run without ending it: the Campaign keeps its checkpoint,
## a Last Stand keeps its slot. Continue resumes either.
func suspend_active_run() -> Error:
	if campaign.resolving_encounter:
		return ERR_BUSY
	if is_active():
		if current is TownHub:
			checkpoint()
			if campaign.last_save_error != OK:
				return campaign.last_save_error
		elif data.stand and last_stand:
			var error := campaign.store_last_stand(last_stand)
			if error != OK:
				return error
	data = null
	wallet = null
	campaign.active_attempt = null
	return OK


## A fresh Last Stand: 0 Money, full HP, the Hideout starting loadout and three-shot
## volleys. Nothing carries over from the Campaign. A suspended Last Stand is ended
## first and its statistics recorded.
func start_last_stand() -> Error:
	if not BuildConfig.allows_last_stand() or "last_stand" not in campaign.data.profile.unlock_flags:
		return ERR_UNAUTHORIZED
	var loadout := StartingLoadout.new(campaign.data.profile, campaign.current_rank(), campaign.data.campaign.starting_loadout)
	if not loadout.problem.is_empty():
		return ERR_INVALID_DATA
	var error := suspend_active_run()
	if error != OK:
		return error
	var previous := campaign.data.last_stand
	if previous and previous.encounters_completed > 0:
		var ended := LastStandRun.new(last_stand_config, previous)
		ended.from_dict(previous.current_encounter.get("stand", {}))
		ended.cycle = maxi(ended.cycle, previous.difficulty)
		campaign.finish_last_stand(previous, ended.summary())
	var state := LastStandState.new()
	state.revolver = str(loadout.revolver.id)
	# The personal best is saved as the run goes; remember the record to beat.
	state.statistics["best_before"] = campaign.data.profile.last_stand_personal_best
	active_mode = GameMode.LAST_STAND
	last_stand = state
	data = RunData.new()
	bind_wallet()
	data.stand = LastStandRun.new(last_stand_config, state)
	data.max_trinket = duel_config.max_trinket
	data.economy = economy
	data.revolver = loadout.revolver.duplicate(true) as RevolverData
	data.pouch = loadout.pouch
	data.starting_tricks = loadout.tricks
	rng.randomize()
	data.run_seed = rng.seed
	data.stand.plan_cycle(rng)
	setup_stand_cycle()
	UiSfxPlayer.cue(self, &"ride_out")
	show_town()
	return OK


## Resumes the suspended Last Stand exactly where it was saved (town, fight or
## pending reward). There is no retry: a defeat ends the run.
func continue_last_stand() -> Error:
	if not BuildConfig.allows_last_stand():
		return ERR_UNAUTHORIZED
	if active_mode == GameMode.LAST_STAND and is_active():
		return OK
	if not campaign.data.last_stand:
		return ERR_DOES_NOT_EXIST
	var error := suspend_active_run()
	if error != OK:
		return error
	var state := campaign.data.last_stand.duplicate(true) as LastStandState
	active_mode = GameMode.LAST_STAND
	last_stand = state
	var stand := LastStandRun.new(last_stand_config, state)
	var saved := state.current_encounter
	if campaign.storage.valid_campaign_checkpoint(saved) and stand.from_dict(saved.get("stand")):
		var chapter := stand.build_chapter()
		if chapter.roster_problem().is_empty():
			restore_run(saved, chapter, stand)
			if is_active():
				return OK
	rebuild_stand(state)
	return OK if is_active() else FAILED


## A Last Stand saved without a usable run snapshot: rebuild it from the slot's
## fields at the start of its cycle.
func rebuild_stand(state: LastStandState) -> void:
	data = RunData.new()
	bind_wallet()
	data.stand = LastStandRun.new(last_stand_config, state)
	data.stand.cycle = maxi(1, state.difficulty)
	data.max_trinket = duel_config.max_trinket
	data.economy = economy
	var revolver := DuelCatalog.revolver_for_id(state.revolver)
	data.revolver = (revolver if revolver else DuelCatalog.DEFAULT_REVOLVER).duplicate(true)
	data.pouch.clear()
	for id in state.pouch:
		var bullet := DuelCatalog.bullet_by_id(id)
		if bullet:
			data.pouch.append(bullet)
	if data.pouch.is_empty():
		data.pouch = DuelCatalog.starting_pouch()
	data.starting_tricks = StartingLoadout.resolve_tricks(state.tricks, campaign.data.profile)
	if data.starting_tricks.is_empty():
		data.starting_tricks = DuelCatalog.STARTING_TRICKS.duplicate()
	for id in state.owned_trinkets:
		if TrinketManager.ITEMS.has(StringName(id)):
			data.owned_trinkets.append(StringName(id))
	for id in state.equipped_trinkets:
		if StringName(id) in data.owned_trinkets:
			data.equipped_trinkets.append(StringName(id))
	data.max_hp = maxi(1, state.max_hp)
	data.hp = clampi(state.hp, 1, data.max_hp)
	data.money = state.money
	rng.randomize()
	data.run_seed = rng.seed
	data.stand.plan_cycle(rng)
	setup_stand_cycle()
	show_town()


## Points the run at the stand's current cycle and resets per-cycle progress.
func setup_stand_cycle() -> void:
	var stand := data.stand
	var chapter := stand.build_chapter()
	data.chapter = chapter
	data.lieutenants = chapter.lieutenant_pool.duplicate()
	data.total_hunt_stages = chapter.total_hunt_stages
	data.hunt_stage = 1
	data.regular_bounty_wins = 0
	data.boss_completed = false
	data.defeated_lieutenant_ids.clear()
	data.defeated_enemies.clear()
	data.showdown_roster_ids.clear()
	data.current_offers.clear()
	data.offer_objectives.clear()
	data.offers_generated = false
	stand.state.difficulty = stand.cycle
	# Rank unlocks earned so far join the next cycle's Gunsmith and pools.
	snapshot_eligibility()
	refresh_shop_stock()


## After the Boss's reward: the next cycle, harder and with a new plan.
func advance_stand_cycle() -> void:
	data.stand.cycle += 1
	data.stand.plan_cycle(rng)
	setup_stand_cycle()


## One Last Stand victory: Hunt XP (cycle multiplier), statistics, Money, then
## the usual reward screen. Saved together at the reward checkpoint.
func finish_stand_victory(contract: BountyData, health: int, progress: ObjectiveProgress, duel: Duel, objective_complete: bool) -> void:
	var stand := data.stand
	data.completed_ids.append(contract.id)
	last_stand.encounters_completed = mini(GameLimits.MAX_SAFE_INT, last_stand.encounters_completed + 1)
	campaign.pay_last_stand_xp(last_stand, contract.enemy.tier, false, data)
	stand.add_stat("encounters_cleared")
	stand.remember(contract.enemy)
	var payout := data.contract_reward(contract)
	payout += duel.trinkets.trigger(&"badge", duel.turn)
	if objective_complete:
		payout += progress.objective.bonus_money
	if not earn_money(payout):
		payout = 0
	stand.add_stat("money_earned", payout)
	if contract == data.chapter.gang_leader:
		stand.add_stat("bosses_defeated")
		stand.add_stat("cycles_completed")
		data.boss_completed = true
	elif contract in data.lieutenants:
		stand.add_stat("elites_defeated")
	complete_hunt(contract, health, payout, progress, duel)


## Defeat ends a Last Stand for good: statistics and personal bests are saved,
## the run's Money and inventory are discarded, Hunt XP and unlocks stay.
func end_last_stand(screen: CombatScreen) -> void:
	var summary := data.stand.summary()
	var previous_best := int(last_stand.statistics.get("best_before", campaign.data.profile.last_stand_personal_best))
	summary["previous_best"] = previous_best
	summary["personal_best"] = maxi(previous_best, last_stand.encounters_completed)
	summary["defeated_by"] = data.final_opponent
	summary["elapsed"] = floori(data.elapsed_seconds)
	data.status = RunData.Status.DEFEAT
	campaign.finish_last_stand(last_stand, summary)
	data.stand.final_summary = summary
	data.money = 0
	money_changed.emit(0)
	last_stand = null
	campaign.resolving_encounter = false
	run_finished.emit(data)
	screen.handoff_music_to_result = true
	show_result(false)


## Writes the Last Stand slot: the run snapshot plus its summary fields, with
## the profile, in one save.
func save_stand_state(state: Dictionary) -> void:
	var slot := last_stand
	slot.current_encounter = JSON.parse_string(JSON.stringify(state))
	slot.money = data.money
	slot.hp = data.hp
	slot.max_hp = data.max_hp
	slot.difficulty = data.stand.cycle
	slot.revolver = str(data.revolver.id)
	slot.pouch = PackedStringArray(data.pouch.map(func(b: BulletDefinition) -> String: return str(b.id)))
	slot.tricks = PackedStringArray(data.starting_tricks.map(func(t: TrickDefinition) -> String: return String(t.get_id())))
	slot.owned_trinkets = PackedStringArray(data.owned_trinkets.map(func(id: StringName) -> String: return String(id)))
	slot.equipped_trinkets = PackedStringArray(data.equipped_trinkets.map(func(id: StringName) -> String: return String(id)))
	campaign.resolving_encounter = false
	campaign.last_save_error = campaign.store_last_stand(slot)


func save_last_stand() -> Error:
	if active_mode != GameMode.LAST_STAND or not last_stand:
		return ERR_UNAVAILABLE
	if data and data.stand and current is TownHub:
		checkpoint()
		return campaign.last_save_error
	return campaign.store_last_stand(last_stand)


## Records one Last Stand victory and pays its Hunt XP (scaled by difficulty)
## in the same save. Returns the XP paid, or -1 outside an active Last Stand.
func win_last_stand_encounter(tier: EnemyDefinition.Tier) -> int:
	if active_mode != GameMode.LAST_STAND or not last_stand:
		return -1
	if last_stand.encounters_completed >= GameLimits.MAX_SAFE_INT:
		return -1
	last_stand.encounters_completed += 1
	return campaign.reward_last_stand_encounter(last_stand, tier)


## Last Stand reward offers: permanently unlocked rounds only, drawn with the
## profile's rarity weights. Empty when nothing is eligible. Nothing is added
## to the Last Stand pouch until the player picks one.
func last_stand_ammunition_offers(profile: RewardProfile = null, count := 3) -> Array[BulletDefinition]:
	return AmmunitionRewards.draw(rng, profile, campaign.collection.last_stand_ammunition(), count)


## A permanently unlocked trinket the Last Stand does not own yet, or null.
func last_stand_trinket_offer(profile: RewardProfile = null) -> TrinketData:
	var owned: Array = Array(last_stand.owned_trinkets) if last_stand else []
	if data and data.stand:
		owned.append_array(data.owned_trinkets.map(func(id: StringName) -> String: return String(id)))
	return TrinketManager.draw(rng, campaign.collection.last_stand_trinkets(), owned, profile)


func activate_campaign() -> bool:
	if active_mode == GameMode.LAST_STAND:
		if last_stand and save_last_stand() != OK:
			return false
		last_stand = null
		if data and data.stand:
			data = null
			wallet = null
	active_mode = GameMode.CAMPAIGN
	return true


# --- Story Campaign -------------------------------------------------------------------

## A Campaign is unfinished while it is running or either checkpoint is saved.
func has_unfinished_campaign() -> bool:
	return (active_mode == GameMode.CAMPAIGN and is_active()) or campaign.unfinished_chapter() != null


## New or Replay Campaign: Chapter 1, 0 Money, the Hideout starting loadout.
## Unlocks, Hunt XP and Hunt Rank are kept. Replacing an unfinished Campaign
## needs confirmed; otherwise returns ERR_ALREADY_EXISTS and changes nothing.
## Story intros replay from Chapter 1; tutorial completion stays on the profile.
func new_campaign(confirmed := false) -> Error:
	if campaign.chapters.is_empty():
		return ERR_UNAVAILABLE
	if has_unfinished_campaign() and not confirmed:
		return ERR_ALREADY_EXISTS
	if campaign.resolving_encounter:
		return ERR_BUSY
	return OK if start_chapter(campaign.chapters[0], true) else FAILED


## Continue Campaign from the current chapter entry checkpoint.
func continue_campaign() -> Error:
	if active_mode == GameMode.CAMPAIGN and is_active():
		return OK
	if not campaign.data.campaign.checkpoint.is_empty():
		if not activate_campaign():
			return FAILED
		resume_campaign()
		return OK if is_active() else FAILED
	return retry_chapter()


## Restores the chapter checkpoint: that moment's Money, HP, inventory and
## progress. The luck is new each time: bounties, shop stock and fights are
## rolled again. After several defeats in the chapter the Doctor lends Max HP.
## Hunt XP, Hunt Rank and unlocks stay as they are now, and encounters
## already paid in this Campaign pay no XP again.
func retry_chapter() -> Error:
	var entry := campaign.data.campaign.chapter_checkpoint
	if entry.is_empty() or not campaign.find_chapter(entry.get("chapter", "")):
		return ERR_DOES_NOT_EXIST
	if is_active() or campaign.resolving_encounter:
		return ERR_BUSY
	if not activate_campaign():
		return FAILED
	campaign.count_attempt()
	reroll_entry(entry)
	var helped := campaign.help_due(entry, economy)
	if helped:
		entry["help"] = int(entry.get("help", 0)) + economy.retry_help_max_hp
		entry.max_hp = int(entry.get("max_hp", duel_config.max_hp)) + economy.retry_help_max_hp
		entry.hp = int(entry.hp) + economy.retry_help_max_hp
	retry_helped = helped
	campaign.data.campaign.checkpoint = entry.duplicate(true)
	campaign.data.emit_changed()
	resume_campaign()
	return OK if is_active() else FAILED


## Gives a chapter entry fresh luck. Derived from the previous seed, so quitting
## and continuing after a retry still shows the same bounties and stock.
func reroll_entry(entry: Dictionary) -> void:
	var fresh := RandomNumberGenerator.new()
	fresh.seed = hash("%s/%d" % [entry.rng, campaign.data.profile.total_attempts])
	# Neighbouring seeds start with near-identical rolls; step past them.
	for i in 8:
		fresh.randi()
	entry.rng = str(fresh.state)
	entry.offers = []
	entry.objectives = {}
	entry["reroll"] = true


## Back to the Hideout without losing anything: the town is checkpointed and
## Continue Campaign resumes it. Only offered from the town.
func return_to_menu(town: TownHub = null) -> Error:
	if not is_active() or not (current is TownHub):
		return ERR_UNAVAILABLE
	if town and not router.is_current(town):
		return ERR_UNAVAILABLE
	checkpoint()
	if campaign.last_save_error != OK:
		return campaign.last_save_error
	data = null
	wallet = null
	campaign.active_attempt = null
	show_hideout()
	return OK


## Starts a fresh Campaign at this chapter. The story starts at Chapter 1
## (new_campaign); later chapters are for tests and debugging.
func start_run(chapter_id: StringName = &"") -> void:
	var chapter := campaign.find_chapter(chapter_id) if chapter_id else campaign.preferred_chapter()
	start_chapter(chapter)


func start_chapter(chapter: ChapterData, fresh_campaign := false) -> bool:
	if not chapter or chapter not in campaign.chapters or chapter.id not in campaign.data.profile.unlocked_chapter_ids:
		return false
	if not chapter.roster_problem().is_empty():
		push_error("%s: %s" % [chapter.display_name, chapter.roster_problem()])
		return false
	var loadout := StartingLoadout.new(campaign.data.profile, campaign.current_rank(), campaign.data.campaign.starting_loadout)
	if not loadout.problem.is_empty() or not activate_campaign():
		return false
	if is_active():
		abandon_run(false)
	campaign.begin_new_campaign()
	if fresh_campaign:
		var profile := campaign.data.profile
		for story_chapter in campaign.chapters:
			var milestone := ChapterIntroScreen.seen_id(story_chapter)
			var milestone_index := profile.completed_onboarding_milestones.find(milestone)
			if milestone_index >= 0:
				profile.completed_onboarding_milestones.remove_at(milestone_index)
	var previous := data
	data = RunData.new()
	## test trinket
	#data.owned_trinkets.assign(TrinketManager.ITEMS.keys())
	bind_wallet()
	data.max_trinket = duel_config.max_trinket
	snapshot_eligibility()
	data.revolver = loadout.revolver.duplicate(true) as RevolverData
	data.chapter = chapter
	data.economy = economy
	data.pouch = loadout.pouch
	data.campaign_trick_progression = fresh_campaign
	data.starting_tricks = DuelCatalog.STARTING_TRICKS.duplicate() if fresh_campaign else loadout.tricks
	data.total_hunt_stages = chapter.total_hunt_stages
	# A first Campaign teaches Chapter 1 with a light bandolier: Commons and one Wild.
	data.tutorial = chapter == campaign.chapters[0] and not CampaignTutorial.is_complete(campaign.data.profile)
	if data.tutorial:
		CampaignTutorial.pack_starting_bandolier(data)
	rng.randomize()
	data.run_seed = rng.seed
	data.lieutenants = chapter.lieutenant_pool.duplicate()
	campaign.begin_attempt(data)
	UiSfxPlayer.cue(self, &"ride_out")
	refresh_shop_stock()
	checkpoint()
	enter_chapter()
	if previous and previous.hp != data.hp:
		hp_changed.emit(data.hp)
	return true


## Ends the live run. A defeat keeps the chapter checkpoint for Retry / Continue.
func close_run(keep_chapter_checkpoint := false) -> void:
	data.money = 0
	campaign.data.campaign.checkpoint.clear()
	if not keep_chapter_checkpoint:
		campaign.data.campaign.chapter_checkpoint.clear()
	money_changed.emit(0)


## Leaves an active run without finishing it; it counts as a defeat.
func abandon_run(to_hideout := true) -> void:
	if not is_active():
		return
	data.active_contract = null
	data.active_objective = null
	data.status = RunData.Status.DEFEAT
	close_run(true)
	run_finished.emit(data)
	if to_hideout:
		show_hideout()


func can_pay(price: int) -> bool:
	return wallet.can_pay(price)


func pay(price: int) -> bool:
	return wallet.pay(price)


func earn_money(amount: int) -> bool:
	return wallet.earn(amount)


func set_hp(health: int) -> void:
	if health == data.hp:
		return
	data.hp = health
	hp_changed.emit(health)


## Plays the transaction's cue, or a dry click when it was refused.
func sound(ok: bool, cue: StringName = &"") -> bool:
	UiSfxPlayer.cue(self, cue if ok else &"ui_denied")
	return ok


# --- Town services -------------------------------------------------------------------

func refresh_shop_trinket() -> void:
	# The Gunsmith sells unlocked items only: buying never unlocks anything.
	var pool := TrinketManager.ITEMS.values().filter(
		func(item: TrinketData) -> bool: return String(item.id) in data.eligible_trinket_ids and (data.stand or campaign.collection.chapter_allows(item, data.chapter)))
	if data.stand:
		data.shop_trinket = TrinketManager.random_unowned(data, rng, pool)
	else:
		data.shop_trinket = TrinketManager.campaign_draw(rng, pool, data.owned_trinkets)
	data.shop_trinket_sold = false


func refresh_shop_stock() -> void:
	refresh_shop_trinket()
	data.shop_stock.clear()
	# Chapter limits apply to the Gunsmith too, whatever is permanently unlocked.
	var eligible := DuelCatalog.ammunition_for_ids(data.eligible_ammunition_ids).filter(data.chapter.allows_ammunition)
	for rarity: BulletDefinition.Rarity in STOCK_COUNTS:
		var pool: Array[BulletDefinition] = []
		for bullet in eligible:
			if bullet.rarity == rarity:
				pool.append(bullet)
		for i in mini(STOCK_COUNTS[rarity], pool.size()):
			var offer := AmmunitionOffer.new()
			offer.bullet = pool.pop_at(rng.randi_range(0, pool.size() - 1))
			offer.price = economy.ammunition_prices[rarity]
			data.shop_stock.append(offer)


## Rounds packed past the bandolier capacity wait in town instead (a starting
## or legacy pouch, a reward or a purchase can own more than it carries).
func fit_bandolier() -> void:
	for bullet in data.loadout_rounds().slice(data.pouch_capacity):
		data.set_packed_quantity(bullet, data.packed_quantity(bullet) - 1)


func open_gunsmith(shop: Gunsmith) -> void:
	shop.display(data, selection_allowed)
	shop.purchase_requested.connect(try_buy_selection.bind(shop))
	shop.engraving_requested.connect(try_buy_engraving.bind(shop))


## The gunsmith only acts while it is the open service of the town currently shown.
func active_shop(shop: Gunsmith) -> bool:
	var town := current as TownHub
	return town != null and shop != null and town.services.get_child_count() > 0 and town.services.get_child(0) == shop


## Whether these items may be bought together, money aside: each round is in
## today's stock and unsold, listed once, and within its copy limit counting the
## rest of the selection; the trinket is on the shelf and not owned yet.
func selection_allowed(offers: Array[AmmunitionOffer], trinket: bool) -> bool:
	if trinket and (data.shop_trinket == null or data.shop_trinket_sold or data.shop_trinket.id in data.owned_trinkets):
		return false
	var copies := {}
	for i in offers.size():
		var offer := offers[i]
		if offer == null or offer not in data.shop_stock or offer.sold or offers.find(offer) != i:
			return false
		copies[offer.bullet.id] = copies.get(offer.bullet.id, 0) + 1
		if not data.can_add_copies(offer.bullet, copies[offer.bullet.id]):
			return false
	return true


func selection_price(offers: Array[AmmunitionOffer], trinket: bool) -> int:
	var price := economy.price_of_trinket(data.shop_trinket) if trinket else 0
	for offer in offers:
		price += offer.price
	return price


func can_buy_selection(offers: Array[AmmunitionOffer], trinket: bool) -> bool:
	return (trinket or not offers.is_empty()) and selection_allowed(offers, trinket) and can_pay(selection_price(offers, trinket))


## Buys the whole selection in one payment, or nothing. Rounds join the master
## pouch and are packed while the bandolier has room; the rest wait in town.
func try_buy_selection(offers: Array[AmmunitionOffer], trinket: bool, shop: Gunsmith) -> bool:
	if not active_shop(shop) or not can_buy_selection(offers, trinket) or not pay(selection_price(offers, trinket)):
		return sound(false)
	for offer in offers:
		offer.sold = true
		data.pouch.append(offer.bullet)
	if trinket:
		data.owned_trinkets.append(data.shop_trinket.id)
		data.shop_trinket_sold = true
	fit_bandolier()
	refresh_town()
	return sound(true, &"trinket_purchase" if trinket and offers.is_empty() else &"purchase")


func can_buy_engraving(slot: int) -> bool:
	return slot in data.engravable_slots() and can_pay(economy.engraving_price)


## Engraves the round in this pouch slot for money: the same +1 as the reward card.
func try_buy_engraving(slot: int, shop: Gunsmith) -> bool:
	if not active_shop(shop) or not can_buy_engraving(slot) or not pay(economy.engraving_price):
		return sound(false)
	data.engrave(slot)
	refresh_town()
	return sound(true, &"purchase")


func can_buy_trinket() -> bool:
	return can_buy_selection([], true)


func buy_trinket(shop: Gunsmith) -> bool:
	return try_buy_selection([], true, shop)


func can_buy_ammunition(offer: AmmunitionOffer) -> bool:
	return can_buy_selection([offer], false)


func try_buy_ammunition(offer: AmmunitionOffer, shop: Gunsmith) -> bool:
	return try_buy_selection([offer], false, shop)


func can_buy_treatment(treatment: TreatmentData) -> bool:
	return treatment in Doctor.TREATMENTS and data.hp < data.max_hp and can_pay(treatment.price)


func try_buy_treatment(treatment: TreatmentData, town: TownHub) -> bool:
	if not router.is_current(town) or town.current_service != TownHub.Service.DOCTOR:
		return false
	if not can_buy_treatment(treatment) or not pay(treatment.price):
		return sound(false)
	set_hp(data.max_hp if treatment.full_recovery else mini(data.max_hp, data.hp + treatment.healing))
	refresh_town()
	return sound(true, &"heal")


# --- Bounties ----------------------------------------------------------------------------

func generate_offers() -> void:
	data.offer_objectives.clear()
	data.current_offers.clear()
	data.offers_generated = true
	# The tutorial's first two bounties are fixed: Drifter, then Rustler.
	if data.tutorial and data.regular_bounty_wins < CampaignTutorial.FIGHTS.size() - 1:
		var wanted := CampaignTutorial.FIGHTS[data.regular_bounty_wins]
		for contract in data.chapter.contract_pool:
			if contract.id == wanted:
				data.current_offers.append(contract)
				return
	# Preparation ends after the configured hunts; only the showdown remains.
	if data.regular_bounty_wins >= data.chapter.regular_limit:
		return
	# Last Stand Elites and Bosses are mandatory: no regular offers meanwhile.
	if data.stand and data.stand.next_step(data) != LastStandConfig.Encounter.REGULAR:
		return
	var pool: Array[BountyData] = []
	var enemies: Array[StringName] = [data.chapter.gang_leader.enemy.get_id()]
	for chosen in data.lieutenants:
		enemies.append(chosen.enemy.get_id())
	@warning_ignore("integer_division")
	var band := mini(2, (data.hunt_stage - 1) / 2)
	var weights: Dictionary = data.chapter.difficulty_weights[band]
	for contract in data.chapter.contract_pool:
		var enemy_id := contract.enemy.get_id()
		if contract.contract_type != BountyData.ContractType.REGULAR or data.hunt_stage < contract.first_stage:
			continue
		if contract.last_stage > 0 and data.hunt_stage > contract.last_stage:
			continue
		if contract.selection_weight * weights.get(contract.difficulty, 0.0) <= 0:
			continue
		if enemy_id not in enemies:
			pool.append(contract)
			enemies.append(enemy_id)
	if data.stand:
		pool = data.stand.filter_offers(pool)
	while offered.size() < 3 and not pool.is_empty():
		var candidates: Array[BountyData] = []
		for contract in pool:
			if contract.enemy.get_id() not in data.defeated_enemies:
				candidates.append(contract)
		if candidates.is_empty():
			candidates.assign(pool)
		var chances := PackedFloat32Array()
		for contract in candidates:
			chances.append(contract.selection_weight * weights.get(contract.difficulty, 0.0))
		var chosen := candidates[rng.rand_weighted(chances)]
		data.current_offers.append(chosen)
		pool.erase(chosen)
	generate_objectives()


## Optional objectives for regular offers, checked against the run's loadout
## and the shared combat rules, without building a combat scene.
func generate_objectives() -> void:
	for contract in offered:
		if contract in data.lieutenants or contract.contract_type in [BountyData.ContractType.BOSS, BountyData.ContractType.LIEUTENANT] or rng.randf() >= 0.5:
			continue
		var compatible: Array[BountyObjectiveData] = []
		for objective in objectives:
			if objective.eligible_for(contract.enemy, data.pouch, data.revolver, data.starting_tricks, duel_config):
				compatible.append(objective)
		if not compatible.is_empty():
			data.offer_objectives[contract.id] = compatible[rng.randi_range(0, compatible.size() - 1)]


func select_contract(contract: BountyData, town: TownHub) -> void:
	if not router.is_current(town) or data.active_contract or data.status != RunData.Status.ACTIVE:
		return
	# Reject stale board signals before constructing an encounter.
	var showdown := contract == data.chapter.gang_leader
	if not data.can_hunt(contract) or not data.has_valid_ammo_count():
		return
	if showdown:
		var next := campaign.find_chapter(data.chapter.next_chapter_id)
		if next and not next.roster_problem().is_empty():
			push_error("%s: %s" % [next.display_name, next.roster_problem()])
			return
	checkpoint({}, contract.id)
	begin_encounter(contract)


func begin_encounter(contract: BountyData) -> void:
	var showdown := contract == data.chapter.gang_leader
	data.active_contract = contract
	UiSfxPlayer.cue(self, &"showdown_started" if showdown else &"contract_accepted")
	var group: Array[EnemyDefinition] = []
	if showdown:
		# The boss and its bodyguards, then any surviving lieutenants, up to three.
		data.showdown_roster_ids.clear()
		group = contract.group()
		for member in data.showdown_roster():
			if member == contract:
				data.showdown_roster_ids.append(member.id)
			elif group.size() < 3:
				group.append(member.enemy)
				data.showdown_roster_ids.append(member.id)
	else:
		# Standalone hunts field the Veteran variant where it applies (the main
		# enemy only); the showdown above always uses base stats.
		group = contract.group(data.encounter_enemy(contract))
	var seed_value := rng.randi()
	var screen := COMBAT.instantiate() as CombatScreen
	screen.enemy_sprites.regular_poses = preload("res://ui/combat/regular_enemy_art.gd").for_encounter(data, contract)
	var scenery := data.chapter.boss_background if showdown else data.chapter.regular_background
	if scenery:
		var backdrop := screen.get_node("Background") as TextureRect
		backdrop.texture = scenery
		backdrop.material = data.chapter.boss_sky if showdown else data.chapter.regular_sky
	screen.scene_tint = data.chapter.scene_tint
	screen.campaign = campaign
	screen.cylinder_spin_count = campaign.current_spin_count
	screen.configure_group(group, data.hp, data.max_hp, data.loadout_rounds(), seed_value)
	bind_combat(screen, contract)
	if showdown and not data.stand and play_story:
		screen.opening_dialogue = data.chapter.before_boss
	router.show(screen)
	if not data.stand and CampaignTutorial.SKIPPED not in campaign.data.profile.completed_onboarding_milestones:
		tutorial().attach_combat(screen, contract.id, data.tutorial or status_tutorial_due(contract))


func status_tutorial_due(contract: BountyData) -> bool:
	return not data.stand and data.chapter.id == &"chapter_02" and contract.id == CampaignTutorial.STATUS_FIGHT \
		and CampaignTutorial.STATUS_COMPLETE not in campaign.data.profile.completed_onboarding_milestones


## Configures the encounter's Duel before the screen enters the tree.
func bind_combat(screen: CombatScreen, contract: BountyData) -> void:
	var duel: Duel = screen.get_node("Duel")
	duel.config = duel_config
	duel.revolver = data.revolver
	duel.tricks = data.starting_tricks
	duel.trick_loadout_locked = true
	var objective: BountyObjectiveData = data.offer_objectives.get(contract.id)
	if objective:
		data.active_objective = ObjectiveProgress.new()
		data.active_objective.track(objective, duel)
		var tracker := OBJECTIVE_TRACKER.instantiate()
		screen.get_node("%ObjectiveSlot").add_child(tracker)
		tracker.display(data.active_objective)
	duel.starting_trinkets.clear()
	duel.trinkets.equipped.assign(data.equipped_trinkets)
	screen.combat_finished.connect(finish_combat.bind(screen), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	duel.combo_resolved.connect(record_run_combo.bind(screen))


func record_run_combo(combo: ComboDefinition, screen: CombatScreen) -> void:
	if not router.is_current(screen) or not is_active() or not combo:
		return
	data.combo_activations[combo.id] = data.combo_activations.get(combo.id, 0) + 1


func finish_combat(won: bool, remaining_hp: int, pouch: Array[BulletDefinition], screen: CombatScreen) -> void:
	if not router.is_current(screen) or not data.active_contract:
		return
	campaign.resolving_encounter = true
	var contract := data.active_contract
	var duel := screen.duel
	var opponent_index := duel.target_index if won else duel.acting_index
	data.final_opponent = duel.enemies[opponent_index].definition.title if duel.has_enemy(opponent_index) else data.encounter_enemy(contract).title
	var progress := data.active_objective
	data.active_contract = null
	data.active_objective = null
	var objective_complete := false
	if progress:
		progress.finish(won)
		objective_complete = progress.status == ObjectiveProgress.Status.COMPLETE
	var health := clampi(remaining_hp, 0, data.max_hp)
	var reserved := data.loadout_rounds(true)
	data.pouch = pouch.duplicate()
	data.pouch.append_array(reserved)
	if data.stand:
		if won:
			finish_stand_victory(contract, health, progress, duel, objective_complete)
		else:
			set_hp(health)
			end_last_stand(screen)
		return
	var grants: BossUnlocks
	if won:
		var showdown := contract == data.chapter.gang_leader
		if showdown:
			grants = BossUnlocks.new(data, campaign.data.profile)
		data.completed_ids.append(contract.id)
		campaign.reward_encounter(data, contract, objective_complete)
		var payout := data.contract_reward(contract)
		payout += duel.trinkets.trigger(&"badge", duel.turn)
		if objective_complete:
			payout += progress.objective.bonus_money
		if not earn_money(payout):
			payout = 0
		if showdown:
			# Campaign bosses bypass complete_hunt and its Flask recovery.
			health = mini(data.max_hp, health + duel.trinkets.trigger(&"flask", duel.turn))
			data.boss_completed = true
			var next := campaign.find_chapter(data.chapter.next_chapter_id)
			if next:
				var farewell := data.chapter.after_boss
				var beaten := data.chapter
				var rewards := boss_choices(beaten)
				campaign.complete_chapter(data.chapter, data)
				data.chapter = next
				campaign.setup_chapter_spin_count(next)
				campaign.data.campaign.selected_chapter_id = next.id
				data.hunt_stage = 1
				data.total_hunt_stages = next.total_hunt_stages
				data.regular_bounty_wins = 0
				data.boss_completed = false
				data.defeated_lieutenant_ids.clear()
				data.defeated_enemies.clear()
				data.showdown_roster_ids.clear()
				data.lieutenants = next.lieutenant_pool.duplicate()
				data.offers_generated = false
				# The Doctor's help was for the chapter just finished.
				data.max_hp -= data.chapter_help
				data.chapter_help = 0
				health = mini(health, data.max_hp)
				# Beating a boss always raises max HP (and heals as much).
				data.max_hp += RewardRules.BOSS_MAX_HP
				set_hp(mini(data.max_hp, health + RewardRules.BOSS_MAX_HP))
				refresh_shop_stock()
				fit_bandolier()
				generate_offers()
				# Commit the win (and the boss reward still to pick) before the
				# player can leave during a story scene.
				var pending := reward_pending(contract, rewards, 0, payout, null, null, true)
				pending.reveal = grants.collect(data, campaign, beaten)
				checkpoint(pending)
				var reward := open_boss_reward.bind(beaten, rewards, payout, pending.reveal)
				if play_story and farewell:
					screen.show_boss_dialogue(farewell).finished.connect(func() -> void: reward.call(), CONNECT_ONE_SHOT)
				else:
					reward.call()
				return
		else:
			complete_hunt(contract, health, payout, progress, duel)
			return
	set_hp(health)
	data.status = RunData.Status.VICTORY if won else RunData.Status.DEFEAT
	if not won:
		data.help_next = campaign.record_chapter_defeat(economy)
	close_run(not won)
	campaign.resolving_encounter = false
	run_finished.emit(data)
	var finale := grants.collect(data, campaign, data.chapter) if grants else {}
	if won and play_story and data.chapter.after_boss:
		show_story(data.chapter.after_boss, show_result.bind(true, finale))
	else:
		screen.handoff_music_to_result = true
		show_result(won, finale)


## A regular or lieutenant hunt was won: advance the stage and show its reward.
func complete_hunt(contract: BountyData, health: int, payout: int, progress: ObjectiveProgress, duel: Duel) -> void:
	data.defeated_enemies.append(contract.enemy.get_id())
	if contract in data.lieutenants and contract.id not in data.defeated_lieutenant_ids:
		data.defeated_lieutenant_ids.append(contract.id)
	elif contract != data.chapter.gang_leader:
		data.regular_bounty_wins += 1
	if status_tutorial_due(contract):
		campaign.data.profile.completed_onboarding_milestones.append(CampaignTutorial.STATUS_COMPLETE)
	if data.tutorial and contract.id == CampaignTutorial.FIGHTS[-1]:
		complete_tutorial()
		tutorial_done_note = true
	data.hunt_stage += 1
	data.current_offers.clear()
	data.offer_objectives.clear()
	data.offers_generated = false
	# Automatic recovery is optional (EconomyData); the Flask always applies.
	var recovery := economy.bounty_recovery_hp if economy.bounty_recovery_enabled else 0
	recovery += duel.trinkets.trigger(&"flask", duel.turn)
	set_hp(mini(health + recovery, data.max_hp))
	show_reward(contract, data.hp - health, payout, progress)


func enter_chapter() -> void:
	var chapter := data.chapter
	if play_story and chapter.intro and not ChapterIntroScreen.has_seen(campaign.data.profile, chapter):
		show_story(chapter.intro, finish_chapter_intro.bind(chapter))
	else:
		show_town()


func show_story(story: ChapterIntro, continuation: Callable) -> void:
	var screen := CHAPTER_INTRO.instantiate() as ChapterIntroScreen
	screen.intro = story
	screen.finished.connect(func() -> void:
		if router.is_current(screen) and data:
			continuation.call(), CONNECT_ONE_SHOT)
	router.show(screen)


func finish_chapter_intro(chapter: ChapterData) -> void:
	ChapterIntroScreen.mark_seen(campaign.data.profile, chapter)
	campaign.data.emit_changed()
	show_town()


func tutorial() -> CampaignTutorial:
	if not tutorial_coach:
		tutorial_coach = TUTORIAL.instantiate() as CampaignTutorial
		add_child(tutorial_coach)
		tutorial_coach.skip_requested.connect(skip_tutorial)
	tutorial_coach.profile = campaign.data.profile
	return tutorial_coach


## The tutorial was won (Quickdraw beaten): it never runs again for this profile.
func complete_tutorial() -> void:
	CampaignTutorial.mark_complete(campaign.data.profile)
	if data:
		data.tutorial = false
	campaign.data.emit_changed()


## Skip tutorial: lessons stop, the board offers every bounty again. The
## bandolier and rewards stay exactly as they are.
func skip_tutorial() -> void:
	var milestones := campaign.data.profile.completed_onboarding_milestones
	if CampaignTutorial.SKIPPED not in milestones:
		campaign.data.profile.completed_onboarding_milestones.append(CampaignTutorial.SKIPPED)
	if CampaignTutorial.STATUS_COMPLETE not in milestones:
		campaign.data.profile.completed_onboarding_milestones.append(CampaignTutorial.STATUS_COMPLETE)
	if data and not data.tutorial:
		campaign.data.emit_changed()
		return
	complete_tutorial()
	if not data:
		return
	data.offers_generated = false
	if current is TownHub:
		show_town()


## Reward eligibility for this run: permanent unlocks as they stand now.
func snapshot_eligibility() -> void:
	var query := campaign.collection
	data.eligible_ammunition_ids.clear()
	data.eligible_trinket_ids.clear()
	for bullet: BulletDefinition in query.unlocked_items(Collection.Kind.AMMUNITION):
		data.eligible_ammunition_ids.append(str(bullet.id))
	for item: TrinketData in query.unlocked_items(Collection.Kind.TRINKET):
		data.eligible_trinket_ids.append(String(item.id))


func bind_wallet() -> void:
	wallet = RunWallet.new(data)
	wallet.money_changed.connect(money_changed.emit)


func save_before_quit() -> void:
	if active_mode == GameMode.LAST_STAND:
		var error := save_last_stand()
		if error != OK:
			push_warning("Could not save Last Stand: %s" % error_string(error))
	elif current is TownHub:
		checkpoint()

const CHECKPOINT_COUNTS := ["regular_bounty_wins", "hunt_stage", "hp", "money",
	"money_earned", "xp_encounters"]
const CHECKPOINT_LISTS := ["defeated_lieutenant_ids", "defeated_enemies", "completed_ids",
	"owned_trinkets", "equipped_trinkets"]

func checkpoint(pending := {}, encounter: StringName = &"") -> void:
	if not is_active():
		return
	var state := run_snapshot(pending, encounter)
	if data.stand:
		if active_mode == GameMode.LAST_STAND and last_stand:
			save_stand_state(state)
		return
	if active_mode != GameMode.CAMPAIGN:
		return
	# Campaign progress is committed only once, when entering a chapter.
	# Keep permanent progression saves independent from the run snapshot.
	if campaign.data.campaign.chapter_checkpoint.get("chapter", "") == data.chapter.id:
		campaign.resolving_encounter = false
		return
	# A pending boss choice belongs to the next chapter entry until claimed.
	if not pending.get("boss", false):
		state = run_snapshot({}, &"")
	campaign.data.campaign.checkpoint = state.duplicate(true)
	campaign.data.campaign.chapter_checkpoint = state.duplicate(true)
	campaign.resolving_encounter = false
	campaign.data.emit_changed()


## Everything needed to rebuild the run at this moment (both modes).
func run_snapshot(pending: Dictionary, encounter: StringName) -> Dictionary:
	var state := {"chapter": data.chapter.id, "encounter": encounter, "max_hp": data.max_hp,
		"seed": str(data.run_seed), "rng": str(rng.state), "pending": pending,
		"pouch": data.pouch.map(func(b: BulletDefinition): return str(b.id)), "engravings": data.engraving_levels(), "tutorial": data.tutorial,
		"reserved_ammo": data.loadout_rounds(true).map(func(b: BulletDefinition): return str(b.id)),
		"assigned_elites": true, "lieutenants": data.lieutenants.map(func(target: BountyData): return target.id),
		"campaign_trick_progression": data.campaign_trick_progression, "help": data.chapter_help,
		"combos": data.combo_activations, "new_tricks": data.new_trick_ids, "new_ammo": data.new_ammunition_ids,
		"ranks": data.ranks_gained.map(func(rank: HunterRankData): return rank.id),
		"revolver": data.revolver.id, "tricks": data.starting_tricks.map(func(t: TrickDefinition): return t.get_id()),
		"eligible": data.eligible_ammunition_ids, "xp": data.xp_breakdown,
		"eligible_trinkets": data.eligible_trinket_ids, "new_trinkets": data.new_trinket_ids, "new_revolvers": data.new_revolver_ids,
		"elapsed": data.elapsed_seconds, "stock": [], "offers": [], "objectives": {},
		"shop_item": data.shop_trinket.id if data.shop_trinket else "", "sold": data.shop_trinket_sold}
	for field in CHECKPOINT_COUNTS + CHECKPOINT_LISTS:
		state[field] = data.get(field)
	for offer in data.shop_stock:
		state.stock.append([str(offer.bullet.id), offer.sold])
	for contract in data.current_offers:
		state.offers.append(contract.id)
		if data.offer_objectives.has(contract.id):
			state.objectives[contract.id] = data.offer_objectives[contract.id].id
	if data.stand:
		state["stand"] = data.stand.to_dict(data)
	return state


func open_campaign() -> void:
	var state := campaign.data.campaign.checkpoint
	if not state.is_empty():
		if not campaign.find_chapter(state.get("chapter", "")):
			state.clear()
			campaign.data.campaign.chapter_checkpoint.clear()
			campaign.data.emit_changed()
		elif not state.has("revolver"):
			# Older checkpoints derived equipment from the Hideout loadout.
			# Capture it before the player can edit equipment for future runs.
			var loadout := StartingLoadout.new(campaign.data.profile, campaign.current_rank(), campaign.data.campaign.starting_loadout)
			state.revolver = loadout.revolver.id
			state.tricks = loadout.tricks.map(func(t: TrickDefinition): return t.get_id())
			campaign.data.emit_changed()
	show_hideout()


func resume_campaign() -> void:
	if active_mode != GameMode.CAMPAIGN:
		return
	var entry := campaign.data.campaign.chapter_checkpoint
	if not entry.is_empty():
		var latest := campaign.data.campaign.checkpoint
		campaign.data.campaign.checkpoint = entry.duplicate(true)
		if latest.get("chapter", "") == entry.chapter and latest.has("tricks"):
			campaign.data.campaign.checkpoint.tricks = latest.tricks.duplicate()
	var state := campaign.data.campaign.checkpoint
	if state.is_empty():
		show_hideout()
		return
	var chapter := campaign.find_chapter(state.get("chapter", ""))
	if not chapter:
		show_hideout()
		return
	restore_run(state, chapter)


## Rebuilds the run from a snapshot (run_snapshot) in the given chapter and
## shows where it was: the town, the fight, or the pending reward.
func restore_run(state: Dictionary, chapter: ChapterData, stand: LastStandRun = null) -> void:
	data = RunData.new()
	data.stand = stand
	data.chapter_help = int(state.get("help", 0))
	data.help_note = retry_helped
	retry_helped = false
	if stand:
		data.boss_completed = bool(state.stand.get("boss_completed", false))
	data.chapter = chapter
	data.economy = economy
	data.total_hunt_stages = chapter.total_hunt_stages
	data.max_hp = int(state.get("max_hp", data.max_hp))
	data.run_seed = int(state.seed)
	data.lieutenants = chapter.lieutenant_pool.duplicate()
	for id: String in state.combos:
		data.combo_activations[id] = int(state.combos[id])
	data.new_ammunition_ids = PackedStringArray(state.new_ammo)
	data.new_trick_ids = PackedStringArray(state.new_tricks)
	for id: String in state.ranks:
		var rank := campaign.find_rank(id)
		if rank and rank not in data.ranks_gained:
			data.ranks_gained.append(rank)
	rng.state = int(state.rng)
	data.max_trinket = duel_config.max_trinket
	var revolver := DuelCatalog.revolver_for_id(state.revolver)
	data.revolver = (revolver if revolver else DuelCatalog.DEFAULT_REVOLVER).duplicate(true)
	data.campaign_trick_progression = state.get("campaign_trick_progression", false)
	if data.campaign_trick_progression:
		data.starting_tricks = StartingLoadout.resolve_tricks(PackedStringArray(state.tricks), campaign.data.profile)
	else:
		data.starting_tricks = StartingLoadout.restore_tricks(PackedStringArray(state.tricks), campaign.data.profile)
	if data.starting_tricks.is_empty():
		data.starting_tricks = DuelCatalog.STARTING_TRICKS.duplicate()
	data.eligible_ammunition_ids = PackedStringArray(state.eligible)
	# Checkpoints from before trinket unlocks: take the profile's unlocks now.
	if state.has("eligible_trinkets"):
		data.eligible_trinket_ids = PackedStringArray(state.eligible_trinkets)
	else:
		for item: TrinketData in campaign.collection.unlocked_items(Collection.Kind.TRINKET):
			data.eligible_trinket_ids.append(String(item.id))
	data.new_trinket_ids = PackedStringArray(state.get("new_trinkets", []))
	data.new_revolver_ids = PackedStringArray(state.get("new_revolvers", []))
	data.elapsed_seconds = state.elapsed
	for source: String in state.xp:
		data.xp_breakdown[source] = int(state.xp[source])
	for field in CHECKPOINT_COUNTS:
		data.set(field, int(state[field]))
	for field in CHECKPOINT_LISTS:
		var list: Array = data.get(field)
		list.assign(state[field])
	if BuildConfig.is_demo:
		data.owned_trinkets = data.owned_trinkets.filter(func(id): return id in TrinketManager.ITEMS)
		data.equipped_trinkets = data.equipped_trinkets.filter(func(id): return id in data.owned_trinkets)
	# Earlier saves drew different elites into these same chapter threshold slots.
	if not state.has("assigned_elites"):
		var previous := data.defeated_lieutenant_ids.duplicate()
		data.defeated_lieutenant_ids.clear()
		for i in mini(state.lieutenants.size(), data.lieutenants.size()):
			if state.lieutenants[i] in previous:
				data.defeated_lieutenant_ids.append(data.lieutenants[i].id)
	else:
		for id in data.defeated_lieutenant_ids.duplicate():
			if not data.lieutenants.any(func(elite: BountyData): return elite.id == id):
				data.defeated_lieutenant_ids.erase(id)
	data.pouch.clear()
	for id: String in state.pouch:
		var bullet := DuelCatalog.bullet_by_id(id)
		if bullet:
			data.pouch.append(bullet)
	if data.pouch.is_empty():
		data.pouch = DuelCatalog.starting_pouch()
	data.restore_engravings(state.get("engravings", []))
	data.tutorial = bool(state.get("tutorial", false)) and not stand and not CampaignTutorial.is_complete(campaign.data.profile)
	for id in state.get("reserved_ammo", []):
		var bullet := DuelCatalog.bullet_by_id(str(id))
		if bullet:
			data.set_packed_quantity(bullet, data.packed_quantity(bullet) - 1)
	# Older saves may have fewer packed rounds than the current minimum.
	for bullet in data.loadout_rounds(true):
		if data.loadout_rounds().size() >= BountyRun.MIN_POUCH:
			break
		data.set_packed_quantity(bullet, data.packed_quantity(bullet) + 1)
	if data.pouch.size() < BountyRun.MIN_POUCH:
		data.pouch.append_array(DuelCatalog.starting_pouch().slice(data.pouch.size(), BountyRun.MIN_POUCH))
	var reroll := bool(state.get("reroll", false)) and not stand
	for row: Array in ([] if reroll else state.stock):
		var offer := AmmunitionOffer.new()
		offer.bullet = DuelCatalog.bullet_by_id(row[0])
		if not offer.bullet:
			continue
		offer.price = economy.ammunition_prices[offer.bullet.rarity]
		offer.sold = row[1]
		data.shop_stock.append(offer)
	data.shop_trinket = TrinketManager.ITEMS.get(StringName(state.shop_item))
	data.shop_trinket_sold = state.sold
	if reroll:
		refresh_shop_stock()
	elif not stand and not data.shop_trinket_sold and data.shop_trinket and data.shop_trinket.id in data.owned_trinkets:
		refresh_shop_trinket()
	bind_wallet()
	if not stand:
		campaign.active_attempt = data
		campaign.setup_chapter_spin_count(chapter)
	var pending: Dictionary = state.pending
	if not stand and pending.get("boss", false):
		for beaten in campaign.chapters:
			if beaten.gang_leader and beaten.gang_leader.id == pending.contract:
				var reveal: Variant = pending.get("reveal", {})
				# Presentation data is optional. Never block a saved reward on it.
				if not reveal is Dictionary or not campaign.storage.valid_strings(reveal.get("entries", [])) or not reveal.get("next", "") is String:
					reveal = {}
				open_boss_reward(beaten, parse_choices(pending.options, beaten), int(pending.money), reveal)
				return
	var reward_contracts := chapter.contract_pool + data.lieutenants
	if stand and chapter.gang_leader:
		reward_contracts.append(chapter.gang_leader)
	# The pending choice can belong to a contract removed from this chapter.
	if not BuildConfig.is_demo and not pending.is_empty() and not reward_contracts.any(func(b: BountyData): return b.id == pending.contract):
		for file in ResourceLoader.list_directory("res://run/contracts"):
			if file.get_basename() == pending.contract and file.get_extension() == "tres":
				reward_contracts.append(load("res://run/contracts".path_join(file)))
	for contract in reward_contracts:
		if pending.get("contract", "") == contract.id:
			var options := parse_choices(pending.options)
			var progress: ObjectiveProgress
			for objective in objectives:
				if objective.id == pending.objective:
					progress = ObjectiveProgress.new()
					progress.objective = objective
					progress.status = int(pending.objective_status) as ObjectiveProgress.Status
					break
			open_reward(contract, pending.recovered, options, int(pending.money),
				TrinketManager.ITEMS.get(StringName(pending.item)), progress)
			return
	for id: String in state.offers:
		for contract in chapter.contract_pool:
			if contract.id == id:
				data.current_offers.append(contract)
				break
		for objective in objectives:
			if state.objectives.get(id, "") == objective.id:
				data.offer_objectives[StringName(id)] = objective
				break
	data.offers_generated = not offered.is_empty() or data.regular_bounty_wins >= chapter.regular_limit
	# Resume the selected fight from its saved entry RNG and loadout.
	var encounter_id: StringName = state.get("encounter", "")
	if not encounter_id.is_empty():
		for contract in chapter.contract_pool + data.lieutenants + [chapter.gang_leader]:
			if contract.id == encounter_id and data.can_hunt(contract):
				begin_encounter(contract)
				return
	if not stand and data.hunt_stage == 1:
		enter_chapter()
	else:
		show_town()
