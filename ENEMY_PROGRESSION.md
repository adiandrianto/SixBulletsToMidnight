# Enemy progression and economy

Every chapter fights only the enemies in its own folder (`data/enemies/chapter N`).
Bosses stay in `data/bosses/<boss>/` and are wired through each chapter's contract list.
Contracts (difficulty, fighting style, elite threat and Veteran bonus) are in `run/contracts/`.

Player context: 25 HP per run, three-shot base volleys throughout the campaign.
Money, pouch, trinkets and HP carry from chapter to chapter within a Campaign run.

## Economy

Winning a hunt pays the enemy's `EnemyDefinition.bounty`. A contract's reward profile with `money` 0 or more still overrides it.
A Veteran pays its bounty plus `bounty_bonus` (3, in `run/lieutenants/veteran.tres`). Last Stand multiplies the result by its cycle multiplier.

Bounty scale: in chapter N, an Easy regular pays N+3, Medium +2, Hard +4. Elites pay N+7 and the boss pays 15+5N.

| Chapter | Regulars | Elites | Boss |
|---|---|---|---|
| 1 | $4–8 | $8 | $20 |
| 2 | $5–9 | $9 | $25 |
| 3 | $6–10 | $10 | $30 |
| 4 | $7–11 | $11 | $35 |
| 5 | $8–12 | $12 | $40 |
| 6 | $9–13 | $13 | $45 |

Prices (`run/economy/economy_data.gd` defaults, Doctor in `run/town/doctor/`):

| Item | Price |
|---|---|
| Common round | $5 |
| Uncommon round | $9 |
| Rare round | $15 |
| Remove a round | $4 |
| Trinket | $18 |
| Bandage (+5 HP) | $5 |
| Treatment (+12 HP) | $10 |
| Full Recovery | $20 |

Optional objectives now pay $4–7 (they paid $25–50), and Blood Money pays +$3 per victory (it paid +$20), so a single bonus never outweighs a hunt's bounty.

## Pouch limits

- **Starting pouch:** 12 rounds.
- **Minimum:** 9 rounds (`BountyRun.MIN_POUCH`, the 6 chambers plus 3 reserve slots).
- **Maximum:** the revolver's `pouch_capacity`: 18 by default, 16 for the Longshot.
- **At the cap:** a reward is a swap. Pick a round, then choose one carried round to leave behind, or skip. The Gunsmith won't sell rounds until you remove one.
- **Copy limits during a run** (`RunData.COPY_LIMITS`): at most 3 of each Uncommon round and 2 of each Rare. Rewards never offer a round at its limit.

## I The Dust of the Damned — Fundamentals

Regular hunts before the showdown: 2. Boss: **Silas Rook, The Gravedigger**.

| Enemy | Tier | HP | Bounty | Actions | Notes |
|---|---|---|---|---|---|
| Drifter | Regular | 30 | $4 | Attack 5, Attack 6, Block 4 | Easy, moved from data/enemies |
| Rustler | Regular | 32 | $4 | Attack 3x2, Attack 8, Block 3 | Easy, moved from data/enemies |
| Dusty Pete | Regular | 34 | $6 | Block 4, Attack 5, Attack 8 | Medium |
| Sodbuster Sam | Regular | 34 | $6 | Block 5, Attack 4x2, Attack 9 | Medium |
| Quickdraw | Elite (after 2 wins) | 40 | $8 | Attack 4, Attack 4x2, Attack 8 | Medium |
| Silas Rook, The Gravedigger | Boss | 48 | $20 | Block 5, Attack 7, Attack 8, Block 6, Attack 9 | +2 attack below half HP |

### Three-shot balance check

Each column uses 50 individual duels per enemy with the same seeds (20261212 through 20261261). The beginner balanced bot used Tricks, the default revolver and starting pouch, and started every fight at 25 HP. No purchases, tutorial staging or accumulated injuries were simulated. Each cell shows player wins out of 50 and mean turns including losses.

