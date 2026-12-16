# Refactor notes (December 2026)

Open the project once in Godot 4.7 and let it finish importing: folders were
renamed, so every asset is re-imported on first open. Then run the test scenes.

## Chapter intros

Each Campaign chapter resource sets its `town_name` and links its `ChapterData.intro` to
`campaign/story/chapter_0N_intro.tres`. Edit the lines there. The `animated_art` scene
draws the illustration and sets its zero-based `reveal_beat` in the parsed script.
`assets/story/chapter_0N.svg` is the static fallback. In `chapter_intro.gd`, `beats()` parses `NAME: words`
as speech, `> words` as a stage direction, and plain text as narration.

`campaign/story/chapter_intro_screen.gd` and its scene handle the typewriter, click to
advance, and Skip. Dialogue uses a letterboxed art strip except at midnight, monologue uses full-screen art,
and `clock_face.gd` draws the clock. In `run/run_manager.gd`, `start_chapter()` shows
the intro before town unless the profile already has the `intro/<chapter id>` milestone.

## References
- Scripts and scenes refer to resources by UID (`preload("uid://…")`), with the
  path kept as a trailing comment. Commit the `.uid` files.
- `tools/uid_migrate.py <project>` adds UIDs to anything new and rewrites
  `preload("res://…")` / `load("res://…")` literals. `--dry-run` previews.
- Folder scans and paths built from strings stay as `res://` paths on purpose.

## Layout
- Folders are snake_case: `prefabs/`, `sounds/` (`music/`, `sfx/`, `ui/`),
  `ui/styles/`, `ui/action_icons/`, `ui/bullets_topdown/`, `ui/bullets_side/`,
  `ui/trick_icons/`, `ui/icons/`, `ui/trinkets/`.
- Fonts live in `assets/fonts/`, binary animations in `assets/animations/`.

## Architecture
- `data/default_duel_config.tres` (DuelConfig): combat rules (HP, TP, volley
  length, Trick and trinket slots). Duel, RunManager and objective checks read it.
- `data/catalog.tres` (CatalogData): bullets, tricks, revolvers, enemies and the
  starting pouch. `DuelCatalog` reads it; add content there, not in code.
- `Duel` rules take the enemy they act on (`hurt_enemy`, `resolve_enemy_intent`,
  `tick_enemy_status`, `apply_burn`, `apply_poison`). The focus accessors
  (`enemy`, `enemy_hp`, `foe_status`…) remain for UI and tests only.
- `RunWallet` handles run Money; `ScreenRouter` swaps screens.
  `RunManager` decides what comes next.
- `CombatScreen` delegates to `ui/combat/`: `CombatEnemySprites`,
  `CombatHitFeedback`, `CombatVolleyPresenter`, `CombatDialogs`.
- `GameLimits.MAX_SAFE_INT` is the one cap for saved counters.

## Midnight clock (December 2026)
- Each completed hunt is one hour. After N hunts the Gang Leader enters the
  showdown with the first N hours of its `MidnightClockData`; a showdown won
  early pays money per hour left (Hunt XP per hour is `HuntProgressionData.midnight_hour_xp`,
  0 by default). A chapter turns it on with
  `ChapterData.midnight_clock`; leave it empty to play without a clock.
- Bounty board: `ui/midnight_clock/midnight_clock.tscn` is plain TextureRects
  and a Label. Every `*_placeholder.png` in that folder is stand-in art: replace
  the files, or set other textures on the MidnightClock node's exports.
  Hour icons come from each modifier's `icon` (currently the action icons).
- New boss modifier effects: Burn, Jam, Counter. Jam and Counter fire at the
  start of the hunter's turn; Poison, Heal and Burn after the enemy turn.
- Boss phases: `EnemyDefinition.next_phase` (+ `phase_line`). A boss that
  falls rises as its next phase at full HP.

