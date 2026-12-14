extends Node
## Group bounties: a contract's escorts join its enemy in one encounter.
## Chapter 3's Silver Tongue fights beside his twin Quicksilver; Chapter 4's
## Marshal of Ash brings two Ash Deputies to the showdown.

const SILVER := preload("res://run/contracts/silver_tongue.tres")
const MARSHAL := preload("res://data/bosses/marshal_of_ash/marshal_of_ash_contract.tres")
const BOUNTY_CARD := preload("res://run/bounty_card.tscn")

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
	groups()
	await bounty_card()
	await encounters()
	print("Group bounties: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)

func titles(members: Array) -> Array:
	return members.map(func(e: EnemyDefinition) -> String: return e.title)

func groups() -> void:
	check(titles(SILVER.group()) == ["Silver Tongue", "Quicksilver"], "Silver Tongue fights with Quicksilver")
	check(SILVER.display_name == "Silver Tongue & Quicksilver", "The twins share one bounty name")
	check(titles(MARSHAL.group()) == ["Marshal Ezekiel Ash", "Ash Deputy", "Ash Deputy"], "The Marshal brings two deputies")
	check(MARSHAL.display_name == "Marshal Ezekiel Ash", "The Marshal's bounty keeps his name")
	var crowded := BountyData.new()
	crowded.enemy = SILVER.enemy
	crowded.escorts.assign([SILVER.enemy, SILVER.enemy, SILVER.enemy])
	check(crowded.group().size() == 3, "An encounter never exceeds three enemies")
	var veteran := SILVER.enemy.duplicate() as EnemyDefinition
	check(SILVER.group(veteran)[0] == veteran and SILVER.group(veteran)[1] == SILVER.escorts[0], "A Veteran variant replaces only the main enemy")
	for chapter_path in ["res://campaign/chapters/chapter_03.tres", "res://campaign/chapters/chapter_04.tres"]:
		var chapter := load(chapter_path) as ChapterData
		var ids := (chapter.contract_pool + chapter.lieutenant_pool).map(func(c: BountyData) -> StringName: return c.id)
		check(&"quicksilver" not in ids and &"ash_deputy" not in ids, "%s: escorts never get bounties of their own" % chapter.id)

func bounty_card() -> void:
	var card := BOUNTY_CARD.instantiate() as BountyCard
	add_child(card)
	card.display(SILVER)
	await get_tree().process_frame
	check(card.name_label.text == "Silver Tongue & Quicksilver", "The bounty card names both twins")
	check(card.health_point_label.text == "HP %d + %d" % [SILVER.enemy.max_hp, SILVER.escorts[0].max_hp], "The bounty card lists both HP pools")
	check("With Quicksilver" in card.tooltip_text, "The tooltip names the escort")
	card.queue_free()

func encounters() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	var manager: RunManager = game.get_node("RunManager")
	(manager.current.get_node("%StartHunt") as Button).pressed.emit()
	await get_tree().process_frame
	var run := manager.data

	run.chapter = manager.campaign.chapters[2]
	var silver: BountyData = run.chapter.lieutenant_pool.filter(func(c: BountyData) -> bool: return c.id == &"silver_tongue").front()
	manager.begin_encounter(silver)
	var combat := manager.current as CombatScreen
	check(combat and titles(combat.duel.enemies.map(func(f: EnemyCombatant) -> EnemyDefinition: return f.definition)) == ["Silver Tongue", "Quicksilver"],
		"The Silver Tongue hunt fields both twins")
	if combat:
		var duel := combat.duel
		duel.enemies[0].hp = 0
		check(not duel.all_defeated() and duel.living_enemies().size() == 1, "One twin down leaves the other standing")
		duel.enemies[1].hp = 0
		check(duel.all_defeated(), "Both twins down ends the fight")

	run.chapter = manager.campaign.chapters[3]
	run.lieutenants = run.chapter.lieutenant_pool.duplicate()
	run.defeated_lieutenant_ids.assign(run.lieutenants.map(func(l: BountyData) -> StringName: return l.id))
	manager.begin_encounter(run.chapter.gang_leader)
	combat = manager.current as CombatScreen
	check(combat and combat.duel.enemies.size() == 3 and combat.duel.enemies[0].definition == MARSHAL.enemy
		and combat.duel.enemies[1].definition.title == "Ash Deputy" and combat.duel.enemies[2].definition.title == "Ash Deputy",
		"The Marshal's showdown fields him first, then his two deputies")
	check(run.showdown_roster_ids.size() == 1 and run.showdown_roster_ids[0] == &"marshal_of_ash",
		"Deputies are not lieutenants in the showdown roster")

	game.free()
	fixture.clean()