| Enemy | Two shots, original | Three shots, original | Three shots, tuned |
|---|---|---|---|
| Drifter | 50 / 8.40 | 50 / 4.88 | 50 / 6.26 |
| Rustler | 49 / 8.38 | 50 / 4.80 | 50 / 6.20 |
| Dusty Pete | 47 / 8.60 | 50 / 5.28 | 50 / 6.82 |
| Sodbuster Sam | 38 / 8.28 | 50 / 5.38 | 49 / 6.98 |
| Quickdraw | 48 / 7.46 | 50 / 4.82 | 50 / 6.76 |
| Silas Rook | 40 / 13.24 | 50 / 7.80 | 41 / 9.78 |

The tuning keeps the early lessons forgiving and restores most of the boss pressure. Mean HP lost against Rook rose from 5.36 to 15.16 after tuning, compared with 16.92 under two shots.

## II Saints and Sinners — Attrition

Regular hunts before the showdown: 3. Boss: **Sister Mercy**.

| Enemy | Tier | HP | Bounty | Actions | Notes |
|---|---|---|---|---|---|
| Bootlegger | Regular | 48 | $5 | Poison 2, Attack 9, Heal 4 | Easy, moved from data/enemies |
| Gravedigger | Regular | 52 | $5 | Block 6, Attack 9, Heal 4 | Easy, new |
| Mad Gambler | Regular | 50 | $7 | Attack 6, Poison 2, Attack 10 | Medium, moved from data/enemies |
| Snake Oil Peddler | Regular | 52 | $7 | Poison 3, Heal 5, Attack 10 | Medium, moved from data/enemies |
| Snakebite | Elite (after 2 wins) | 60 | $9 | Poison 3, Attack 9, Burn 3 | Medium |
| The Hangman | Elite (after 3 wins) | 56 | $9 | Attack 7, Block 10, Attack 12, Heal 5 | Hard |
| Sister Mercy | Boss | 90 | $25 | Poison 2, Attack 8, Heal 6, Attack 5x2, Block 8 | +2 attack below half HP |

## III Ghosts That Wear My Name — Specialization

Regular hunts before the showdown: 3. Boss: **Jack Callahan, The Cardsharp**.

| Enemy | Tier | HP | Bounty | Actions | Notes |
|---|---|---|---|---|---|
| Cardsharp | Regular | 54 | $6 | Counter 3, Attack 8, Attack 10 | Easy, moved from data/enemies, counter block 4 |
| Stagecoach Guard | Regular | 58 | $8 | Block 8, Counter 4, Attack 9 | Medium, new, counter block 4 |
| Posse Rider | Regular | 50 | $8 | Block 8, Attack 9, Attack 5x2 | Medium, moved from data/enemies |
| Duelist | Regular | 58 | $10 | Counter 4, Attack 9, Attack 6 | Hard, moved from data/enemies, counter block 5 |
| Undertaker | Elite (after 2 wins) | 66 | $10 | Attack 11, Heal 6, Block 8 | Easy |
| Silver Tongue | Elite (after 3 wins) | 50 | $10 | Counter 5, Block 10, Attack 10, Attack 5x2 | Hard, new, counter block 4 |
| Jack Callahan, The Cardsharp | Boss | 72 | $30 | Counter 5, Attack 6x2, Counter 5, Attack 11, Block 6 | +2 attack below half HP |

## IV The Town That Burned Twice — Disruption

Regular hunts before the showdown: 4. Boss: **Marshal Ezekiel Ash**.

| Enemy | Tier | HP | Bounty | Actions | Notes |
|---|---|---|---|---|---|
| Claim Jumper | Regular | 50 | $7 | Jam 1, Attack 9, Attack 6x2 | Easy, new |
| Dynamiter | Regular | 52 | $9 | Attack 5x2, Poison 3, Attack 11 | Medium, moved from chapter 6 |
| Bushwhacker | Regular | 54 | $9 | Poison 3, Counter 5, Attack 12 | Medium, new, counter block 4 |
| Mule Skinner | Regular | 58 | $11 | Block 8, Attack 13, Poison 2 | Hard, new |
| Iron Sheriff | Elite (after 2 wins) | 64 | $11 | Block 10, Attack 5x2, Counter 6, Attack 13 | Hard, counter block 5 |
| Saboteur | Elite (after 4 wins) | 52 | $11 | Jam 1, Poison 2, Attack 10, Attack 6 | Hard, moved from chapter 5 |
| Marshal Ezekiel Ash | Boss | 74 | $35 | Jam 1, Attack 9, Counter 6, Attack 8x2, Block 10, Jam 2 | +3 attack below half HP |

