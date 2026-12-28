extends Node

const CARD := preload("uid://ctec7cyga7aum")  # res://run/bounty_card.tscn
const CONTRACT := preload("uid://rpc313uuxtxd")  # res://run/contracts/drifter.tres

var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("run_checks")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func run_checks() -> void:
	var card := CARD.instantiate() as BountyCard
	card.display(CONTRACT)
	add_child(card)
	check(card.portrait.texture == CONTRACT.enemy.portrait, "Bounty card ignores its enemy portrait")
	var variant := CONTRACT.enemy.duplicate() as EnemyDefinition
	const ELITE_SPRITE := preload("res://assets/enemy_1.png")
	variant.portrait = ELITE_SPRITE
	card.display(CONTRACT, 0, true, 0, variant)
	check(card.portrait.texture == variant.portrait, "Bounty card ignores the encounter variant portrait")
	variant.tier = EnemyDefinition.Tier.ELITE
	variant.portrait = BountyCard.PortraitArt.SILHOUETTE
	variant.pose_idle = null
	var bust := BountyCard.PortraitArt.for_contract(CONTRACT, variant, RunData.new()) as AtlasTexture
	check(bust != null and bust.atlas == ELITE_SPRITE, "Elite poster needs the shared combat sprite")
	var enemy_count := check_portraits("res://data/enemies")
	check(enemy_count == 37, "Expected 36 chapter enemies and one escort, found %d" % enemy_count)
	card.queue_free()
	await get_tree().process_frame
	print("Bounty portrait checks: %d, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)

func check_portraits(directory: String) -> int:
	var count := 0
	for filename in DirAccess.get_files_at(directory):
		if filename.ends_with(".tres"):
			var enemy := load(directory.path_join(filename)) as EnemyDefinition
			check(enemy != null and enemy.portrait != null, "%s needs a portrait" % filename)
			count += 1
	for child in DirAccess.get_directories_at(directory):
		count += check_portraits(directory.path_join(child))
	return count
