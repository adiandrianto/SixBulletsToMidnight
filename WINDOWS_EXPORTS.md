# Windows export separation

No source assets were moved, renamed or deleted. The pack boundary is defined by the two Windows presets in `export_presets.cfg`. Existing resource UIDs and paths stay intact.

## Dependencies changed for physical separation

| File | Change |
| --- | --- |
| `core/build_config.gd` | Loads chapter files by number up to the active build limit. |
| `run/game_root.tscn` | Removed the serialized chapter array and its external resources. |
| `campaign/campaign_manager.gd` | Initializes its chapter array from BuildConfig. |
| `run/run_manager.gd` | Loads the six-chapter Last Stand config only in Full. |
| `data/catalog.gd` | Selects the catalog before loading it. |
| `data/catalog_demo.tres` | New demo-only catalog referencing existing revolvers, starting pouch, available ammo, tricks and workbench enemies. Full retains `data/catalog.tres`. |
| `trinkets/trinket_manager.gd` | Demo reads chapter reward pools. Full loads trinkets by ID in the original order. |
| `ui/combat_screen.tscn` | Removed serialized Bandolier and Grease references. |
| `ui/combat_screen.gd` | Restores those standalone combat defaults on Full scene instantiation. |
| `export_presets.cfg` | Windows Full excludes the demo catalog. Windows Demo sets `demo` and excludes the full-only files below. Both exclude tests, tools and simulation outputs. |

## Shared resources and filters

Both builds keep Chapter 1 and 2 resources, including Grave Rider and Sister Mercy, their hour modifiers, Forge and Mission, the shared tableau, ranks, common actions, UI, audio and combat assets. Doctor's Medal remains discoverable in Chapter 2. The Chapter 2 pool references Venom and Fire, so their definitions remain packed even though chapter rules restrict their use.

Both non-resource include filters remain empty. Runtime saves use `user://`. No external JSON, CSV or text files were required. The existing Godot AI autoload and its addon remain in both packs. Linux and Web presets were left unchanged.

## Verification

Compared both embedded Windows release pack directories. All 159 entries below were present in Full and absent in Demo. The demo catalog was present only in Demo. No excluded texture imports remained. Checked stale text paths against UIDs. Both executables launched headlessly. An external copy of the campaign test ran against each pack. Demo passed 43 checks. Full failed the same five campaign checks as the unmodified baseline, involving mode switching, checkpoint state and Last Stand lock state. The headless shader diagnostic and test exit resource warnings remain.

## Full-only files

This inventory includes later chapters, their dependencies, the full registries and extra unavailable ammunition. Update the demo catalog and exclusion filters together when adding content.

