# Refactor notes (December 2026)

Open the project once in Godot 4.7 and let it finish importing: folders were
renamed, so every asset is re-imported on first open. Then run the test scenes.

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
- `RunWallet` handles Favors and expedition cash; `ScreenRouter` swaps screens.
  `RunManager` decides what comes next.
- `CombatScreen` delegates to `ui/combat/`: `CombatEnemySprites`,
  `CombatHitFeedback`, `CombatVolleyPresenter`, `CombatDialogs`.
- `GameLimits.MAX_SAFE_INT` is the one cap for saved counters.

## Midnight clock (December 2026)
- Each completed hunt is one hour. After N hunts the Gang Leader enters the
  showdown with the first N hours of its `MidnightClockData`; a showdown won
  early pays money and XP per hour left. A chapter turns it on with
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
| I | The Grave Rider | 60 | Break Block with combos | +3 Block, attacks +1, heal 3/3t, +4 Block, attacks +1, heal 4/2t |
| II | Sister Mercy | 70 | Burst through healing and Poison | heal 4/3t, Poison 1/2t, +5 Block, heal 5/2t, Poison 2/3t, attacks +2 |
| III | The Laughing Jackal | 75 | Status damage dodges Counter | Counter 4/2t, +6 Block, Counter 5/3t, attacks +1, Burn 3/3t, attacks +2 |
| IV | Marshal of Ash | 85 | Adapt when chambers jam | Jam 1/3t, Burn 2/3t, +8 Block, Jam 1/2t, Burn 3/2t, attacks +2 |
| V | The Pale Deputy | 95 | Manage HP, TP and Block | +8 Block, Poison 2/3t, Counter 6/3t, heal 6/3t, attacks +2, Jam 1/2t |
| VI | The Undertaker | 60+55+50 | Every lesson, in three phases | +8 Block, heal 6/3t, Counter 6/3t, Jam 1/3t, Poison 3/3t, attacks +3 |

Early bonus per hour left: $15/15 XP (I) rising by 5 per chapter to $40/40 XP (VI).
Only Chapter I uses its boss today; II-VI are ready for their chapters.
