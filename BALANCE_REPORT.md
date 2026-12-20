# Six Bullets to Midnight — Rebalance (v7)

Simulated with the project's own headless playtest runner (Godot 4.7), full Campaign from Chapter 1, one life (no chapter retries).
Beginner bot = beginner/balanced/tricks/heal_and_ammo. Expert bot = expert/balanced/tricks/expert_strategic.

## Results (% of campaigns that cleared each chapter)

| Pass | Bot | C1 | C2 | C3 | C4 | C5 | C6 |
|---|---|---|---|---|---|---|---|
| Original (50 runs) | Beginner | 58 | 4 | 0 | 0 | 0 | 0 |
| Original (50 runs) | Expert | 96 | 62 | 46 | 20 | 4 | 2 |
| v5 (100 runs) | Beginner | 87 | 33 | 17 | 12 | 11 | 11 |
| v5 (100 runs) | Expert | 99 | 89 | 87 | 84 | 83 | 82 |
| v6 (100 runs) | Beginner | 87 | 33 | 17 | 7 | 5 | 2 |
| v6 (100 runs) | Expert | 99 | 89 | 87 | 80 | 71 | 65 |
| **v7, applied (stopped early: 68 beginner / 24 expert runs)** | Beginner | 85 | 32 | 15 | 3 | 3 | 1 |
| **v7, applied** | Expert | 100 | 88 | 83 | 79 | 75 | 71 |

## Ammo changes
- Gambler's Round: fixed a bug. `secondary` was unset, so it rolled randi_range(2, 0) = 0–2 TP (avg 1, same as the common Focus Round). Now 2–4 TP.
- Medic Round: 4 → 5 HP (clearly better than the common Recovery Round's 3).

## Enemy changes
| Enemy | HP before → after | Actions before | Actions after |
|---|---|---|---|
| Tobias Vane, The Undertaker | 48 → 46 | blo12 · att10 · hea8 · att12 | blo11 · att6 · hea8 · att8 |
| Tobias Vane · Open Grave | 48 → 46 | cou7 · poi3 · att8x2 · cou6 | cou5 · poi3 · att5x2 · cou4 |
| Tobias Vane · Last Rites | 40 → 38 (low-HP +3→+2) | jam1 · att12 · att8x2 · jam1 · att13 | jam1 · att8 · att5x2 · jam1 · att8 |
| Silas Rook, The Gravedigger | 48 → 38 | blo5 · att7 · att8 · blo6 · att9 | blo5 · att6 · att6 · blo6 · att7 |
| Jack Callahan, The Cardsharp | 72 → 62 | cou5 · att6x2 · cou5 · att11 · blo6 | cou4 · att5x2 · cou4 · att9 · blo5 |
| Marshal Ezekiel Ash | 67 → 54 (low-HP +3→+2) | jam1 · att9 · cou6 · att8x2 · blo10 · jam2 | jam1 · att7 · cou4 · att6x2 · blo8 · jam2 |
| Abel Crowe, The Firstborn | 90 → 80 (low-HP +4→+3) | blo14 · att12 · att7x2 · poi3 · att12 · jam1 | blo12 · att8 · att5x2 · poi3 · att8 · jam1 |
| Sister Mercy | 86 → 70 | poi2 · att6 · hea6 · att6 | poi2 · att6 · hea6 · att6 |
| Bootlegger | 48 → 46 | poi2 · att9 · hea4 | poi2 · att9 · hea4 |
| Mad Gambler | 50 → 48 | att6 · poi2 · att10 | att6 · poi2 · att10 |
| Gravedigger | 52 → 49 | blo6 · att9 · hea4 | blo6 · att9 · hea4 |
| The Hangman | 56 → 50 | att7 · blo6 · att8 · hea5 | att6 · blo5 · att7 · hea5 |
| Snake Oil Peddler | 52 → 49 | poi3 · hea5 · att8 | poi3 · hea5 · att8 |
| Snakebite | 55 → 50 | poi3 · att4 · blo5 · hea5 | poi3 · att3 · blo5 · hea5 |
| Billy Kid | 66 → 56 | att11 · hea6 · blo8 | att9 · hea5 · blo7 |
| Black Jack | 54 → 49 | cou3 · att8 · att10 | cou3 · att7 · att9 |
| Duelist | 58 → 52 | cou4 · att9 · att6 | cou4 · att8 · att5 |
| Posse Rider | 50 → 45 | blo8 · att9 · att5x2 | blo7 · att8 · att5x2 |
| Silver Tongue | 30 → 26 | blo6 · cou4 · att5 · att3x2 | blo5 · cou3 · att4 · att3x2 |
| Stagecoach Guard | 58 → 52 | blo8 · cou4 · att9 | blo7 · cou4 · att8 |
| Bushwhacker | 60 → 57 | poi3 · cou5 · att12 | poi3 · cou4 · att10 |
| Claim Jumper | 56 → 53 | jam1 · att9 · att4x2 | jam1 · att8 · att3x2 |
| Dynamiter | 58 → 55 | att5x2 · poi3 · att11 | att4x2 · poi3 · att9 |
| Mule Skinner | 65 → 62 | blo8 · att13 · poi2 | blo8 · att11 · poi2 |
| Saboteur | 58 → 55 | jam1 · poi2 · att10 · att6 | jam1 · poi2 · att9 · att5 |
| Iron Sheriff | 72 → 68 | blo10 · att5x2 · cou6 · att13 | blo10 · att4x2 · cou5 · att11 |
| Berserker | 65 → 60 (low-HP +4→+3) | att9 · blo6 · att13 | att7 · blo6 · att10 |
| Bounty Killer | 63 → 59 (low-HP +2→+1) | att5x2 · att12 · blo8 | att4x2 · att8 · blo7 |
| Hellfire Preacher | 65 → 60 | hea6 · cou6 · att12 | hea6 · cou5 · att9 |
| Hex Gunner | 67 → 62 | jam1 · cou5 · att9x2 | jam1 · cou4 · att7x2 |
| Iron Widow | 76 → 71 | poi3 · blo10 · att13 · hea6 | poi3 · blo9 · att10 · hea6 |
| Night Rider | 67 → 62 | att15 · blo10 · att6x2 | att12 · blo9 · att5x2 |
| Powder Monkey | 63 → 59 | jam1 · att7x2 · blo8 | jam1 · att5x2 · blo7 |
| Scalp Hunter | 63 → 59 | att6x2 · poi3 · att14 | att5x2 · poi3 · att11 |
| The Coroner | 65 → 59 | poi3 · jam1 · att14 · att7x2 | poi3 · jam1 · att10 · att5x2 |
| Gravekeeper | 76 → 68 | blo12 · cou8 · att10x2 · hea8 | blo11 · cou6 · att7x2 · hea7 |
| Hollow Gunman | 65 → 62 | jam1 · att13 · att6x2 | jam1 · att10 · att5x2 |
| Plague Rider | 65 → 62 | poi3 · att14 · blo12 | poi3 · att11 · blo11 |
| Revenant | 63 → 60 | hea6 · att9x2 · cou6 | hea6 · att7x2 · cou5 |
| Quicksilver | 26 → 22 | att7 · att4x2 · blo5 · att6 | att6 · att3x2 · blo4 · att5 |

New action resources created in data/enemy_actions/ for amounts that didn't exist yet.
