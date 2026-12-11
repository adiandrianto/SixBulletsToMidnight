# Enemy progression

Every chapter now fights only the enemies in its own folder (`data/enemies/chapter N`).
Bosses stay in `data/bosses/<boss>/` and are wired through each chapter's contract list.
Contracts (difficulty, fighting style, elite threat and Veteran bonus) are in `run/contracts/`.

Player context: 25 HP per run, two-shot volleys in Chapter 1 and three-shot volleys afterwards.
Pouch, trinkets and HP carry from chapter to chapter.

## I The Dust of the Damned — Fundamentals

Regular hunts before the showdown: 2. Boss: **The Grave Rider**.

| Enemy | Tier | HP | Actions | Notes |
|---|---|---|---|---|
| Drifter | Regular | 22 | Attack 4, Attack 5, Block 4 | Easy, moved from data/enemies |
| Rustler | Regular | 22 | Attack 3x2, Attack 6, Block 3 | Easy, moved from data/enemies |
| Dusty Pete | Regular | 24 | Block 4, Attack 3, Attack 8 | Medium |
| Sodbuster Sam | Regular | 24 | Block 5, Attack 3x2, Attack 9 | Medium |
| Quickdraw | Elite (after 2 wins) | 26 | Attack 3x2, Attack 6, Block 4 | Medium |
| The Grave Rider | Boss | 30 | Block 5, Attack 4, Attack 5, Block 6, Attack 6 | +2 attack below half HP |

## II Saints and Sinners — Attrition

Regular hunts before the showdown: 3. Boss: **Sister Mercy**.

| Enemy | Tier | HP | Actions | Notes |
|---|---|---|---|---|
| Bootlegger | Regular | 48 | Poison 2, Attack 9, Heal 4 | Easy, moved from data/enemies |
| Gravedigger | Regular | 52 | Block 6, Attack 9, Heal 4 | Easy, new |
| Mad Gambler | Regular | 50 | Attack 6, Poison 2, Attack 10 | Medium, moved from data/enemies |
| Snake Oil Peddler | Regular | 52 | Poison 3, Heal 5, Attack 10 | Medium, moved from data/enemies |
| Snakebite | Elite (after 2 wins) | 60 | Poison 3, Attack 9, Attack 9 | Medium |
| The Hangman | Elite (after 3 wins) | 62 | Attack 7, Block 10, Attack 12, Heal 5 | Hard |
| Sister Mercy | Boss | 100 | Poison 2, Attack 8, Heal 6, Attack 5x2, Block 8 | +2 attack below half HP |

## III Ghosts That Wear My Name — Specialization

Regular hunts before the showdown: 3. Boss: **The Laughing Jackal**.

| Enemy | Tier | HP | Actions | Notes |
|---|---|---|---|---|
| Cardsharp | Regular | 54 | Counter 3, Attack 8, Attack 10 | Easy, moved from data/enemies, counter block 4 |
| Stagecoach Guard | Regular | 58 | Block 8, Counter 4, Attack 9 | Medium, new, counter block 4 |
| Posse Rider | Regular | 50 | Block 8, Attack 9, Attack 5x2 | Medium, moved from data/enemies |
| Duelist | Regular | 58 | Counter 4, Attack 9, Attack 6 | Hard, moved from data/enemies, counter block 5 |
| Undertaker | Elite (after 2 wins) | 66 | Attack 10, Heal 6, Block 8 | Easy |
| Silver Tongue | Elite (after 3 wins) | 56 | Counter 5, Block 10, Attack 11, Attack 5x2 | Hard, new, counter block 4 |
| The Laughing Jackal | Boss | 72 | Counter 5, Attack 6x2, Counter 5, Attack 11, Block 6 | +2 attack below half HP |

## IV The Town That Burned Twice — Disruption

Regular hunts before the showdown: 4. Boss: **Marshal of Ash**.

| Enemy | Tier | HP | Actions | Notes |
|---|---|---|---|---|
| Claim Jumper | Regular | 50 | Jam 1, Attack 9, Attack 6x2 | Easy, new |
| Dynamiter | Regular | 52 | Attack 5x2, Poison 3, Attack 11 | Medium, moved from chapter 6 |
| Bushwhacker | Regular | 54 | Poison 3, Counter 5, Attack 12 | Medium, new, counter block 4 |
| Mule Skinner | Regular | 58 | Block 8, Attack 13, Poison 2 | Hard, new |
| Iron Sheriff | Elite (after 2 wins) | 64 | Block 10, Attack 5x2, Counter 6, Attack 13 | Hard, counter block 5 |
| Saboteur | Elite (after 4 wins) | 52 | Jam 1, Poison 2, Attack 10, Attack 6 | Hard, moved from chapter 5 |
| Marshal of Ash | Boss | 74 | Jam 1, Attack 9, Counter 6, Attack 8x2, Block 10, Jam 2 | +3 attack below half HP |

