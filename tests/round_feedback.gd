extends SceneTree

## Guard / heal / focus round feedback and status-gain feedback: text, pulse
## and sound appear, and presentation never changes combat values.

const SCENE := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn
const CUES := preload("uid://cjq78xxlpf4ym")  # res://ui/combat_cues.tres

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func bullet(title: String) -> BulletDefinition:
	for item in DuelCatalog.BULLETS:
		if item.title == title:
			return item
	return null

func make_screen(cues: CombatCueSet) -> CombatScreen:
	var screen := SCENE.instantiate() as CombatScreen
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	screen.combat_cues = cues
	root.add_child(screen)
	return screen

# Loads the first three chambers and fires them from chamber 1.
func volley(screen: CombatScreen, titles: Array[String]) -> void:
	var d := screen.duel
	d.prepare_turn()
	for i in titles.size():
		screen.debug.set_slot(d.ammo, i, bullet(titles[i]))
	d.debug_next_chamber = 0
	d.spin()
	await process_frame

func played_streams(feedback: CombatCueFeedback) -> Array[AudioStream]:
	var streams: Array[AudioStream] = []
	for player in feedback.players:
		if player.stream:
			streams.append(player.stream)
	return streams

func label_texts(feedback: CombatCueFeedback) -> PackedStringArray:
	var texts := PackedStringArray()
	for label in feedback.labels:
		texts.append(label.text)
	return texts

func run() -> void:
	var drifter := preload("uid://dyj3bjf1q5m24") as EnemyDefinition  # res://data/enemies/chapter 1/drifter.tres
	# Same seed and chambers with and without feedback: identical combat.
	var plain := make_screen(null)
	var shown := make_screen(CUES)
	await process_frame
	var shots: Array[ShotRecord] = []
	shown.duel.shot_resolved.connect(func(shot: ShotRecord, _c: ComboDefinition) -> void: shots.append(shot))
	for screen in [plain, shown]:
		screen.launch(drifter, 20, 7)
		screen.duel.hp = 10
		screen.duel.tp = 0
		await volley(screen, ["Guard Round", "Recovery Round", "Focus Round"])
	var a := plain.duel
	var b := shown.duel
	check(a.hp == b.hp and a.tp == b.tp and a.block == b.block and a.enemy_hp == b.enemy_hp and a.logs == b.logs, "Feedback never changes combat values")
	check(plain.cue_feedback.events.is_empty(), "No cues configured, no feedback")
	var feedback := shown.cue_feedback
	var guard: int = shots[0].values.get("block", -1)
	var heal: int = shots[1].values.get("healing", -1)
	var focus: int = shots[2].values.get("tp", -1)
	check(shots.size() == 3 and guard > 0 and heal > 0 and focus > 0, "Volley guarded, healed and restored TP")
	check(feedback.events.slice(0, 3) == ["guard %d" % guard, "heal %d" % heal, "focus %d" % focus], "Guard, heal and focus rounds give feedback matching the shot: %s" % str(feedback.events))
	var texts := label_texts(feedback)
	check(texts.has("+%d GUARD" % guard) and texts.has("+%d HP" % heal) and texts.has("+%d TP" % focus), "Floating text per round: %s" % str(texts))
	var streams := played_streams(feedback)
	check(streams.has(feedback.sfx.combat_cues[CUES.guard.sound].stream) and streams.has(feedback.sfx.combat_cues[CUES.heal.sound].stream) and streams.has(feedback.sfx.combat_cues[CUES.focus.sound].stream), "Each round plays its own sound")
	check(feedback.players.all(func(p: AudioStreamPlayer) -> bool: return p.bus == &"SFX"), "Feedback plays on the SFX bus")
	check(shown.player_block.self_modulate != Color.WHITE or shown.tp_bars.self_modulate != Color.WHITE, "HUD pulses on round feedback")
	await create_timer(1.0, true, false, true).timeout
	check(feedback.labels.is_empty() and shown.tp_bars.self_modulate == Color.WHITE, "Feedback text and pulses clear")
	plain.queue_free()

	# Status gains on the hunter and the target, from rounds.
	shown.launch(drifter, 40, 3)
	shots.clear()
	feedback.events.clear()
	await volley(shown, ["Loaded Round", "Incendiary Round", "Counter Round"])
	check(feedback.events.has("status player loaded 100"), "Loaded gain shown: %s" % str(feedback.events))
	var burn: int = shots[1].statuses.get("burn", 0)
	check(burn >= 7 and feedback.events.has("status enemy0 burn %d" % burn), "Burn on the enemy shown: %s" % str(feedback.events))
	check(feedback.events.has("guard 5") or feedback.events.has("guard 8") or feedback.events.has("guard 7"), "Counter round shows guard: %s" % str(feedback.events))
	check(feedback.events.any(func(e: String) -> bool: return e.begins_with("status player counter")), "Counter gain shown: %s" % str(feedback.events))
	check(not feedback.sfx.combat_cues.has(&"status"), "Status gain has no generic sound")
	# Ticking down is not a gain.
	var count := feedback.events.size()
	shown.duel.foe_status.burn -= 1
	shown.duel.changed.emit()
	check(feedback.events.size() == count, "Losing stacks gives no gain feedback")

	# Status gains from enemy actions: Snakebite poisons the hunter.
	shown.launch(preload("uid://crgsg051fjr5m"), 40, 5)  # res://data/enemies/chapter 2/snakebite.tres
	feedback.events.clear()
	await volley(shown, ["Guard Round", "Guard Round", "Guard Round"])
	check(feedback.events.has("status player poison 3"), "Enemy poison on the hunter shown: %s" % str(feedback.events))

	# Groups: feedback anchors on the targeted enemy's own view.
	var group: Array[EnemyDefinition] = [drifter, preload("uid://crgsg051fjr5m")]  # res://data/enemies/chapter 2/snakebite.tres
	shown.launch_group(group, 40, 9)
	feedback.events.clear()
	shown.duel.prepare_turn()
	shown.duel.select_enemy(1)
	shown.debug.set_slot(shown.duel.ammo, 0, bullet("Incendiary Round"))
	shown.duel.debug_next_chamber = 0
	shown.duel.spin()
	await process_frame
	check(feedback.events.any(func(e: String) -> bool: return e.begins_with("status enemy1 burn")) and not feedback.events.any(func(e: String) -> bool: return e.begins_with("status enemy0 burn")), "Burn shown on the targeted enemy only: %s" % str(feedback.events))

	# A new encounter clears pending feedback.
	shown.launch(drifter, 40, 1)
	check(feedback.labels.is_empty(), "Relaunch clears feedback text")
	shown.queue_free()
	await process_frame
	print("Round feedback failures: ", failures)
	quit(int(failures > 0))
