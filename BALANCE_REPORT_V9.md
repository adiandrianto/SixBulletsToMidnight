# Six Bullets to Midnight: v9 changes and results

Follows BALANCE_REPORT_V8.md. 50 beginner and 50 expert campaigns, played by the playtest bots with chapter retries. The beginner bot ignores enemy intents and combos. The expert bot reads everything and never misreads.

## What changed

| What | v8 | v9 | File |
|---|---|---|---|
| Gambler's Round | 2-4 TP | 1-3 TP | data/bullets/focus+.tres |
| Engraving at the Gunsmith | None | $45 for +1, up to +2 per round, from Chapter 1 | run/town/gunsmith/engraving_bench.gd (new); price in EconomyData `engraving_price` |
| Copies left in town | The first copies owned, engraved or not | The least engraved copies, so paid ones are packed first | run/run_data.gd `loadout_rounds` |
| Tobias Vane | Random moves | Set pattern per phase, life drain, Midnight | data/bosses/final_undertaker/ |
| Doctor's help after defeats | Once per chapter, +5 | Every 3 defeats, up to +15 | EconomyData `retry_help_times` |
| Combat Reference | 4 pages | Current values, unlock column, engraving page | project root, .docx and .pdf |

## Tobias Vane

All attack values below include his +35% damage bonus. Each phase repeats its four moves in order.

| Phase | HP | 1 | 2 | 3 | 4 |
|---|---|---|---|---|---|
| The Undertaker | 38 (was 46) | Attack 9 | Block 11 | Drain 9 | Attack 12 |
| Open Grave | 40 (was 46) | Counter 7, Block 4 | Attack 7×2 | Poison 6 | Drain 12 |
| Last Rites | 44 (was 38) | Jam 1 | Midnight 23 | Attack 7×2 | Attack 11 |

- Drain heals him by the HP it takes. Block denies it.
- Midnight is announced a turn ahead ("Midnight in 1") and a bell tolls. Each combo landed on that turn takes 8 off.
- His old low-HP attack bonus is gone.

To tune him, edit max_hp, damage_bonus_percent and the moves in the three files. New fields for any enemy: `fixed_order` (EnemyDefinition), `title` (EnemyAction), `drain` and `combo_weakens` (EnemyActionEffect).

## Results

| | Beginner v8 | Beginner v9 | Expert v8 | Expert v9 |
|---|---|---|---|---|
| Wins against Vane, per attempt | 62% | 42% | 93% | 94% |
| Deaths per campaign | 4.6 | 5.8 | 0.3 | 0.2 |
| Campaign finished without dying | 2% | 0% | 78% | 88% |
| Finished with retries | 50 of 50 | 50 of 50 | 50 of 50 | 50 of 50 |
| Unspent money at Vane | $74 | $17 | $147 | $23 |
| Engravings bought per campaign | 0 | 3.8 | 0 | 3.5 |

With 50 campaigns, differences of about 10 points are within noise.

Separate replays of the bots' builds at Vane, 500 fights per group: careless player 36%, mid-skill player with the beginner's build 67%, expert 94%. Midnight comes up in about 80% of fights.

## Tests

New: tests/finale.tscn (34 checks) and tests/gunsmith_engraving.tscn (19 checks). tests/retry_help.tscn grew to 60 checks.