## V Midnight Nears — Mastery and endurance

Regular hunts before the showdown: 5. Boss: **The Pale Deputy**.

| Enemy | Tier | HP | Actions | Notes |
|---|---|---|---|---|
| Powder Monkey | Regular | 56 | Jam 1, Attack 7x2, Block 8 | Easy, new |
| Berserker | Regular | 58 | Attack 9, Block 6, Attack 13 | Medium, moved from data/enemies, +4 attack below half HP |
| Hellfire Preacher | Regular | 58 | Heal 6, Counter 6, Attack 12 | Medium, new, counter block 4 |
| Scalp Hunter | Regular | 56 | Attack 6x2, Poison 3, Attack 14 | Hard, new |
| Night Rider | Regular | 60 | Attack 15, Block 10, Attack 6x2 | Hard, new |
| Iron Widow | Elite (after 2 wins) | 68 | Poison 3, Block 10, Attack 13, Heal 6 | Medium, new |
| Hex Gunner | Elite (after 4 wins) | 60 | Jam 1, Counter 5, Attack 8x2 | Hard, new, counter block 5 |
| Bounty Killer | Elite (after 5 wins) | 52 | Attack 5x2, Attack 11, Block 8 | Hard, new, +2 attack below half HP |
| The Pale Deputy | Boss | 100 | Block 14, Attack 12, Attack 7x2, Poison 3, Attack 14, Jam 1 | +4 attack below half HP |

## VI Six Bullets to Midnight — Final judgment

Regular hunts before the showdown: 2. Boss: **The Undertaker**.

| Enemy | Tier | HP | Actions | Notes |
|---|---|---|---|---|
| Hollow Gunman | Regular | 58 | Jam 1, Attack 13, Attack 6x2 | Medium, new |
| Revenant | Regular | 56 | Heal 6, Attack 9x2, Counter 6 | Medium, new, counter block 4 |
| Plague Rider | Regular | 58 | Poison 3, Attack 14, Block 12 | Hard, new |
| Gravekeeper | Elite (after 1 wins) | 68 | Block 12, Counter 8, Attack 10x2, Heal 8 | Hard, new, counter block 5 |
| The Coroner | Elite (after 2 wins) | 58 | Poison 3, Jam 1, Attack 14, Attack 7x2 | Hard, new |
| The Undertaker | Boss | 48 | Block 12, Attack 10, Heal 8, Attack 12 |  |
| The Undertaker · Gravedigger | Boss | 48 | Counter 7, Poison 3, Attack 8x2, Counter 6 |  |
| The Undertaker · Last Rites | Boss | 40 | Jam 1, Attack 13, Attack 8x2, Jam 1, Attack 15 | +3 attack below half HP |

## Simulation

Tuned with the playtest runner in full-Campaign mode: the bot starts at Chapter 1, carries its pouch and HP forward, and retries a chapter from its checkpoint after a defeat (up to 4 times).
Two bots (expert and intermediate, balanced style, Tricks on, buys healing and ammo) ran 14–20 campaigns per tuning pass, over 7 passes.

Targets (Standard curve, win rate per fight): regulars 90% → 80%, elites 75% → 65%, bosses 60% → 45% from Chapter 1 to Chapter 6.

In the last full pass the intermediate bot completed the Campaign 2 times out of 20; the expert bot reached Chapter 6 but did not finish, because it tends to fail on counters.
Boss win rates across both bots were roughly: Grave Rider 58%, Sister Mercy 59%, Laughing Jackal 50%, Marshal of Ash 50%, Pale Deputy about 50%.
After that pass the Bounty Killer (Chapter 5's final elite, fought as a Veteran) and The Undertaker were each eased once more.
Regulars win almost every fight, but each one still costs 5 to 10 HP, so the pressure in a hunt comes from wear across fights.

To rerun the check:

```
godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode run --runs 20 --chapter chapter_01 --max-duels 90 --retries 4 --profiles expert/balanced/tricks/heal_and_ammo
```
