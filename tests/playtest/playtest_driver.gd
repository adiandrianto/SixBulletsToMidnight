class_name PlaytestDriver
extends RefCounted
## Plays one Duel to its end with a bot, through the same public commands the
## combat screen uses. It owns no game rules: every outcome comes from Duel.

const S := Duel.State
const TURN_CAP := 100
const ACTIONS_PER_TURN := 24
const STEP_CAP := 20000

## Plays until victory, defeat, the turn cap, or a detected stall.
static func play(duel: Duel, bot: PlaytestBot, battle: PlaytestBattle, log_turns := true) -> void:
	var permanent := duel.pouch.size()
	var actions_this_turn := 0
	var turn := -1
	var steps := 0
	while duel.state not in [S.VICTORY, S.DEFEAT]:
		steps += 1
		if steps > STEP_CAP:
			battle.stuck = true
			battle.invariant_failures.append("step cap reached in state %s" % S.keys()[duel.state])
			break
		if duel.turn > TURN_CAP:
			battle.timeout = true
			break
		if duel.turn != turn:
			turn = duel.turn
			actions_this_turn = 0
			if log_turns:
				battle.turn_log.append(describe_turn(duel))
		match duel.state:
			S.PLAYER_PREPARATION, S.SHOT_RESOLUTION:
				if duel.state == S.SHOT_RESOLUTION and not duel.awaiting_target:
					duel.continue_volley()
					continue
				actions_this_turn += 1
				if actions_this_turn > ACTIONS_PER_TURN:
					# The bot keeps issuing actions without spinning: force progress.
					battle.invariant_failures.append("T%d action cap; forced spin" % duel.turn)
					if duel.awaiting_target:
						duel.select_enemy(duel.living_enemies()[0].index)
						duel.continue_volley()
					else:
						duel.spin()
					continue
				var action := bot.decide(PlaytestView.capture(duel))
				if log_turns and action.kind != PlaytestAction.Kind.SPIN:
					battle.turn_log.append("  · " + action.describe())
				apply(duel, action, battle)
			S.SPINNING:
				duel.resolve_spin()
			S.SELECT_SKILL_TARGET:
				battle.invalid_actions += 1
				duel.cancel_target()
			S.TURN_START:
				duel.prepare_turn()
			S.COMBO_RESOLUTION:
				duel.resolve_enemy_turn()
			S.TURN_END:
				duel.complete_turn()
			_:
				battle.stuck = true
				battle.invariant_failures.append("unexpected state %s" % S.keys()[duel.state])
				break
		PlaytestInvariants.check(duel, battle, permanent)
	battle.finish(duel)
	if battle.terminal_events > 1:
		battle.invariant_failures.append("terminal state reached %d times" % battle.terminal_events)

## Applies one action with the UI's own validity checks.
static func apply(duel: Duel, action: PlaytestAction, battle: PlaytestBattle) -> void:
	match action.kind:
		PlaytestAction.Kind.SPIN:
			if not duel.spin():
				battle.invalid_actions += 1
		PlaytestAction.Kind.SELECT_ENEMY:
			var resume := duel.awaiting_target
			if not duel.select_enemy(action.enemy_index):
				battle.invalid_actions += 1
				return
			if resume and duel.state == S.SHOT_RESOLUTION:
				duel.continue_volley()
		PlaytestAction.Kind.TRICK:
			if not duel.can_use(action.trick):
				battle.invalid_actions += 1
				return
			var tp_before := duel.tp
			duel.use_skill(action.trick)
			for pick in action.targets:
				if duel.state != S.SELECT_SKILL_TARGET:
					break
				if not duel.valid_target(pick.x == 1, pick.y):
					break
				duel.target(pick.x == 1, pick.y)
			if duel.state == S.SELECT_SKILL_TARGET:
				battle.invalid_actions += 1
				duel.cancel_target()
				if duel.tp != tp_before:
					battle.invariant_failures.append("cancelled Trick changed TP")

static func describe_turn(duel: Duel) -> String:
	var foes := PackedStringArray()
	var previous := duel.inspect_index
	for foe in duel.enemies:
		if not foe.alive:
			foes.append("%s down" % foe.definition.title)
			continue
		duel.inspect_index = foe.index
		foes.append("%s %d/%d blk %d · %s %d×%d" % [foe.definition.title, foe.hp, foe.definition.max_hp, foe.block,
			EnemyDefinition.Action.keys()[duel.enemy.actions[duel.intent]], duel.intent_amount, duel.enemy.hits[duel.intent]])
	duel.inspect_index = previous
	var cylinder := PackedStringArray()
	for chamber in duel.ammo.chambers:
		var name := chamber.bullet.definition.title.get_slice(" ", 0) if chamber.bullet else "—"
		cylinder.append(name + ("*" if chamber.modifier == Chamber.Modifier.GOLDEN else ""))
	return "T%d | HP %d/%d TP %d blk %d psn %d | %s | [%s]" % [duel.turn, duel.hp, duel.max_hp, duel.tp, duel.block,
		duel.player_status.poison, "; ".join(foes), " ".join(cylinder)]