```
assets/story/chapter_03.svg
assets/story/chapter_04.svg
assets/story/chapter_05.svg
assets/story/chapter_06.svg
assets/trick_icons/jam_buster.png
assets/trick_icons/jam_buster_hovered.png
assets/trick_icons/safety_lock.png
assets/trinkets/golden_ace.png
assets/trinkets/silver_tongue.png
campaign/chapters/chapter_03.tres
campaign/chapters/chapter_04.tres
campaign/chapters/chapter_05.tres
campaign/chapters/chapter_06.tres
campaign/reward_pools/chapter_03_rewards.tres
campaign/reward_pools/chapter_04_rewards.tres
campaign/reward_pools/chapter_05_rewards.tres
campaign/reward_pools/chapter_06_rewards.tres
campaign/story/ashes.gd
campaign/story/ashes.tscn
campaign/story/chapel.gd
campaign/story/chapel.tscn
campaign/story/chapter_03_before_boss.tres
campaign/story/chapter_03_intro.tres
campaign/story/chapter_04_before_boss.tres
campaign/story/chapter_04_intro.tres
campaign/story/chapter_05_after_boss.tres
campaign/story/chapter_05_before_boss.tres
campaign/story/chapter_05_intro.tres
campaign/story/chapter_06_intro.tres
campaign/story/creek.gd
campaign/story/creek.tscn
campaign/story/epilogue.tres
campaign/story/saloon.gd
campaign/story/saloon.tscn
data/bosses/final_undertaker/final_undertaker.tres
data/bosses/final_undertaker/final_undertaker_contract.tres
data/bosses/final_undertaker/final_undertaker_phase_2.tres
data/bosses/final_undertaker/final_undertaker_phase_3.tres
data/bosses/final_undertaker/hours/hour_1_measured_for_a_coffin.tres
data/bosses/final_undertaker/hours/hour_2_funeral_hymn.tres
data/bosses/final_undertaker/hours/hour_3_grave_laughter.tres
data/bosses/final_undertaker/hours/hour_4_ashes_to_ashes.tres
data/bosses/final_undertaker/hours/hour_5_pale_hand.tres
data/bosses/final_undertaker/hours/hour_6_midnight_judgment.tres
data/bosses/laughing_jackal/hours/hour_1_mocking_grin.tres
data/bosses/laughing_jackal/hours/hour_2_stolen_face.tres
data/bosses/laughing_jackal/hours/hour_3_cackle.tres
data/bosses/laughing_jackal/hours/hour_4_hyenas_bite.tres
data/bosses/laughing_jackal/hours/hour_5_wildfire_laugh.tres
data/bosses/laughing_jackal/hours/hour_6_midnight_howl.tres
data/bosses/laughing_jackal/laughing_jackal.tres
data/bosses/laughing_jackal/laughing_jackal_contract.tres
data/bosses/marshal_of_ash/ash_deputy.tres
data/bosses/marshal_of_ash/hours/hour_1_ash_in_the_barrel.tres
data/bosses/marshal_of_ash/hours/hour_2_smoldering_badge.tres
data/bosses/marshal_of_ash/hours/hour_3_iron_law.tres
data/bosses/marshal_of_ash/hours/hour_4_cinders.tres
data/bosses/marshal_of_ash/hours/hour_5_burning_warrant.tres
data/bosses/marshal_of_ash/hours/hour_6_the_town_burns.tres
data/bosses/marshal_of_ash/marshal_of_ash.tres
data/bosses/marshal_of_ash/marshal_of_ash_contract.tres
data/bosses/pale_deputy/hours/hour_1_pale_star.tres
data/bosses/pale_deputy/hours/hour_2_long_shadow.tres
data/bosses/pale_deputy/hours/hour_3_deputized.tres
data/bosses/pale_deputy/hours/hour_4_stone_cold.tres
data/bosses/pale_deputy/hours/hour_5_dead_aim.tres
data/bosses/pale_deputy/hours/hour_6_midnight_warrant.tres
data/bosses/pale_deputy/pale_deputy.tres
data/bosses/pale_deputy/pale_deputy_contract.tres
data/bullets/attack++.tres
data/bullets/burn+.tres
data/bullets/focus+.tres
data/bullets/loaded.tres
data/bullets/phantom.tres
data/bullets/poison+.tres
data/bullets/recovery+.tres
data/bullets/wilder.tres
data/catalog.tres
data/enemies/chapter 3/billy_kid.tres
data/enemies/chapter 3/black_jack.tres
data/enemies/chapter 3/duelist.tres
data/enemies/chapter 3/posse_rider.tres
data/enemies/chapter 3/silver_tongue.tres
data/enemies/chapter 3/stagecoach_guard.tres
data/enemies/chapter 4/bushwhacker.tres
data/enemies/chapter 4/claim_jumper.tres
data/enemies/chapter 4/dynamiter.tres
data/enemies/chapter 4/mule_skinner.tres
data/enemies/chapter 4/saboteur.tres
data/enemies/chapter 4/sheriff.tres
data/enemies/chapter 5/berserker.tres
data/enemies/chapter 5/bounty_killer.tres
data/enemies/chapter 5/hellfire_preacher.tres
data/enemies/chapter 5/hex_gunner.tres
data/enemies/chapter 5/iron_widow.tres
data/enemies/chapter 5/night_rider.tres
data/enemies/chapter 5/powder_monkey.tres
data/enemies/chapter 5/scalp_hunter.tres
data/enemies/chapter 6/coroner.tres
data/enemies/chapter 6/gravekeeper.tres
data/enemies/chapter 6/hollow_gunman.tres
data/enemies/chapter 6/plague_rider.tres
data/enemies/chapter 6/revenant.tres
data/enemies/escorts/quicksilver.tres
data/enemy_actions/attack_10x2.tres
data/enemy_actions/attack_11.tres
data/enemy_actions/attack_13.tres
data/enemy_actions/attack_14.tres
data/enemy_actions/attack_15.tres
data/enemy_actions/attack_3.tres
data/enemy_actions/attack_5x2.tres
data/enemy_actions/attack_6x2.tres
data/enemy_actions/attack_7x2.tres
data/enemy_actions/attack_8x2.tres
data/enemy_actions/attack_9x2.tres
data/enemy_actions/block_12.tres
data/enemy_actions/block_14.tres
data/enemy_actions/block_8.tres
data/enemy_actions/counter_3.tres
data/enemy_actions/counter_4.tres
data/enemy_actions/counter_5.tres
data/enemy_actions/counter_6.tres
data/enemy_actions/counter_7.tres
data/enemy_actions/counter_8.tres
data/enemy_actions/heal_8.tres
data/enemy_actions/jam_1.tres
data/enemy_actions/jam_2.tres
data/tricks/jam_buster.tres
data/tricks/steady_hand.tres
run/contracts/berserker.tres
run/contracts/bounty_killer.tres
run/contracts/bushwhacker.tres
run/contracts/cardsharp.tres
run/contracts/claim_jumper.tres
run/contracts/coroner.tres
run/contracts/duelist.tres
run/contracts/dynamiter.tres
run/contracts/gravekeeper.tres
run/contracts/hellfire_preacher.tres
run/contracts/hex_gunner.tres
run/contracts/hollow_gunman.tres
run/contracts/iron_widow.tres
run/contracts/mule_skinner.tres
run/contracts/night_rider.tres
run/contracts/plague_rider.tres
run/contracts/posse_rider.tres
run/contracts/powder_monkey.tres
run/contracts/revenant.tres
run/contracts/saboteur.tres
run/contracts/scalp_hunter.tres
run/contracts/sheriff.tres
run/contracts/silver_tongue.tres
run/contracts/stagecoach_guard.tres
run/contracts/undertaker.tres
run/last_stand/last_stand_config.tres
run/rewards/advanced.tres
trinkets/ace.tres
trinkets/bandolier.tres
trinkets/cylinder.tres
```
