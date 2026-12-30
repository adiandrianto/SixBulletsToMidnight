extends SceneTree

# Covers: flat bullet values, Wild in pair and triple combos, contributing Jackpot TP,
# Phantom look-back and Combo Discipline.
var failures := 0
var checks := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func B(id: int) -> BulletDefinition:
	return DuelCatalog.bullet_by_id(str(id))

func fresh(ids: Array) -> Duel:
	var d := Duel.new()
	root.add_child(d)
	d.pouch = DuelCatalog.starting_pouch()
	d.start(preload("uid://dyj3bjf1q5m24"), 40, 1)  # res://data/enemies/chapter 1/drifter.tres
	d.enemy_hp = 100
	d.enemy_block = 0
	d.hp = 20
	d.tp = 0
	for i in 6:
		d.ammo.chambers[i].modifier = Chamber.Modifier.NORMAL
		d.ammo.chambers[i].bullet = RoundInstance.new(B(ids[i])) if i < ids.size() and ids[i] > 0 else null
	d.debug_next_chamber = 0
	d.spin()
	d.begin_shot_sequence()
	return d

func titles(d: Duel) -> Array:
	var result := []
	for shot in d.combos.recent:
		result.append(shot.combo.title if shot.combo else "")
	return result

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var probe := Duel.new()
	check(not "volley_shot_strength" in probe, "Volley multiplier removed")
	probe.free()
	# Flat values: what the bullet says is what lands.
	var d := fresh([1])
	d.fire_next_shot()
	check(d.enemy_hp == 97, "Standard deals 3")
	d = fresh([3])
	d.fire_next_shot()
	check(d.block == 4, "Guard gives 4 block")
	d = fresh([4])
	d.fire_next_shot()
	check(d.hp == 23, "Recovery heals 3")
	d = fresh([5])
	d.fire_next_shot()
	check(d.tp == 1, "Focus gives 1 TP")
	d = fresh([1, 1, 1])
	for i in 3:
		d.fire_next_shot()
	var critical: ComboDefinition = preload("uid://q54503neh1bf")  # res://data/combos/AAA.tres
	var critical_bonus := roundi(3 * (critical.amount if critical.amount > 0 else 100) / 100.0)
	check(d.enemy_hp == 100 - 3 - (3 + 2) - (3 + critical_bonus), "AAA = 3, 3+Double Tap, 3+Critical Shot bonus")
	check(preload("uid://c8f0xa0an3xxw").title == "Quick Load", "Quick Load title")  # res://data/tricks/quick_load.tres

	# Wild stands in for a missing category.
	d = fresh([1, 8, 10])
	for i in 3:
		d.fire_next_shot()
	check(titles(d) == ["", "", "Patch Up"], "A, R, Wild completes a pair, not a triple")
	d = fresh([1, 1, 10])
	for i in 3:
		d.fire_next_shot()
	check(titles(d)[2] == "Critical Shot", "A, A, Wild completes Critical Shot")
	d = fresh([8, 8, 10])
	for i in 3:
		d.fire_next_shot()
	check(titles(d)[2] == "Miracle Cure", "R, R, Wild completes Miracle Cure")
	d = fresh([1, 3, 4])
	for i in 3:
		d.fire_next_shot()
	check(titles(d) == ["", "Double Tap", ""], "Two Attacks and a Guard make only a pair")

	# Jackpot pays when it contributes, not only as the final shot.
	d = fresh([19, 1, 0])
	for i in 3:
		d.fire_next_shot()
	check(titles(d)[1] == "Double Tap" and d.tp == 0, "Two attacks do not earn Jackpot TP")
	d = fresh([19, 1, 1])
	for i in 3:
		d.fire_next_shot()
	check(titles(d) == ["", "", "Critical Shot"] and d.tp == 2, "A contributing Jackpot pays once per turn")
	d = fresh([1, 1, 19])
	for i in 3:
		d.fire_next_shot()
	check(d.tp == 2, "Jackpot as final shot still pays")
	# Venom (Special) then Jackpot: no combo starts with a Special.
	d = fresh([10, 19])
	d.fire_next_shot()
	d.fire_next_shot()
	check(d.tp == 0, "Jackpot outside any resolved combo pays nothing")

	# Phantom looks back past other Phantoms.
	d = fresh([1, 18, 18])
	for i in 3:
		d.fire_next_shot()
	check(d.enemy_hp == 100 - 14 and d.previous.id == 1, "Two Phantoms repeat Standard and trigger Critical Shot")
	d = fresh([18])
	d.previous = null
	d.fire_next_shot()
	check(d.enemy_hp == 100, "Phantom with nothing to copy does nothing")

	# Combo Discipline and the retired objective.
	var discipline := preload("uid://cpwo28u0sxtbh") as BountyObjectiveData  # res://objectives/combo_discipline.tres
	check(discipline.title == "Combo Discipline" and discipline.target == 5, "Combo Discipline definition")
	d = fresh([1, 1, 1])
	var progress := ObjectiveProgress.new()
	progress.track(discipline, d)
	for i in 3:
		d.fire_next_shot()
	check(progress.progress == 2 and progress.status == ObjectiveProgress.Status.ACTIVE, "Two distinct combos tracked")
	d.combo_resolved.emit(preload("uid://q54503neh1bf"))  # res://data/combos/AAA.tres
	check(progress.progress == 2, "A repeated combo type does not count again")
	d.combo_resolved.emit(preload("uid://smffciexp6j5"))  # res://data/combos/GGG.tres
	d.combo_resolved.emit(preload("res://data/combos/BB.tres"))
	check(progress.progress == 4 and progress.status == ObjectiveProgress.Status.ACTIVE, "Four distinct combos leave Combo Discipline active")
	d.combo_resolved.emit(preload("res://data/combos/FF.tres"))
	check(progress.status == ObjectiveProgress.Status.COMPLETE, "Fifth distinct combo completes Combo Discipline")

	# Intel is gone from contracts and run state.
	check(not "intelligence_reward" in BountyData.new() and not "intelligence" in RunData.new(), "Intel removed")

	lethal_volleys()
	economy_and_roster()
	await contract_restart()

	for child in root.get_children():
		child.free()
	print("Rule changes: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func fresh_against(enemy: EnemyDefinition, ids: Array, player_hp: int, enemy_hp: int) -> Duel:
	var d := Duel.new()
	root.add_child(d)
	d.pouch = DuelCatalog.starting_pouch()
	d.start(enemy, 40, 1)
	d.hp = player_hp
	d.enemy_hp = enemy_hp
	for i in 6:
		d.ammo.chambers[i].modifier = Chamber.Modifier.NORMAL
		d.ammo.chambers[i].bullet = RoundInstance.new(B(ids[i])) if i < ids.size() and ids[i] > 0 else null
	d.debug_next_chamber = 0
	d.spin()
	return d

func lethal_volleys() -> void:
	# Bug 1: Duelist counter drops the hunter to 0; later Recovery rounds must not revive.
	var d := fresh_against(preload("uid://d3hr3v8hvhwww"), [1, 4, 4], 2, 45)  # res://data/enemies/chapter 3/duelist.tres
	d.resolve_spin()
	check(d.state == Duel.State.DEFEAT and d.hp == 0 and d.combos.recent.size() == 1, "Hunter downed mid-volley stays down and the volley stops")
	# Combo healing cannot revive either.
	d = fresh_against(preload("uid://d3hr3v8hvhwww"), [1, 3, 4], 2, 45)  # res://data/enemies/chapter 3/duelist.tres
	d.resolve_spin()
	check(d.state == Duel.State.DEFEAT and d.hp == 0, "No combo heal from 0 HP")
	# Bug 3: no shots after a lethal hit, but the lethal shot's combo still resolves.
	d = fresh_against(preload("uid://dyj3bjf1q5m24"), [1, 1, 1], 40, 1)  # res://data/enemies/chapter 1/drifter.tres
	d.resolve_spin()
	check(d.state == Duel.State.VICTORY and d.combos.recent.size() == 1, "Volley stops after the enemy falls")
	d = fresh_against(preload("uid://dyj3bjf1q5m24"), [1, 1, 1], 40, 9)  # res://data/enemies/chapter 1/drifter.tres
	d.resolve_spin()
	check(d.state == Duel.State.VICTORY and d.combos.recent.size() == 3 and d.combos.recent[2].combo != null and d.combos.recent[2].combo.title == "Critical Shot", "Lethal shot still resolves its own combo")
	var golden := preload("uid://5dduu6y1lupf") as BountyObjectiveData  # res://objectives/golden.tres
	d = fresh_against(preload("uid://dyj3bjf1q5m24"), [1, 1, 1], 40, 1)  # res://data/enemies/chapter 1/drifter.tres
	for chamber in d.ammo.chambers:
		chamber.modifier = Chamber.Modifier.GOLDEN
	var progress := ObjectiveProgress.new()
	progress.track(golden, d)
	d.resolve_spin()
	check(progress.progress == 1, "Objectives cannot be farmed on a defeated enemy")

func economy_and_roster() -> void:
	var chapter := preload("uid://cxx0jvg3xf7ix") as ChapterData  # res://campaign/chapters/chapter_01.tres
	var economy := preload("uid://cwqhm18bsmpaj") as EconomyData  # res://run/economy/default_economy.tres
	check(chapter.contract_pool.size() == 4 and chapter.lieutenant_pool.size() == 1, "Chapter 1 roster")
	var run := RunData.new()
	run.chapter = chapter
	run.economy = economy
	var top_regular := 0
	var ids: Array[StringName] = []
	var enemies: Array[EnemyDefinition] = []
	for contract in chapter.contract_pool:
		check(contract.enemy.bounty > 0 and run.contract_reward(contract) == contract.enemy.bounty, "%s pays its enemy's bounty" % contract.id)
		top_regular = maxi(top_regular, contract.enemy.bounty)
		check(contract.contract_type != BountyData.ContractType.LIEUTENANT, "%s is a regular contract" % contract.id)
		ids.append(contract.id)
		enemies.append(contract.enemy)
	for contract in chapter.lieutenant_pool:
		check(run.contract_reward(contract) == contract.enemy.bounty and contract.enemy.bounty > top_regular, "%s elite out-pays every regular" % contract.id)
		check(contract.id not in ids and contract.enemy not in enemies, "%s lieutenant ID is distinct from regular contracts" % contract.id)
		ids.append(contract.id)
	check(run.contract_reward(chapter.gang_leader) == chapter.gang_leader.enemy.bounty and chapter.gang_leader.enemy.bounty > top_regular and chapter.gang_leader.id not in ids, "Gang Leader pays its bounty and is distinct")
	var difficulties := {}
	for contract in chapter.lieutenant_pool:
		difficulties[contract.id] = contract.difficulty
	check(difficulties == {&"quickdraw": "Medium"}, "Lieutenant difficulty follows threat")
	var originals := ["drifter", "rustler", "dusty_pete", "sodbuster_sam"]
	for id in originals:
		check(StringName(id) in ids, "Existing regular %s preserved" % id)
	check(economy.ammunition_prices[BulletDefinition.Rarity.RARE] == 250 and economy.removal_price == 40 and economy.trinket_prices[BulletDefinition.Rarity.RARE] == 450, "Run Money prices")
	check(preload("uid://cpwo28u0sxtbh").bonus_money == 50, "Combo Discipline pays $50")  # res://objectives/combo_discipline.tres

func contract_restart() -> void:
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.configure_encounter(preload("uid://dyj3bjf1q5m24"), 30, 40, DuelCatalog.starting_pouch(), 7)  # res://data/enemies/chapter 1/drifter.tres
	root.add_child(screen)
	await process_frame
	check(not screen.get_node("%Restart").visible, "Restart hidden during bounty contracts")
	screen.duel.hp = 5
	screen.request_restart()
	check(screen.duel.hp == 5, "Restart request ignored during bounty contracts")
	screen.queue_free()
	await process_frame