## Bosses (data/bosses/<id>/: enemy, contract, clock, hours/)
| Chapter | Boss | HP | Lesson | Hours 1-6 |
|---|---|---|---|---|
| I | Silas Rook, The Gravedigger | 60 | Break Block with combos | +3 Block, attacks +1, heal 3/3t, +4 Block, attacks +1, heal 4/2t |
| II | Sister Mercy | 70 | Burst through healing and Poison | heal 4/3t, Poison 1/2t, +5 Block, heal 5/2t, Poison 2/3t, attacks +2 |
| III | Jack Callahan, The Cardsharp | 75 | Status damage dodges Counter | Counter 4/2t, +6 Block, Counter 5/3t, attacks +1, Burn 3/3t, attacks +2 |
| IV | Marshal Ezekiel Ash | 85 | Adapt when chambers jam | Jam 1/3t, Burn 2/3t, +8 Block, Jam 1/2t, Burn 3/2t, attacks +2 |
| V | Abel Crowe, The Firstborn | 95 | Manage HP, TP and Block | +8 Block, Poison 2/3t, Counter 6/3t, heal 6/3t, attacks +2, Jam 1/2t |
| VI | Tobias Vane, The Undertaker | 60+55+50 | Every lesson, in three phases | +8 Block, heal 6/3t, Counter 6/3t, Jam 1/3t, Poison 3/3t, attacks +3 |

Early bonus per hour left: $15 (I) rising by 5 per chapter to $40 (VI). The clock's XP
values are no longer paid; Hunt XP comes from `HuntProgressionData` only.
Only Chapter I uses its boss today; II-VI are ready for their chapters.

## Hunt XP and Hunt Rank (Phase 4, December 2026)
- One permanent Hunt XP total (`HunterProfile.hunter_xp`) shared by Campaign and
  Last Stand. Rewards and rank thresholds live in `campaign/hunt_progression.tres`
  (`HuntProgressionData`); `CampaignManager.progression` points at it.
- Victory XP by enemy tier: regular 10, elite (lieutenant / Veteran) 25,
  boss (Gang Leader) 50. Defeat 0. First clear of each chapter +50, once per
  profile (`first_clear_bonus_chapter_ids`). Objective and midnight-hour XP are
  table fields set to 0.
- Ranks: Drifter 0, Bounty Hunter 150, Gunslinger 400, Deadeye 800, Legend 1500,
  Deathless 2500. Same resource UIDs as the old six ranks, so existing unlock
  references keep working; old IDs are kept in `HunterRankData.legacy_ids`.
- Rank derives from XP and never decreases (`settled_rank_number`). Ranks never
  gate chapters and carry no HP, damage or defense.
- Exactly-once: a Campaign victory claims its completion ordinal
  (`RunData.xp_encounters`) and is saved with the checkpoint; a Last Stand victory
  claims `LastStandState.xp_encounters` and is saved with the profile in one write.
  Save version 9 treats older Last Stand wins and cleared chapters as paid.
- Signals: `CampaignManager.hunt_xp_changed(total, gained, source)` and
  `hunt_rank_increased(previous, current)` (replaces `rank_changed`).
- Last Stand hook: `RunManager.win_last_stand_encounter(tier)`; difficulty
  multipliers in `last_stand_difficulty_multipliers` (entry 0 = difficulty 1).
- `tests/hunter_xp.tscn` is scene-launched. In Godot 4.7 the `--script` suites
  fail to compile autoload names (UiSfx, Music, FeedbackManager); that predates
  this change.

## Collectible unlocks and reward eligibility (Phase 5, December 2026)
- Every bullet, trinket, revolver and Trick can carry an `unlock` (`UnlockRule`):
  a list of `UnlockCondition`s, any one of which unlocks it (Default, Campaign
  milestone, Campaign discovery, Hunt Rank), plus an optional
  `minimum_chapter_id` gate. Items without a rule fall back to their old fields
  (`minimum_hunter_rank`, `minimum_rank`, `required_defeat`, starting lists).
- Stable IDs: ammunition `str(id)`, trinket `id`, revolver `id`, Trick file name.
  Permanent status lives in the profile's `unlocked_*_ids` lists.
