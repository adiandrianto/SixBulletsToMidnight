# Headless playtesting

Simulated players fight real `Duel`s and play real bounty runs through `RunManager`,
then export statistics for balance analysis. No combat rule is reimplemented here:
bots issue the same commands as the combat screen (`use_skill`, `target`,
`select_enemy`, `spin`), and every outcome comes from production code.

## Running

Launch through the runner **scene**, not `--script`. In `--script` mode the
`UiSfx` autoload identifier is missing, so `Prefabs/trick_prefab.gd` (the `Trick`
class) fails to compile and every Trick call errors out.

```
godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode duel --count 1000
godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode run --runs 150
godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode smoke
# Whole Campaign from Chapter 1, retrying from checkpoints like a player:
godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode run --runs 20 --chapter chapter_01 --max-duels 90 --retries 4 --profiles expert/balanced/tricks/heal_and_ammo
python tests/playtest/analysis/balance_tables.py --duel <out> --run <out> --out tables.md
```

Options: `--count`, `--runs`, `--seed`, `--profiles matrix|label,label`,
`--encounters all|id,id`, `--start-hp`, `--replay-seed`, `--out`, `--max-logs`,
`--chapter`, `--max-duels`, `--retries` (run mode).
Profile labels look like `expert/aggressive/tricks` or
`beginner/balanced/no_tricks/heal_and_ammo`.

## Player model (four independent axes)

| Axis | Values | What it changes |
|---|---|---|
| Skill | random, beginner, intermediate, expert | How much visible information is used and how often the bot errs |
| Personality | aggressive, defensive, combo, balanced | What the bot values: damage, block/healing, combos, or an even mix |
| Tricks | tricks, no_tricks | Whether any Trick is ever used |
| Shop (runs) | heal_and_ammo, ammo_only, heal_only, none | Baseline shopping policies share contract and reward choices |

- **Random** picks uniformly among legal actions (50% chance of a random Trick, up to 3 per turn).
- **Beginner** ignores the golden chamber, enemy intents and combos (unless combo personality),
  targets the first enemy, uses at most 1 Trick per turn, with heavy evaluation noise.
- **Intermediate** sees golden, combos and intents, uses up to 2 Tricks per turn, small noise,
  chooses targets by threat.
- **Expert** has no noise, uses up to 3 Tricks per turn, values lethal volleys, and spends TP freely when it would
  otherwise overflow.

Bots score a cylinder as the average value of the 6 equally likely spins. Combo
odds come from the production `Duel.forecast_combos()` on a private, never-started Duel.

## Fair information

Bots receive a `PlaytestView`: cylinder, golden chambers, reserve, draw/discard
counts, the draw pile's *composition* (sorted; derivable from the pouch list),
the last fired round, enemy HP/block/statuses, each enemy's current intent and
Trick availability/costs. They never see draw order, RNG state or the next spin.

## Safety and determinism

- Duel mode never touches `CampaignManager`. Run mode uses `CampaignFixture`'s temp
  directory. The runner fingerprints `user://campaign.json` before and after and
  exits with code 3 if it changed. Output defaults to the OS cache dir and
  refuses `user://`.
- Battle seed = hash(master seed, profile, encounter, index); bots have their own
  RNG stream. `--replay-seed` reproduces any logged battle exactly.
- Guards: 100-turn cap, 24 actions per turn, 20,000 steps per battle, and rule
  invariants (HP/TP/block bounds, every permanent round in exactly one pile,
  one terminal result) checked after every step.

## Outputs

`<mode>_battles.csv` (one row per battle), `<mode>_summary.csv/.json`
(per profile × encounter and per profile overall, with Wilson 95% CIs and
duration percentiles), `<mode>_ammunition.csv`, `run_runs.csv` (run mode) and
`logs/` transcripts for invariant breaks, timeouts, invalid actions, expert
losses, random wins, very long and very short battles.


## Matched campaign comparison

Run from the project root using a fresh output directory. The strategic shop is
opt-in. The default matrix and original expert remain available as controls.

```sh
godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode run --paired --chapter chapter_01 --runs 50 --max-duels 120 --retries 0 --profiles beginner/balanced/tricks/heal_and_ammo,expert/balanced/tricks/heal_and_ammo,expert/balanced/tricks/expert_strategic --out sim_results/comparison/all
python tests/playtest/analysis/compare_strategy.py sim_results/comparison
```

In run mode, `--paired` replaces the profile in the seed hash with the literal
`paired`. Later draws may differ as decisions change. The analysis accepts
one or more batch subdirectories containing the three profiles in total.
To select batches, append subdirectory names after the root argument.
Use Python 3.10+ with assertions enabled. It checks no-retry runs against
battle and visit records and writes `comparison.csv` with one row per run.

The strategic expert scores rounds greedily, checks trinket subsets against
the current loadout, and ranks affordable improvements by gain per dollar.
It heals below 70% HP (90% before a boss), then reserves the cost of a
12 HP treatment until the final showdown. Scores are heuristics.
Only the active shop, owned inventory and visible reward cards are considered.

`visits.jsonl` logs each pre-duel shop visit. The before/packed arrays contain
round IDs including duplicates. Worn arrays contain trinket IDs. The difference
between owned and packed count is ammunition in town. Strategic purchases
include immediate changes in packed quantity and score. The comparison counts
each purchase when equipped, even if superseded later. Ammo removals are net
changes during shopping, excluding reward swaps between visits. Money after
a loss is captured at duel resolution.
