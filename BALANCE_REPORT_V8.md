# Six Bullets to Midnight: v8 changes and results

50 beginner and 50 expert campaigns, played by the headless playtest bots through the real New Campaign flow, with chapter retries (up to 40 per campaign). "Before" is the build uploaded on 26 December 2026.

## Results

| | Beginner before | Beginner v8 | Expert before | Expert v8 |
|---|---|---|---|---|
| Deaths per campaign | 9.9 | 4.6 | 0.1 | 0.3 |
| Campaign finished without dying | 0% | 2% | 88% | 78% |
| Finished with retries | 49 of 50 | 50 of 50 | 50 of 50 | 50 of 50 |
| Campaigns with 5+ deaths in one chapter | 20 of 50 | 7 of 50 | 0 | 0 |
| Fights per campaign | 79 | 58 | 38 | 38 |

Beginner deaths before clearing each chapter:

| | Ch 1 | Ch 2 | Ch 3 | Ch 4 | Ch 5 | Ch 6 |
|---|---|---|---|---|---|---|
| Before | 0.2 | 1.6 | 1.7 | 4.1 | 0.9 | 1.4 |
| v8 | 0.1 | 0.5 | 0.9 | 0.7 | 0.8 | 1.5 |

With 50 campaigns, the expert drop from 88% to 78% is within noise.

## Step 1: bugs and missing content

| What | Before | v8 | File |
|---|---|---|---|
| Gambler's Round | 0-2 TP (`secondary` was dropped on load) | 2-4 TP | data/bullets/focus+.tres |
| Wilder, Acid and Incendiary Rounds | Could not be obtained | Rewards from Chapter 4; unlock by claiming one or at Deadeye rank | data/bullets/, campaign/reward_pools/chapter_04-06 |
| Reward cards | Names cut off, no effect text for special rounds | Rarity under the name, card text shown | run/rewards/ |
| Gunsmith shelf labels | Under the cabinet frame | Inset, brighter and larger | run/town/gunsmith/gunsmith.gd |
| Bounty posters | One silhouette for everyone | The enemy's combat sprite; all elites share the gunslinger art until they get their own. Setting `portrait` on an enemy still wins | run/bounty_portrait_art.gd (new) |
| Doctor | Debug print | Removed | run/town/doctor/doctor.gd |

## Step 2: balance

| What | Before | v8 |
|---|---|---|
| Chapter 1 rounds from Quickdraw, Rook and the Gunsmith | Common | Uncommon allowed (regular bounties stay Common) |
| Bootlegger HP | 46 | 40 |
| Mad Gambler HP | 48 | 42 |
| Gravedigger HP (Chapter 2) | 49 | 42 |
| Snake Oil Peddler HP | 49 | 42 |
| Snakebite HP | 50 | 44 |
| The Hangman HP | 50 | 45 |
| Sister Mercy HP | 70 | 60 |
| Every Chapter 4 enemy, Marshal Ash and his deputies: damage bonus | +12% | 0% |
| Bushwhacker HP | 57 | 50 |
| Dynamiter HP | 55 | 50 |
| Saboteur HP | 55 | 50 |
| Iron Sheriff HP | 68 | 60 |
| Berserker HP / low-HP attack bonus | 60 / +3 | 54 / +2 |
| Hellfire Preacher HP | 60 | 54 |
| Tobias Vane, all three phases: damage bonus | 0% | +12% |

`tests/status_caps.gd` used to state that Vane is exempt from the damage bonus on purpose. To go back, delete `damage_bonus_percent = 12` from the three files in data/bosses/final_undertaker/ and restore that check.

## Step 3: progression

| Boss beaten | Trick before | Trick v8 |
|---|---|---|
| Chapter 1 | Wild Chamber | Wild Chamber |
| Chapter 2 | Fan the Hammer | Eject |
| Chapter 3 | Grease | Grease |
| Chapter 4 | Eject | Steady Hand |
| Chapter 5 | Reverse Spin | Fan the Hammer |
| Chapter 6 | Steady Hand | Reverse Spin |

- Chapter 1 trinkets are Medicine Flask, Lawman's Badge and Silver Spur. Rook offers two of them and one Uncommon round.
- Copper Casing appears from Chapter 2, at the Gunsmith too.
- Toxic applies 4 Poison and Ignition 4 Burn (both were 2).
- The demo build's Chapter 2 Trick is Eject as well.
- Tricks a player has already unlocked stay unlocked.

## Step 4: retrying

- Every retry rolls new bounties, shop stock and fights. Quitting and continuing keeps the same roll.
- After 3 defeats in a chapter, the next retry gives +5 Max HP and +5 HP until that chapter's boss falls. The defeat screen announces it and the Doctor explains it in town.
- Both numbers are in the "Retry help" group of run/economy/default_economy.tres.
- Saving is unchanged: progress is still committed when a chapter begins.

## Tests

`tests/retry_help.tscn` is new (26 checks) and is part of `tests/run.py`. Checks that pinned old values were updated in collection_unlocks, combo_lab, end_to_end, gunsmith, rewards, status_caps, story_campaign, trick_progression and trinkets. No suite has more failures than before. Suites that already failed in the uploaded build still fail.