- `Collection` (campaign/collection.gd) is the query API: unlocked items,
  requirements and requirement text, Campaign and Last Stand reward pools, and
  `problems()` (data checks, including missable collectibles).
  `CampaignManager.collection` returns one for the current profile.
- `CampaignManager.unlock()`, `sync_unlocks()` and `acquire_campaign_reward()`
  are the only writers; all are idempotent. `collectibles_unlocked(kind, ids)` is
  emitted once per kind (`ammunition_unlocked` / `tricks_unlocked` still fire).
- Campaign: `ChapterData.reward_pool` (campaign/reward_pools/) is the curated list
  for reward screens. A locked entry is offered while its Discovery condition and
  chapter gate allow it; claiming it unlocks it. The Gunsmith sells unlocked items
  only, so nothing can be bought into the collection.
- Hunt Rank conditions wait for their minimum chapter; reaching that chapter
  applies them. Every Discovery item also has a Milestone or Hunt Rank fallback.
- Three layers stay separate: permanent unlocks (profile), reward eligibility
  (run snapshot `eligible_*_ids` + Discovery), run ownership (pouch / trinkets).
  New unlocks never enter the current pouch, trinkets or Last Stand state.
- Last Stand: `RunManager.last_stand_ammunition_offers()` and
  `last_stand_trinket_offer()` draw unlocked items with the RewardProfile rarity
  weights (`AmmunitionRewards.pick` treats all-zero weights as uniform; empty pools
  return nothing).
- Resaving item resources from a headless `--script` run strips their UIDs;
  restore them (or save from the editor) before committing.

## Story Campaign (Phase 6, December 2026)
- The Campaign is one persistent story run, Chapter 1 to Chapter 6. Chapters,
  bounty pools, elite thresholds, regular limits, the elites-before-boss rule and
  the Phase 5 reward pools are unchanged.
- `ChapterData` story fields: `progression_focus`, `max_ammunition_rarity`,
  `restricted_ammunition_categories` (Poison/Burn held back in Chapters 1-2) and
  `rarity_weight_multipliers` (Chapter 2-3 Uncommon x2). The limits filter reward
  offers and the Gunsmith even when rarer rounds are permanently unlocked.
  Trinkets keep the Phase 5 introduction unchanged.
- `RunManager`: `new_campaign(confirmed)` (Chapter 1, 0 Money, Hideout loadout;
  ERR_ALREADY_EXISTS over an unfinished Campaign unless confirmed),
  `continue_campaign()` (live checkpoint, else the chapter checkpoint),
  `retry_chapter()`, `return_to_menu()` (town button "Hideout"),
  `has_unfinished_campaign()`. `start_mode(CAMPAIGN, confirmed)` and
  `load_mode(CAMPAIGN)` route through them. `start_chapter()` starts a fresh
  Campaign at any unlocked chapter and is for tests and debugging.
- The chapter checkpoint is taken when a chapter begins; defeat keeps it, and
  Retry Chapter / Continue restore its Money, HP, pouch, trinkets and progress.
- `CampaignState.xp_claimed_encounters` ("chapter:ordinal") stops a retried
  encounter paying Hunt XP twice; a new or replayed Campaign clears it.
- Completing the last chapter is Campaign victory: `HunterProfile.campaign_victories`,
  `CampaignManager.campaign_completed`, result screen "CAMPAIGN COMPLETE" with
  Replay Campaign. Last Stand still unlocks permanently on completing Chapter 3.
- Content audit (tests/story_campaign prints it): Chapter 1 already contains a
  Poison enemy (Gambler), and enemy Jam first appears in Chapter 5 (Saboteur,
  Marshal Ezekiel Ash). Content was kept as is.

## Last Stand (Phase 7, December 2026)
- Unlocked by completing Campaign Chapter 3. Hideout button "Last Stand" /
  "Continue Last Stand (Cycle N)"; the town's "Hideout" button suspends it.
- It runs through the normal pipeline (RunData, town, bounty board, combat,
  rewards, Doctor, Gunsmith). `RunData.stand` (`LastStandRun`) decides the order;
  each cycle is a runtime `ChapterData` (`set_runtime_roster`) whose contracts
  are copies of Campaign contracts with scaled copies of their enemies.