## V Midnight Nears — Mastery and endurance

Regular hunts before the showdown: 5. Boss: **Abel Crowe, The Firstborn**.

| Enemy | Tier | HP | Bounty | Actions | Notes |
|---|---|---|---|---|---|
| Powder Monkey | Regular | 56 | $8 | Jam 1, Attack 7x2, Block 8 | Easy, new |
| Berserker | Regular | 58 | $10 | Attack 9, Block 6, Attack 13 | Medium, moved from data/enemies, +4 attack below half HP |
| Hellfire Preacher | Regular | 58 | $10 | Heal 6, Counter 6, Attack 12 | Medium, new, counter block 4 |
| Scalp Hunter | Regular | 56 | $12 | Attack 6x2, Poison 3, Attack 14 | Hard, new |
| Night Rider | Regular | 60 | $12 | Attack 15, Block 10, Attack 6x2 | Hard, new |
| Iron Widow | Elite (after 2 wins) | 68 | $12 | Poison 3, Block 10, Attack 13, Heal 6 | Medium, new |
| Hex Gunner | Elite (after 4 wins) | 60 | $12 | Jam 1, Counter 5, Attack 9x2 | Hard, new, counter block 5 |
| Bounty Killer | Elite (after 5 wins) | 56 | $12 | Attack 5x2, Attack 12, Block 8 | Hard, new, +2 attack below half HP |
| Abel Crowe, The Firstborn | Boss | 80 | $40 | Block 14, Attack 12, Attack 7x2, Poison 3, Attack 12, Jam 1 | +4 attack below half HP |

## VI Six Bullets to Midnight — Final judgment

Regular hunts before the showdown: 2. Boss: **Tobias Vane, The Undertaker**.

| Enemy | Tier | HP | Bounty | Actions | Notes |
|---|---|---|---|---|---|
| Hollow Gunman | Regular | 58 | $11 | Jam 1, Attack 13, Attack 6x2 | Medium, new |
| Revenant | Regular | 56 | $11 | Heal 6, Attack 9x2, Counter 6 | Medium, new, counter block 4 |
| Plague Rider | Regular | 58 | $13 | Poison 3, Attack 14, Block 12 | Hard, new |
| Gravekeeper | Elite (after 1 wins) | 68 | $13 | Block 12, Counter 8, Attack 10x2, Heal 8 | Hard, new, counter block 5 |
| The Coroner | Elite (after 2 wins) | 58 | $13 | Poison 3, Jam 1, Attack 14, Attack 7x2 | Hard, new |
| Tobias Vane, The Undertaker | Boss | 48 | $45 | Block 12, Attack 10, Heal 8, Attack 12 |  |
| Tobias Vane · Open Grave | Boss | 48 | — | Counter 7, Poison 3, Attack 8x2, Counter 6 |  |
| Tobias Vane · Last Rites | Boss | 40 | — | Jam 1, Attack 12, Attack 8x2, Jam 1, Attack 13 | +3 attack below half HP |

## Simulation

Tuned with the playtest runner in full-Campaign mode: the bot starts at Chapter 1, carries its Money, pouch and HP forward, and retries a chapter from its checkpoint after a defeat (up to 4 times).
Two bots (expert and intermediate, balanced style, Tricks on, buying healing and ammunition) ran 14–20 campaigns per pass.

Targets (Standard curve, win rate per fight): regulars 90% → 80%, elites 75% → 65%, bosses 60% → 45% from Chapter 1 to Chapter 6.

Final pass, with the economy and the 18-round pouch cap: 6 of 32 campaigns were completed.
Boss win rates were roughly Silas Rook 74%, Sister Mercy 76%, Jack Callahan 77%, Marshal Ezekiel Ash 56%, Abel Crowe 67% and Tobias Vane, The Undertaker 46%.
So the first three bosses are now somewhat easier than the target.
The bots keep their pouch at 18 by swapping their weakest round, so a capped pouch is stronger than an unlimited one, not weaker.

To rerun the check:

```
godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode run --runs 20 --chapter chapter_01 --max-duels 90 --retries 4 --profiles expert/balanced/tricks/heal_and_ammo
```
