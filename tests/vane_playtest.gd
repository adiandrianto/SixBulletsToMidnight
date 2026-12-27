extends CombatScreen
## Run with F6 for a standalone Jackpot build against all three phases.

const VANE := preload("res://data/bosses/final_undertaker/final_undertaker.tres")
const WILDER := preload("res://data/bullets/wilder.tres")

func initialize_run() -> void:
	current_seed = seed_source.randi()
	restart()

func restart() -> void:
	run = BountyRun.new()
	run.pouch.resize(BountyRun.MIN_POUCH)
	run.pouch.fill(WILDER)
	duel.pouch = run.pouch
	launch(VANE, duel.max_hp, current_seed)

func refresh_result() -> void:
	if duel.state != Duel.State.VICTORY or not result_revealed:
		super.refresh_result()
	elif not dialogs.is_open():
		var result := dialogs.open("Tobias Vane defeated")
		result.line("Turn %d   ·   HP %d / %d" % [duel.turn, duel.hp, duel.max_hp])
		result.button(result.body, "Retry same seed", restart)
		result.button(result.body, "New fight", initialize_run)
