# Expert campaign results after Trick progression

The expert finished one campaign in 30 attempts. Chapter 2 ended 13 runs, including eight losses to Sister Mercy and five to Snakebite. Review those two encounters before raising combo damage across the board.

## Comparison with the previous 30 runs

Both batches used the same 30 starting seeds, strategic shopping, balanced expert play and zero retries. The updated build includes changes already present in the workspace to Hangman, Snake Oil and Claim Jumper. Reward draws and decisions can diverge after a different action. These results cannot isolate the effect of Tricks alone.

| Metric | Previous | Updated |
|---|---:|---:|
| Completed campaigns | 0 | 1 |
| Battles won | 451 / 481 | 465 / 494 |
| Median battles per run | 12.5 | 14.5 |
| Mean remaining HP after wins | 19.05 | 20.28 |
| Healing spend / earnings | $4,245 / $4,711 | $4,125 / $5,027 |
| Healing share | 90.1% | 82.1% |
| Combos per battle | 2.69 | 2.81 |

Across matched seeds, 12 runs lasted longer, 10 lasted the same number of battles and 8 ended sooner. No timeouts, stalls, invalid actions or combat invariant failures were recorded.

| Chapter | Previous entrants | Updated entrants | Updated boss victories / attempts |
|---|---:|---:|---:|
| 1 | 30 | 30 | 30 / 30 |
| 2 | 30 | 30 | 17 / 25 |
| 3 | 16 | 17 | 11 / 15 |
| 4 | 10 | 11 | 5 / 8 |
| 5 | 6 | 5 | 1 / 2 |
| 6 | 0 | 1 | 1 / 1 |

## Trick choices

| Trick | Runs equipped | Battles equipped | Uses |
|---|---:|---:|---:|
| Quick Load | 30 | 494 | 1,893 |
| Switcheroo | 30 | 485 | 396 |
| Chamber Reroll | 30 | 290 | 509 |
| Speed Loader | 30 | 451 | 313 |
| Wild Chamber | 30 | 335 | 366 |
| Fan the Hammer | 17 | 203 | 359 |
| Grease | 11 | 53 | 48 |
| Eject | 5 | 36 | 6 |
| Reverse Spin | 1 | 3 | 0 |
| Steady Hand | 0 | 0 | 0 |

Reverse Spin had too little exposure for a balance judgment. The expert selected it in a separate controlled test that put Deadeye last in a reversed Critical Shot. Steady Hand unlocks after the final boss, so a fresh campaign cannot use it. Both were tested together in a four-shot volley.

## Combo activations

| Combo | Previous | Updated |
|---|---:|---:|
| Critical Shot | 864 | 878 |
| Counter Draw | 192 | 212 |
| Deadeye | 133 | 148 |
| Iron Fortress | 45 | 51 |
| Miracle Cure | 34 | 39 |
| Perfect Focus | 22 | 29 |
| Jackpot | 3 | 23 |
| Breath Hold | 0 | 3 |
| Ignition | 1 | 3 |
| Toxic | 1 | 0 |

Critical Shot still accounted for 63.3% of activations. All three Breath Holds occurred in Chapter 5 battles with Eject equipped. The strategic bot values individual rounds when shopping and does not evaluate every non-ammunition reward. Test dedicated Poison and Burn builds before changing their combo payouts.

## Reproduction

Use a fresh output directory. Full results are in [results](results/) and [comparison.csv](comparison.csv).

```text
godot --headless --fixed-fps 120 --path . res://tests/playtest/playtest_runner.tscn -- --mode run --paired --chapter chapter_01 --runs 30 --max-duels 120 --retries 0 --seed 20261218 --profiles expert/balanced/tricks/expert_strategic --out <fresh-directory>
```
