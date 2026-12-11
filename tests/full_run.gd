extends SceneTree

# Seeded end-to-end hunts through the real bounty path: RunManager, bounty board,
# 40 HP duels, rewards, town and the gang leader. A simple bot plays every duel.
#
# The suite checks invariants, not balance: every duel ends, victory or defeat
# fires exactly once, ammunition is never duplicated or lost, the board is never
# empty, and replaying a seed reproduces the identical hunt. Win/loss results are
# printed for information only, so tuning numbers never breaks this test.

const SEEDS := [4, 17, 91]
const TURN_LIMIT := 60
const REROLL := preload("uid://p841mij68rn2")  # res://data/tricks/chamber_reroll.tres

var failures := 0
var checks := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var summaries := PackedStringArray()
	for seed_value: int in SEEDS:
		var first: Array = await play(seed_value)
		var second: Array = await play(seed_value)
		check(not first.is_empty() and first == second, "Seed %d replays the identical hunt" % seed_value)
		summaries.append("seed %d: %s" % [seed_value, first.back() if not first.is_empty() else "no result"])
	print("Full run outcomes (informational) · ", " · ".join(summaries))
	print("Full run invariants: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

## Rerolls an empty or Focus chamber when possible, like a cautious player.
func prepare(duel: Duel) -> void:
	if not duel.can_use(REROLL):
		return
	for chamber in duel.ammo.chambers:
		if chamber.bullet == null or chamber.bullet.definition.category == BulletDefinition.Category.FOCUS:
			duel.use_skill(REROLL)
			duel.target(false, chamber.index)
			return

## Every runtime round sits in exactly one pile, and every pouch round is present.
func check_ownership(duel: Duel, pouch_size: int) -> void:
	var seen := {}
	var permanent := 0
	var rounds: Array[RoundInstance] = []
	rounds.append_array(duel.ammo.draw_pile)
	rounds.append_array(duel.ammo.discard)
	for round in duel.ammo.hand:
		if round:
			rounds.append(round)
	for chamber in duel.ammo.chambers:
		if chamber.bullet:
			rounds.append(chamber.bullet)
	var unique := true
	for round in rounds:
		unique = unique and not seen.has(round)
		seen[round] = true
		if not round.temporary:
			permanent += 1
	check(unique and permanent == pouch_size, "Ammunition is never duplicated or lost")

## Plays one full hunt. Returns a transcript used to compare replays.
func play(seed_value: int) -> Array:
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	root.add_child(game)
	await process_frame
	var runs: RunManager = game.get_node("RunManager")
	runs.start_run()
	# Re-seed after start so the board, shop, rewards and duel seeds all replay.
	runs.rng.seed = seed_value
	runs.data.run_seed = seed_value
	runs.data.lieutenants = runs.data.chapter.lieutenant_pool.duplicate()
	runs.data.offers_generated = false
	runs.refresh_shop_stock()
	runs.show_town()
	var transcript := []
	var duels := 0
	while runs.data.status == RunData.Status.ACTIVE and duels < 10:
		duels += 1
		var town := runs.current as TownHub
		check(town != null, "Each duel starts from the town")
		if town == null:
			break
		var data := runs.data
		var boss_ready := data.hunt_stage > data.total_hunt_stages
		check(boss_ready or not runs.offered.is_empty(), "The bounty board is never empty")
		var contract: BountyData = data.chapter.gang_leader if boss_ready else runs.offered[0]
		town.contract_selected.emit(contract)
		var screen := runs.current as CombatScreen
		var duel := screen.duel
		# Skip the opening banner: cancel its pending await and prepare at once.
		screen.turn_banner_seconds = 0.0
		screen.spin_seconds = 0.0
		screen.result_delay_seconds = 0.0
		screen.wait_for_sounds = false
		screen.turn_sequence_id += 1
		duel.prepare_turn()
		var events := {"terminal": 0, "reported": 0}
		duel.state_changed.connect(func(state: Duel.State) -> void:
			if state in [Duel.State.VICTORY, Duel.State.DEFEAT]:
				events.terminal += 1)
		screen.combat_finished.connect(func(_won: bool, _hp: int, _pouch: Array[BulletDefinition]) -> void: events.reported += 1)
		while duel.state == Duel.State.PLAYER_PREPARATION and duel.turn < TURN_LIMIT:
			check_ownership(duel, duel.pouch.size())
			prepare(duel)
			check(duel.spin(), "Spin is accepted in preparation")
		var won := duel.state == Duel.State.VICTORY
		check(duel.state in [Duel.State.VICTORY, Duel.State.DEFEAT], "%s duel ends within %d turns" % [contract.id, TURN_LIMIT])
		check(events.terminal == 1, "%s duel reaches victory or defeat exactly once" % contract.id)
		transcript.append([contract.id, duel.turn, duel.hp, duel.enemy_hp, duel.logs.duplicate()])
		await process_frame
		await process_frame
		check(events.reported == 1, "%s result is reported to the run exactly once" % contract.id)
		if runs.current is RewardScreen:
			check(won and contract != data.chapter.gang_leader, "Rewards follow regular victories only")
			(runs.current as RewardScreen).choice_requested.emit(0)
			transcript.append([data.money, data.hp, data.hunt_stage, data.pouch.size()])
		elif runs.current is RunResult:
			check(data.status != RunData.Status.ACTIVE, "The hunt ends on defeat or the boss")
			break
	var result := runs.data.status
	transcript.append("%s at stage %d after %d duels" % ["victory" if result == RunData.Status.VICTORY else "defeat", runs.data.hunt_stage, duels])
	check(result != RunData.Status.ACTIVE, "Every hunt finishes")
	game.queue_free()
	await process_frame
	fixture.clean()
	return transcript
