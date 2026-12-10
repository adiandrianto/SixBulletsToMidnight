class_name ChapterRewardPool
extends Resource

## Curated Campaign rewards for one chapter. Reward screens draw only from this
## list; each entry is offered when it is unlocked for the run, or when it is
## still locked but its Discovery condition allows it in this chapter.
## A chapter without a pool offers every unlocked item instead.

@export var ammunition: Array[BulletDefinition] = []
## Lieutenant trinket rewards. The Gunsmith sells unlocked trinkets only.
@export var trinkets: Array[TrinketData] = []