- `run/last_stand/last_stand_config.tres` (`LastStandConfig`): the cycle
  (default 3 regular, Elite, 3 regular, Elite, Boss; Elites and the Boss are
  mandatory), source chapters and how many feed each cycle (2, 4, then 6),
  repeat window, Jam limits, per-cycle scaling with caps (HP, Attack/Counter,
  Poison, Block; Heal and Jam never scale), Money growth, and which encounters
  give ammunition and trinkets. Multi-phase bosses are left out by default.
- Hunt XP multiplier per cycle is `HuntProgressionData.last_stand_difficulty_multipliers`
  (1.0, 1.25, 1.5, 1.75, 2.0); `LastStandState.difficulty` is the cycle.
- Rewards come only from permanent unlocks (`Collection.last_stand_*`); nothing
  is discovered in Last Stand. Fresh runs use the Hideout starting loadout.
- Save: the slot (`LastStandState.current_encounter`) holds the same run
  snapshot as a Campaign checkpoint plus a `stand` plan, written with the
  profile in one save at every town / fight / reward point. There is no retry:
  defeat calls `CampaignManager.finish_last_stand`, which records statistics
  (`last_stand_last_run`, `last_stand_runs`, personal best, best cycle) and
  empties the slot. Starting a new Last Stand over a suspended one records the
  old one the same way.
- `last_stand_state.gd` moved to `run/last_stand/`.

## UI integration (Phase 8, December 2026)
- Main menu (Hideout): the primary button is Continue Campaign / New Campaign /
  Replay Campaign; New Campaign beside it asks before overwriting a save; Last
  Stand is always shown, disabled with "Complete Chapter 3" until unlocked, and
  reads Resume Last Stand for a suspended run. The first page ("Hunts") states
  both modes (`HuntersHideout.campaign_status`, `last_stand_status`). Hunt Rank
  and XP stay in the header bar. Quit, Tutorial and Give Feedback are unchanged
  (there is no separate settings screen in the project).
- Town header (`RunHUD`): mode and chapter or Last Stand cycle, a milestone line
  (Campaign "Elites 1/2 - Boss locked", Last Stand "Encounter 4/9 - Elite now"),
  HP and this run's Money only. The Last Stand board labels elites and the boss
  by encounter number.
- Collection: tabs for Ammunition, Trinkets, Revolvers and Tricks with
  per-tab and total completion; locked entries are dimmed with a short
  requirement (`Collection.requirement_short`), full text in the tooltip.
  Trinket names use the rarity colours from prefabs/bullet_theme.tres; tooltips
  use TooltipHelper keyword colours. Entries: `CollectionEntry`.
- Results: Campaign defeat (Retry Chapter / Return to Menu), Campaign victory
  (chapters, earnings, Hunt XP, ranks and new unlocks), Last Stand (encounters,
  bosses, personal best with NEW, Hunt XP, ranks and unlocks). Hunt Again and
  Return to Menu; one 480x270 page. Last Stand runs now record ranks and unlocks
  on the run like the Campaign.
- No Favor or permanent Money UI remains; Favor only survives in save migration.
- tests/capture_ui.tscn renders these screens for review (needs xvfb).

## Post-process (noir grade and vitals)
- `ui/post/noir_post.tscn` is autoloaded as `PostFX`: a CanvasLayer (layer 100)
  whose ColorRect runs `noir_post.gdshader` over the whole screen.
- Grade: brightness maps onto a five-step moonlit sepia ramp; blood red survives
  in full, other saturated colour (gold UI, status icons) keeps `color_keep` of it.
  Grain, flicker and a stepped vignette sit on the 480x270 art grid.
- Vitals: `CombatScreen.refresh_vitals()` calls `PostFX.show_vitals()`. Burn licks up
  from the bottom with embers, Poison drips from the top and breathes green at the
  edges, HP at or below 25% beats a red heartbeat vignette and drains colour, and
  each HP loss flashes the edges (orange for Burn ticks, green for Poison ticks).
