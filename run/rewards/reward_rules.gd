class_name RewardRules
extends RefCounted
## Campaign reward tuning in one place.
##
## Regular bounty: pick one of REGULAR_AMMO rounds.
## Lieutenant: LIEUTENANT_CARDS cards drawn at random. A Heal card (15% of max
##   HP) joins with LIEUTENANT_HEAL_CHANCE, an Engraving card from chapter
##   ENGRAVE_FROM_CHAPTER with LIEUTENANT_ENGRAVE_CHANCE; the rest are Uncommon
##   rounds, each Rare with lieutenant_rare_chance().
## Boss: +BOSS_MAX_HP max HP (and as much HP) automatically, then pick between
##   BOSS_AMMO rounds (Uncommon in chapters 1–3, Rare after) and a random trinket.
##   The chapter 1 boss offers FIRST_BOSS_TRINKETS trinkets and one round instead.

const REGULAR_AMMO := 2

const LIEUTENANT_CARDS := 3
## A free trinket is independent of the Lieutenant's card choices.
const LIEUTENANT_TRINKET_CHANCE := 0.20
const TRINKET_WEIGHTS := {
	BulletDefinition.Rarity.COMMON: 60,
	BulletDefinition.Rarity.UNCOMMON: 30,
	BulletDefinition.Rarity.RARE: 10,
}
const LIEUTENANT_HEAL_CHANCE := 0.5
const LIEUTENANT_ENGRAVE_CHANCE := 0.5
const HEAL_FRACTION := 0.15
const ENGRAVE_FROM_CHAPTER := 4

const BOSS_MAX_HP := 3
const BOSS_AMMO := 2
const BOSS_CARDS := 3
const FIRST_BOSS_TRINKETS := 2

static func lieutenant_rare_chance(chapter_number: int) -> float:
	return 0.1 if chapter_number <= 3 else 0.25

## Boss rounds: Uncommon in chapters 1–3, Rare from chapter 4.
static func boss_rare_chance(chapter_number: int) -> float:
	return 0.0 if chapter_number <= 3 else 1.0

static func boss_trinkets(chapter_number: int) -> int:
	return FIRST_BOSS_TRINKETS if chapter_number == 1 else 1

## Rounds beside the trinkets on offer: always fills up to BOSS_CARDS with two
## trinkets, and stays at BOSS_AMMO otherwise.
static func boss_ammo(trinkets: int) -> int:
	return mini(BOSS_AMMO, BOSS_CARDS - trinkets)

static func heal_amount(max_hp: int) -> int:
	return floori(max_hp * HEAL_FRACTION)
