# Validation report (December 2026)

Godot 4.7-stable, headless, Linux. Run everything with
`python3 tests/run.py --godot <godot 4.7>`.

## Automated results

### Suites added in Phases 4-9 (all pass)
| Suite | Checks | Covers |
|---|---|---|
| tests/end_to_end.tscn | 269 | One profile: Campaign 1-6, spending, elites, bosses, unlocks, Last Stand unlock, mode switch, checkpoint retry, restart, replay; Last Stand 3 cycles, suspend/restart, death, fresh run; XP ledger; enemy resources unchanged |
| tests/story_campaign.tscn | 318 | Chapter data, New/Continue/Replay, confirmation, checkpoints, retry XP, Last Stand unlock, victory |
| tests/last_stand.tscn | 338 | Cycle order, scaling, immutability, rewards, XP multipliers, suspend/resume in town/fight/reward, defeat |
| tests/collection_unlocks.tscn | 670 | Unlock rules, discovery, gates, eligibility, missable check |
| tests/hunter_xp.tscn | 117 | XP rewards, ranks, exactly-once payment, migration |
| tests/menu_ui.tscn | 68 | Main menu states, town header, collection tabs, result screens, one-page fit |

Mutation checks were run on each: breaking the rule each suite guards makes it fail.

### Existing suites
Unchanged from the uploaded project: economy, doctor, gunsmith, bounty_board,
lieutenants, mode_saves (both phases), enemy_actions, shot_delay, objectives,
block_feedback, foundation, combo_lab, bullet_card, launch, playtest smoke
(303 checks) all pass.

The script suites (combat, combos, Tricks, statuses, trinkets...) never ran on
Godot 4.7: `--script` has no autoloads there, so they failed to compile.
`tests/script_host.tscn` now hosts them inside a scene and `tests/run.py` uses
it. Run against the original upload and against this build, every one of them
gives the same result (same failure counts and the same first error), so none
of the failures below come from Phases 4-9.

## Remaining issues (all present in the original upload)
- Stale tests that stop on an API or node that no longer exists: revolvers
  (TownHub.hideout_requested), round_feedback / enemy_sprites / combat_polish /
  multi_enemy (TextureProgressBar vs ProgressBar), starting_tricks (%Unlocks),
  starting_pouch (CampaignData.hunter_xp), ammunition_unlocks, hideout (%Status),
  campaign (%Retry on TownHub), bullet_prefab, trick_prefab, reserve_prefab,
  catalogue, combat_rules (9 of 5062), ui_inputs, hit_feedback, turn_pacing,
  rule_changes, enemy_roster / enemy_intents (disconnect error).
- Failing checks: trinkets 5, chamber_clicks 7/27, combos, volley_ui 1/35,
  volley_tracker 1/52, progression 13, full_run 18, jam_rules 9/41,
  combo_discovery 6/20, ammo_feedback 7/141, targeting.
- group_targeting and new_tricks hang until the runner's timeout; tutorial prints no marker.
- playtest smoke logs "Run 11: expected the town, found CombatScreen" (0 failures).
- tests/run.py listed a midnight_clock suite whose file is not in the project; removed.
- Content order differs from the intended chapter progression: Chapter 1 has a
  Poison enemy (Gambler), and enemy Jam first appears in Chapter 5.

## Balance configuration
| What | Where |
|---|---|
| Hunt XP per victory, first-clear bonus, Last Stand XP multipliers per cycle | campaign/hunt_progression.tres |
| Hunt Rank thresholds, Hideout pouch limits | campaign/ranks/*.tres |
| Unlock rules per collectible | `unlock` on data/bullets/*.tres, trinkets/*.tres, data/revolvers/*.tres, data/tricks/*.tres |
| Curated Campaign reward pools | campaign/reward_pools/chapter_0N_rewards.tres |
| Volley length, rarity ceiling, held-back categories, rarity weight multipliers per chapter | campaign/chapters/chapter_0N.tres (Story progression group) |
| Last Stand cycle, enemy pools by cycle, repeat/Jam limits, scaling and caps, Money growth, reward types | run/last_stand/last_stand_config.tres |
| Bounty Money, ammunition prices, removal and trinket prices | run/economy/default_economy.tres |
| Reward rarity and category weights | run/rewards/balanced.tres, run/rewards/advanced.tres |
| HP, TP, default volley, trinket and Trick slots | data/default_duel_config.tres |
| Doctor treatments | run/town/doctor/*.tres |
| Veteran lieutenant tuning | run/lieutenants/veteran.tres |
| Gunsmith stock counts per rarity | RunManager.STOCK_COUNTS (run/run_manager.gd) |

## Manual playtest checklist
Campaign
- [ ] Fresh profile: menu shows New Campaign; Last Stand locked with "Complete Chapter 3".
- [ ] Chapter 1 uses three-shot volleys; rewards and Gunsmith offer Common, non-status rounds only.
- [ ] Money starts at 0; buy at the Gunsmith and Doctor; the header updates.
- [ ] Elites unlock at their bounty counts; the boss stays locked until every elite falls.
- [ ] Rank bar fills; promotion unlocks appear (Wild Card at Bounty Hunter).
- [ ] Clearing Chapter 1 unlocks Venom, Fire and Snake Fang (visible in Collection).
- [ ] Chapter 2: three-shot volleys, more Uncommon offers; Chapter 3: Poison/Burn offers.
- [ ] Clearing Chapter 3 enables Last Stand in the menu.
- [ ] Town "Hideout" button, then Last Stand, then Continue Campaign: same Money, HP, pouch.
- [ ] Lose a fight: Retry Chapter restores the chapter start; replayed wins pay no XP.
- [ ] Quit mid-fight and mid-reward; relaunch; Continue resumes there.
- [ ] Chapter 6 boss: CAMPAIGN COMPLETE with ranks and unlocks; Hunt Again starts Chapter 1.
- [ ] New Campaign over a save asks for confirmation.

Last Stand
- [ ] Starts with 0 Money, full HP, the Hideout loadout, no Campaign items.
- [ ] Header shows cycle and next milestone; elites and boss are forced at their steps.
- [ ] Reward screens and Gunsmith offer only unlocked items; trinkets after elites and bosses.
- [ ] Cycle 2+ enemies have more HP and hit harder; Heal and Jam amounts unchanged.
- [ ] No enemy twice in a row; no Jam bounty right after a Jam fight.
- [ ] Hideout button suspends; Resume Last Stand returns to the same state, also after relaunch.
- [ ] Death: LAST STAND OVER with encounters, bosses, best (NEW), Hunt XP, ranks and unlocks.
- [ ] After death the run cannot be resumed; Hunt Again starts a clean run at Cycle 1.

Feel and balance (not automated)
- [ ] Late-cycle fights stay winnable; no damage sponges or unavoidable Jam loops.
- [ ] Money growth keeps the Gunsmith and Doctor useful in late cycles.
- [ ] Text fits at 1x/4x scale; tooltips readable; controller/keyboard focus order.
