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
	variant.portrait = preload("uid://co4g25d6r10hx")  # res://ui/enemy.png
	card.display(CONTRACT, 0, true, 0, variant)
	check(card.portrait.texture == variant.portrait, "Bounty card ignores the encounter variant portrait")
	var enemy_count := check_portraits("res://data/enemies")
	check(enemy_count == 16, "Expected all 16 enemy resources to be checked")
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