- Tune it on the Grade node's material in the editor, or set `PostFX.enabled = false`
  to turn the whole effect off (e.g. for a settings toggle or clean screenshots).
- Embedded dialogs (Window nodes) draw above every CanvasLayer, so they are not graded.

## Chapter 1 tutorial (replaces the practice screen)
- A profile without the `tutorial_complete` onboarding milestone starts its first
  Campaign as a tutorial run (`RunData.tutorial`, saved in checkpoints).
- Bandolier: only Common rounds Chapter 1 allows, plus one Wild Round, are packed
  (`CampaignTutorial.pack_starting_bandolier`). Everything else stays owned and
  waits in town. Rewards are packed as usual; nothing is forced afterwards.
- Board: the first two bounties are fixed, Drifter then Rustler. After two wins the
  lieutenant Quickdraw is the third fight. Beating him completes the basic tutorial.
  Snakebite opens with Poison in Chapter 2 and teaches both statuses once per profile.
  Defeating Snakebite or skipping the tutorial records `tutorial_status_complete`.
- Lessons live in `tutorial/campaign_tutorial.gd` (`_drifter_lessons`,
  `_rustler_lessons`, `_quickdraw_lessons`, `town_note`, `reward_note`). Each is a
  `TutorialLesson`: text, what it points at, when it shows, and whether it waits for
  Continue. Only Continue lessons lock the fight, and only during preparation.
  Seen lessons are saved as `tutorial/<id>` milestones, so a retried chapter skips them.
- Staged spins use the player's own rounds: Fight 1 opens on two Standard Rounds
  (Double Tap), Fight 2 on Wild + Guard (Iron Wall).
- "Skip tutorial" (two clicks) ends it for the profile and restores the normal board.
- Test fixtures mark the tutorial done (`CampaignFixture.tutorial = false`);
  `tests/campaign_tutorial.gd` plays it.

## Enemy Burn
- `EnemyAction.Type.BURN` adds Burn stacks to the hunter (`data/enemy_actions/burn_3.tres`).
- `EnemyDefinition.opening_action` forces the turn-1 slot without changing later rolls.
  Quickdraw opens with Attack 4, followed by a pool including Attack 4x2 and Attack 8. Snakebite teaches Poison and Burn in Chapter 2.

## Gunsmith shelf
- `run/town/gunsmith.tscn`: item details at top left, a cabinet on the right with
  three shelves (Common rounds; Uncommon and Rare rounds; trinkets) and a checkout
  bar (selection count, money after, total, Buy selected).
- Cabinet art: set `cabinet_texture` (237×219) on the Gunsmith node. Until then a
  placeholder and plank guides show where the shelves sit.
- Items are `run/town/gunsmith/shelf_item.tscn`: click to select, click again to
  deselect. Nothing is selected when the shop opens.
- `RunManager.try_buy_selection(offers, trinket, shop)` charges the whole selection
  in one payment or nothing; `selection_allowed` checks stock, copy limits (counting
  the rest of the selection) and trinket ownership. Single-item helpers
  (`try_buy_ammunition`, `buy_trinket`) go through it.
- The Remove tab and paid round removal are gone. A full bandolier no longer blocks
  the shop: bought rounds are packed while there is room and otherwise wait in
  town for the Loadout, like rewards.

## Campaign rewards
- Tuning lives in `run/rewards/reward_rules.gd` (`RewardRules`).
- Regular bounty: pick one of 2 rounds (`REGULAR_AMMO`).
- Lieutenant: 3 cards. A Heal card (15% of max HP, rounded down) joins with
  `LIEUTENANT_HEAL_CHANCE`; from chapter 4 an Engraving card joins with
  `LIEUTENANT_ENGRAVE_CHANCE`; the rest are Uncommon rounds, each Rare with 10%
  (chapters 1–3) or 25% (chapters 4–6). A pool without that rarity falls back
  to the other one, then to any round.
- Boss: +3 max HP and 3 HP automatically on the win, then pick between 2 rounds
  (Uncommon in chapters 1–3, Rare after) and a random trinket. The screen opens
  after the farewell scene; claiming it re-saves the new chapter's entry so a
  Retry keeps the reward. The final boss ends the run as before.
- Cards are `RewardChoice` (round, heal, trinket, engrave), saved in a pending
  reward as short strings; a bare round id still loads as a round.
- Card scenes: rounds use `bullet_reward_card.tscn`; `engraving_reward_card.tscn`,
  `heal_reward_card.tscn` and `trinket_reward_card.tscn` share
  `RewardOptionCard` (title, badge, amount, effect, description, icon, accent and
  action are set per scene in the inspector).
- Engraving: picking the card opens a round picker (copies at the same level
  show once). `RunData.engrave(slot)` replaces that pouch slot with a copy of the
  definition (same id) with `amount + 1`, up to `MAX_ENGRAVING` (+2). Only
  Attack, Guard and Recovery rounds with a plain value effect can be engraved.
  Levels are saved per pouch slot (`engravings` in the run snapshot). Bullet
  cards show the level after the name ("Steel +1").
## Group bounties
- `BountyData.escorts`: enemies fought beside the bounty's enemy, in order
  (max three enemies per encounter). `group_name` names the whole group;
  `BountyData.group()` returns main enemy + escorts; a Veteran variant replaces
  only the main enemy. `RunData.encounter_name()` is the name shown on the board,
  bounty card and Start Hunt tooltip ("Veteran " in front when it applies).
- Showdowns field the boss, its escorts, then surviving lieutenants, up to three.
  Escorts are not added to `showdown_roster_ids`.
- Escorts must live outside a chapter's `enemy_folder` (it is scanned for
  bounties), e.g. `data/enemies/escorts/` or the boss's own folder.
- Chapter 3: Silver Tongue (30 HP, guards and counters) fights with his twin
  Quicksilver (26 HP, `data/enemies/escorts/quicksilver.tres`, mostly attacks).
- Chapter 4: Marshal Ezekiel Ash (60 HP, was 74) brings two Ash Deputies
  (8 HP, attack 3 or block 4; `data/bosses/marshal_of_ash/ash_deputy.tres`).
- Tuned with the playtest runner (`silver_twins`, `marshal_posse` encounters,
  starting build, 200 duels per profile) against the old solo fights:
  expert/intermediate win rates match the solo versions; beginners, who always
  shoot the first enemy, do worse in both group fights.

## Status caps and Gunsmith prices
- Poison stops at `DuelStatuses.POISON_CAP` (7) and Burn at `BURN_CAP` (10), on
  the hunter and on enemies. Applying more tops a status back up to its cap
  instead of adding past it (Poison's total damage grows with the square of its
  stacks, so unlimited stacking snowballed). All gains go through
  `DuelStatuses.add_poison()` / `add_burn()`; `Duel.apply_poison()` /
  `apply_burn()` return the stacks that landed, which is what the shot log shows.
  Labels read "Poison 7 (max)". Capped totals: Poison 28, Burn 18.
- Gunsmith rounds: Common $7, Uncommon $15, Rare $25. Trinkets are priced by
  rarity (`EconomyData.trinket_prices`, `price_of_trinket()`): $25 / $35 / $45;
  the flat `trinket_price` is gone.

## Chapter 4–6 tuning and trick unlocks
- `EnemyDefinition.damage_bonus_percent` raises that enemy's Attack and Counter
  values by a percent, rounded (`scaled_amount()`), leaving the shared
  EnemyAction resources unchanged. Block, heal, status and jam amounts are not
  scaled. Veteran bonuses add on top.
- Every Chapter 4–6 enemy (regulars, lieutenants, the Marshal and his Ash
  Deputies, the Pale Deputy) has +12% max HP and `damage_bonus_percent = 12`.
  Tobias Vane (`final_undertaker` and its phases) is unchanged.
- Grease (`jam_buster`) unlocks by completing Chapter 3; Steady Hand by
  completing Chapter 5 (Campaign milestones, no Hunt Rank path).
